"""Optional Linux/Mesa GLSL syntax check for PSA canvas shaders.
Maps Godot canvas uniforms/built-ins into a minimal GLSL ES 3.0 fragment
wrapper. It checks shader code paths on a real EGL/GLES compiler, but is
not a substitute for Godot GL Compatibility screenshots / device testing.
No third-party Python packages are needed.
"""
import ctypes as C
from pathlib import Path
import re
import sys

EGL = C.CDLL("libEGL.so.1")
GL = C.CDLL("libGLESv2.so.2")
P, U, I, S = C.c_void_p, C.c_uint, C.c_int, C.c_char_p

def bind(lib, name, args, restype):
    fn = getattr(lib, name)
    fn.argtypes = args
    fn.restype = restype
    return fn

platform = bind(EGL, "eglGetPlatformDisplay", [U,P,P], P)
init = bind(EGL, "eglInitialize", [P,C.POINTER(I),C.POINTER(I)], U)
bind_api = bind(EGL, "eglBindAPI", [U], U)
choose = bind(EGL, "eglChooseConfig", [P,C.POINTER(I),C.POINTER(P),I,C.POINTER(I)], U)
surface = bind(EGL, "eglCreatePbufferSurface", [P,P,C.POINTER(I)], P)
context = bind(EGL, "eglCreateContext", [P,P,P,C.POINTER(I)], P)
make_current = bind(EGL, "eglMakeCurrent", [P,P,P,P], U)

dpy = platform(0x31DD, None, None)  # EGL_PLATFORM_SURFACELESS_MESA
major, minor = I(), I()
if not dpy or not init(dpy,C.byref(major),C.byref(minor)):
    sys.exit("EGL surfaceless unavailable")
assert bind_api(0x30A0)  # GLES
attrs = (I*13)(0x3033,1,0x3040,0x40,0x3024,8,0x3023,8,0x3022,8,0x3021,8,0x3038)
cfg,n = P(),I()
assert choose(dpy,attrs,C.byref(cfg),1,C.byref(n)) and n.value > 0
surf=surface(dpy,cfg,(I*5)(0x3057,8,0x3056,8,0x3038))
ctx=context(dpy,cfg,None,(I*3)(0x3098,3,0x3038))
assert surf and ctx and make_current(dpy,surf,surf,ctx)
get_string=bind(GL,"glGetString",[U],S)
print("GLES:",get_string(0x1F02).decode(),get_string(0x1F01).decode())

create=bind(GL,"glCreateShader",[U],U)
source=bind(GL,"glShaderSource",[U,I,C.POINTER(S),C.POINTER(I)],None)
compile_shader=bind(GL,"glCompileShader",[U],None)
getiv=bind(GL,"glGetShaderiv",[U,U,C.POINTER(I)],None)
getlog=bind(GL,"glGetShaderInfoLog",[U,I,C.POINTER(I),P],None)
delete=bind(GL,"glDeleteShader",[U],None)

header = """#version 300 es
precision highp float;
precision highp int;
in vec2 UV;
out vec4 COLOR;
uniform float TIME;
uniform vec2 SCREEN_PIXEL_SIZE;
#define SCREEN_UV UV
#define FRAGCOORD gl_FragCoord
#define TAU 6.283185307179586
"""
base=Path(__file__).resolve().parents[1]/"assets"/"shaders"
failures=0
for f in sorted(base.glob("*.gdshader")):
    txt=f.read_text()
    txt=re.sub(r'#include\s+"res://assets/shaders/([^"]+)"', lambda m:(base/m.group(1)).read_text(), txt)
    txt=re.sub(r"void vertex\(\)\s*\{[^}]*\}", "", txt)
    txt=re.sub(r"^varying ", "in ", txt, flags=re.M)
    txt=re.sub(r"^\s*shader_type\s+canvas_item\s*;", "",txt,flags=re.M)
    # Godot-specific annotations and initializers are supplied by Godot at runtime.
    txt=re.sub(r"uniform\s+(\w+)\s+(\w+)\s*(?:\:[^;=]+)?(?:=[^;]+)?;",r"uniform \1 \2;",txt)
    txt=txt.replace("void fragment()", "void main()")
    data=(header+txt).encode()
    sh=create(0x8B30)
    pointer=S(data)
    source(sh,1,C.byref(pointer),None)
    compile_shader(sh)
    status=I()
    getiv(sh,0x8B81,C.byref(status))
    loglen=I()
    getiv(sh,0x8B84,C.byref(loglen))
    if status.value:
        print("[OK]",f.name)
    else:
        failures+=1
        buf=C.create_string_buffer(max(loglen.value,1))
        getlog(sh,len(buf),None,buf)
        print("[FAIL]",f.name,buf.value.decode())
    delete(sh)
sys.exit(1 if failures else 0)
