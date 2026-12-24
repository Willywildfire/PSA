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
