"""Minimal ctypes binding to libpulse-simple (works on PulseAudio and PipeWire)."""
import ctypes
import ctypes.util
import os

PLAYBACK, RECORD = 1, 2
FLOAT32LE = 5


class _Spec(ctypes.Structure):
    _fields_ = [("format", ctypes.c_int), ("rate", ctypes.c_uint32), ("channels", ctypes.c_uint8)]


class _Attr(ctypes.Structure):
    _fields_ = [(n, ctypes.c_uint32) for n in ("maxlength", "tlength", "prebuf", "minreq", "fragsize")]


class PulseError(OSError):
    pass


_lib = None


def _load():
    global _lib
    if _lib is None:
        try:
            # NixOS has no system library path: the environment from nix/deps.nix says where the library is
            lib = ctypes.CDLL(os.environ.get("PLECTRUM_LIBPULSE") or "libpulse-simple.so.0")
        except OSError as e:
            raise PulseError(f"libpulse-simple not found: {e}") from e
        lib.pa_simple_new.restype = ctypes.c_void_p
        lib.pa_simple_new.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p,
                                      ctypes.c_char_p, ctypes.POINTER(_Spec), ctypes.c_void_p,
                                      ctypes.POINTER(_Attr), ctypes.POINTER(ctypes.c_int)]
        for fn in ("pa_simple_read", "pa_simple_write"):
            getattr(lib, fn).argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
                                         ctypes.POINTER(ctypes.c_int)]
        lib.pa_simple_free.argtypes = [ctypes.c_void_p]
        lib.pa_simple_free.restype = None
        _lib = lib
    return _lib


class Stream:
    """One blocking playback or capture stream of float32 frames."""

    def __init__(self, direction, stream_name, rate=48000, channels=2, frames=256, device=None, role=None):
        lib = _load()
        unset = 0xFFFFFFFF
        size = frames * channels * 4
        if direction == PLAYBACK:
            attr = _Attr(size * 8, size * 3, size, size, unset)
        else:
            attr = _Attr(size * 16, unset, unset, unset, size)
        # pa_simple has no property list argument; libpulse reads these from the environment.
        os.environ["PULSE_PROP"] = "application.id=org.plectrum.band application.icon_name=plectrum" + (
            f" media.role={role}" if role else "")
        err = ctypes.c_int(0)
        self._s = lib.pa_simple_new(None, b"Plectrum", direction, device.encode() if device else None,
                                    stream_name.encode(), ctypes.byref(_Spec(FLOAT32LE, rate, channels)),
                                    None, ctypes.byref(attr), ctypes.byref(err))
        if not self._s:
            raise PulseError(f"could not open audio stream (pulse error {err.value})")

    def write(self, array):
        err = ctypes.c_int(0)
        if _lib.pa_simple_write(self._s, array.ctypes.data, array.nbytes, ctypes.byref(err)) < 0:
            raise PulseError(f"write failed ({err.value})")

    def read_into(self, array):
        err = ctypes.c_int(0)
        if _lib.pa_simple_read(self._s, array.ctypes.data, array.nbytes, ctypes.byref(err)) < 0:
            raise PulseError(f"read failed ({err.value})")

    def close(self):
        if self._s:
            _lib.pa_simple_free(self._s)
            self._s = None
