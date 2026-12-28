"""Is there a newer Plectrum? install.sh notes the commit it installed; GitHub says which one its branch is at now."""
import http.client
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request

API = "https://api.github.com/repos/"
AFTER_LOGIN = (20, 60, 300, 1800)       # seconds between tries, until GitHub answers: the network may come up late
STALE = 3600                            # opening the settings asks again after this long


def ask(path, accept, limit=8 << 20):
    req = urllib.request.Request(API + path, headers={"Accept": accept})
    with urllib.request.urlopen(req, timeout=20) as r:
        return r.read(limit)


class Updates:
    """state: "" not asked yet, "current", "new", "unsure" (nobody noted what was installed) or "offline"."""
    def __init__(self, home, wanted, tell):
        self.wanted, self.tell = wanted, tell
        note = {}
        try:
            with open(os.path.join(home, "version")) as f:
                note = dict(ln.strip().split("=", 1) for ln in f if "=" in ln)
        except OSError:
            pass
        self.repo, self.ref = note.get("repo") or "schpeterzon/plectrum", note.get("ref") or "main"
        self.have = note.get("commit", "") if re.fullmatch("[0-9a-f]{40}", note.get("commit", "")) else ""
        self.state, self.count, self.news = "", 0, []
        self.asked, self.busy = None, threading.Lock()

    def message(self):
        return {"t": "update", "state": self.state, "busy": self.busy.locked(), "have": self.have[:7], "count": self.count, "news": self.news}

    def at_login(self):
        for wait in AFTER_LOGIN:
            time.sleep(wait)
            if not self.wanted() or self.asked or self.check():
                return

    def look(self, now=False):
        """The settings are open (now: somebody pressed the button)."""
        if now or self.wanted() and (self.asked is None or time.monotonic() - self.asked > STALE):
            threading.Thread(target=self.check, daemon=True).start()

    def check(self):
        """True once GitHub has answered."""
        if not self.busy.acquire(blocking=False):
            return False
        try:
            self.tell(self.message())
            state, count, news = self.compare()
            self.asked = time.monotonic()
        except (OSError, ValueError, KeyError, TypeError, http.client.HTTPException) as e:     # no network, too many questions this hour, or nonsense
            print(f"No answer about updates: {e}", file=sys.stderr, flush=True)
            state, count, news = self.state if self.state in ("new", "unsure") else "offline", self.count, self.news
        finally:
            self.busy.release()
        self.state, self.count, self.news = state, count, news
        self.tell(self.message())
        return state != "offline"

    def compare(self):
        newest = ask(f"{self.repo}/commits/{self.ref}", "application/vnd.github.sha", 100).decode("ascii").strip()
        if not re.fullmatch("[0-9a-f]{40}", newest):
            raise ValueError("that is not a commit")
        if newest == self.have:
            return "current", 0, []
        if not self.have:
            return "unsure", 0, []
        try:
            d = json.loads(ask(f"{self.repo}/compare/{self.have}...{newest}", "application/vnd.github+json"))
        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise
            return "new", 0, []         # a commit GitHub does not know: all we can say is that they differ
        if d["status"] == "behind":     # a clone that is ahead of GitHub
            return "current", 0, []
        titles = [str(c["commit"]["message"]).split("\n")[0][:200] for c in d["commits"] if len(c.get("parents") or []) < 2]
        return "new", int(d["ahead_by"]), titles[-5:][::-1]

    def start(self):
        """Opens the updater in a terminal window. kstart gives it a systemd unit of its own, so it outlives us: we get restarted."""
        try:
            return subprocess.run(["kstart", "--application", "plectrum-update"], timeout=15,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            return False
