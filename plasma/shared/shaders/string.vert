#version 440
// One guitar string as a ribbon. It runs left to right along an axis, steps around a disc
// on two fillets if the disc is in its way, and is displaced along its normal by 8 standing waves.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec3 across;       // px from rest line, current displacement, blur width
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;       // how far the string must stay from the disc centre
    float offset;       // signed distance from the axis, negative is above
    float fillet;
    vec4 q0; vec4 q1;   // displacement of modes 1-8 right now
    vec4 a0; vec4 a1;   // their amplitudes
    vec4 tint;
    vec2 centre;        // disc centre; the axis passes through it
    vec2 span;          // x of the left and right ends
    vec2 bend;          // the axis drops between these x values...
    float drop;         // ...by this much, towards the left
    float thick;
    float glow;
};

const float PI = 3.14159265;

void main()
{
    float b = abs(offset), side = offset < 0.0 ? -1.0 : 1.0;
    float R = max(radius, b), F = fillet;
    float D = sqrt(max((R + F) * (R + F) - (b + F) * (b + F), 0.0));
    float A = acos(clamp((b + F) / (R + F), 0.0, 1.0));
    float lineL = centre.x - D - span.x, lineR = span.y - centre.x - D;
    float total = lineL + lineR + 2.0 * A * (R + F);
    float u = qt_MultiTexCoord0.x, s = u * total;

    vec2 p, n = vec2(0.0, 1.0);             // "up" is away from the axis
    if (s < lineL) {
        p = vec2(span.x + s, b);
    } else if ((s -= lineL) < A * F) {
        float t = s / F;
        p = vec2(centre.x - D + F * sin(t), b + F - F * cos(t));
        n = vec2(-sin(t), cos(t));
    } else if ((s -= A * F) < 2.0 * A * R) {
        float t = s / R - A;
        p = vec2(centre.x + R * sin(t), R * cos(t));
        n = vec2(sin(t), cos(t));
    } else if ((s -= 2.0 * A * R) < A * F) {
        float t = A - s / F;
        p = vec2(centre.x + D - F * sin(t), b + F - F * cos(t));
        n = vec2(sin(t), cos(t));
    } else {
        p = vec2(centre.x + D + s - A * F, b);
    }

    vec4 k0 = sin(PI * u * vec4(1, 2, 3, 4)), k1 = sin(PI * u * vec4(5, 6, 7, 8));
    float move = dot(q0, k0) + dot(q1, k1);
    float blur = dot(a0, abs(k0)) + dot(a1, abs(k1));
    float reach = thick * 0.5 + max(blur, abs(move)) + 2.0 + glow * 30.0;
    float v = (qt_MultiTexCoord0.y * 2.0 - 1.0) * reach;
    p += n * v;

    vec2 pos = vec2(p.x, centre.y + side * p.y);
    pos.y += drop * (1.0 - smoothstep(bend.x, bend.y, pos.x));
    across = vec3(v, move, blur);
    gl_Position = qt_Matrix * vec4(pos, 0.0, 1.0);
}
