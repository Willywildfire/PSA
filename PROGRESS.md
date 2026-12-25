# Progrés — millora gràfica 0.03.1 (8 passos)

## Pas 1/8: coet — fet
- assets/svg/penguin1_{capsule,tank,engine,fins}.svg redissenyats; segueixen sent peces modulars.
- El text és vectorial (traços), perquè l'importador SVG de Godot no dibuixa <text>.

## Proves (Godot 4.8, Linux)
- Importació sense errors.
- tests/run_validation.gd: 44 OK, 0 errors.
- tests/run_visual_smoke.gd amb captures (OpenGL, pantalla virtual): 36 OK, 0 errors.
- No provat en un dispositiu Android ni exportat a APK.

## Passos 2-8
Pendents.

## Planeta 0.03.1-r2 — fet
- Oceà, terreny, muntanyes, globus i aurora redibuixats (vegeu CHANGELOG).
- Godot 4.8, Linux, OpenGL per programari (llvmpipe): importació, 44/44 física, 36/36 integració gràfica, 6/6 shaders GLES3.
- Captures revisades a diversos zooms, de la plataforma al planeta sencer.
- Pendent: provar rendiment i aspecte en un dispositiu Android (no exportat a APK).
- Conegut: la costa de +240 m és una paret física (194 m a 239,9 m; 0 m a 240,1 m). Es dibuixa fidelment; suavitzar-la requeriria canviar el perfil de col·lisió.

## 0.03.2-r1 Time Warp — fet
- Godot 4.8, Linux headless / OpenGL per programari: time warp 47/47, física 44/44, integració gràfica 36/36.
- Mateix vol x1/x2/x5: idèntic amb controls al mateix pas. Amb controls entre fotogrames: fins a 28 m, 0,65 m/s i 3,4 kg a x5.
- Mesurat: ~92 µs per pas; x100 demanat dona ~x90 en aquesta màquina.
- Pendent: provar en un dispositiu Android.
- Limitacions: sense propagació analítica (una òrbita llarga continua integrant cada pas); sense interpolació visual (x0.25 es veu a 15 Hz); les partícules i animacions decoratives van en temps real.
