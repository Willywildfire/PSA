"""Generate original Polaris backdrop art (deterministic, standard library only).
The resulting SVGs are imported as static textures by Godot; no runtime generation.
"""
from pathlib import Path
import math
import random

BASE = Path(__file__).resolve().parents[1] / "assets" / "svg"
W, H = 3072, 620

def pts(p):
    return " ".join(f"{x:.1f},{y:.1f}" for x,y in p)

def poly(p, fill, opacity=1):
    return f'<polygon points="{pts(p)}" fill="{fill}" opacity="{opacity:.3f}"/>'

def line(p, stroke, width, opacity=1):
    return f'<polyline points="{pts(p)}" fill="none" stroke="{stroke}" stroke-width="{width}" opacity="{opacity:.3f}" stroke-linecap="round" stroke-linejoin="round"/>'

def mix(a, b, t):
    return tuple(int(x+(y-x)*t) for x,y in zip(a,b))

def rgb(c):
    return "#%02x%02x%02x" % c

def ridge_layer(name, seed, summit, amplitude, colors):
    rng = random.Random(seed)
    rock, shadow, lit, snow, ice, fog = colors
    # A hand-shaped series of broad massifs and saddles, then seeded erosion detail.
    anchors = [(0, .34),(.055,.48),(.103,.86),(.144,.56),(.185,.72),(.236,.22),
               (.278,.39),(.336,.96),(.371,.74),(.404,.83),(.454,.38),(.504,.63),
               (.544,.29),(.591,.81),(.625,.97),(.671,.56),(.714,.77),(.754,.31),
               (.804,.46),(.856,.85),(.889,.52),(.924,.69),(.965,.38),(1,.34)]
    # Each horizon has its own massifs, not a rescaled copy of one ridge.
    anchors = [(x, min(.99,max(.16,z+rng.uniform(-.13,.13)))) if 0 < x < 1 else (x,.34) for x,z in anchors]
    points=[]
    for i, ((x0,z0),(x1,z1)) in enumerate(zip(anchors, anchors[1:])):
        for j in range(7):
            t=j/7
            x=(x0+(x1-x0)*t)*W
            z=(z0+(z1-z0)*t) + math.sin(t*math.pi)*rng.uniform(-.075,.075)
            y = summit - amplitude*z
            points.append((x,y))
    points.append((W,summit-amplitude*anchors[-1][1]))
    # Profile clipped rock/snow facets to prevent protrusions above ridge.
    outline=points+[(W,H),(0,H)]
    defs=f'''<defs>
    <linearGradient id="rock" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{rgb(lit)}"/><stop offset="1" stop-color="{rgb(rock)}"/></linearGradient>
    <linearGradient id="fog" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{rgb(fog)}" stop-opacity="0"/><stop offset="0.76" stop-color="{rgb(fog)}" stop-opacity="0.07"/><stop offset="1" stop-color="{rgb(fog)}" stop-opacity="0.58"/></linearGradient>
    <clipPath id="massif">{poly(outline, "#ffffff")}</clipPath>
    </defs>'''
    out=[f'<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="414" viewBox="0 0 {W} {H}">',defs,poly(outline,"url(#rock)"),'<g clip-path="url(#massif)">']
    # Asymmetric ridges with alternating rock and lit faces. All reflect light from upper right.
    for i in range(len(points)-1):
        a,b=points[i],points[i+1]
        height=H-min(a[1],b[1])
        foot_x=(a[0]+b[0])/2+rng.uniform(-85,85)
        foot=(foot_x,H-rng.uniform(0,55))
        breakp=(a[0]+(foot_x-a[0])*.48,a[1]+(H-a[1])*.44)
        face=rgb(mix(shadow,lit,rng.uniform(.16,.42) if b[1]<a[1] else rng.uniform(.53,.86)))
        out.append(poly([a,b,foot,breakp],face,.88))
        if i%2==0:
            end=(foot_x+rng.uniform(15,55),H)
            out.append(poly([b,breakp,end],rgb(shadow),rng.uniform(.24,.50)))
        # Irregular snow tongues on high terrain and small streaks following gullies.
        snowline=summit-amplitude*.42+rng.uniform(-20,25)
        if min(a[1],b[1])<snowline:
            d=rng.uniform(.20,.46)
            tip=(a[0]+(foot_x-a[0])*d, a[1]+height*d)
            tip2=(b[0]+(foot_x-b[0])*d*.52,b[1]+height*d*.52)
            out.append(poly([a,b,tip2,tip,(a[0]+(foot_x-a[0])*.10,a[1]+height*.13)],rgb(snow if b[1]>a[1] else mix(ice,snow,.36)),rng.uniform(.72,.98)))
        if i%3==0:
            p0=(a[0]+4,a[1]+height*.27)
            p1=(a[0]+(foot_x-a[0])*.48+rng.uniform(-8,8),a[1]+height*.52)
            p2=(foot_x+rng.uniform(-12,12),H-22)
            out += [line([p0,p1,p2],rgb(shadow),rng.uniform(.8,2.1),.37),line([(p0[0]+4,p0[1]),(p1[0]+6,p1[1]),(p2[0]+4,p2[1])],rgb(ice),1.2,.25)]
    # Broad glacier channels from saddles down to the valley floor, with serac lines.
    for k in [3,9,14,20]:
        x=anchors[k][0]*W
        y=summit-amplitude*anchors[k][1]
        w=rng.uniform(25,62)
        f=x+rng.uniform(-75,65)
        out.append(poly([(x-w*.5,y+7),(x+w*.3,y+12),(f+w*1.25,H),(f-w*1.1,H)],rgb(ice),.58))
        out.append(poly([(x+3,y+12),(x+w*.3,y+12),(f+w*1.25,H),(f+w*.35,H)],rgb(snow),.32))
        for j in range(6):
            t=.27+j*.105; cx=x+(f-x)*t; cy=y+(H-y)*t
            out.append(line([(cx-w*t,cy),(cx+w*.3,cy+4),(cx+w*t,cy+1)],rgb(shadow),1.8,.33))
    out.append(f'<rect width="{W}" height="{H}" fill="url(#fog)"/></g></svg>')
    (BASE / name).write_text("\n".join(out))

ridge_layer("polar_ridge_far.svg", 78, 550, 485, [(101,143,169),(95,132,161),(157,193,210),(229,244,249),(178,214,228),(190,219,232)])
ridge_layer("polar_ridge_mid.svg", 93, 586, 380, [(55,95,126),(45,78,109),(105,151,176),(222,244,252),(127,188,216),(132,190,207)])
ridge_layer("polar_ridge_near.svg", 119, 608, 300, [(37,71,99),(36,62,87),(83,137,166),(215,241,249),(106,181,206),(108,164,188)])
