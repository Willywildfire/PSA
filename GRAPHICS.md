# Gràfics de PSA

- Cel: `assets/shaders/atmosphere_sky.gdshader` (capvespre, aurora, estrelles) i `starfield.gdshader`.
- Postprocés: `assets/shaders/post_fx.gdshader`. Paràmetres: `u_bloom`, `u_snow`.
- Muntanyes, gel i mar: `src/rendering/planet_renderer.gd`.
- Pingüins, base, balises i fum d’enlairament (70 partícules fixes): `src/rendering/scenery_renderer.gd`.
- Ocultar la interfície: F10 o el botó ◉.

- Planeta: `assets/shaders/planet_globe.gdshader` (costa lligada a la superfície física).
- Explosions: `rocket_effects.gd::_draw_blast`.

Pendent: redisseny del coet i les flames, braços retràctils, shader d’oceà, núvols atmosfèrics, i nivells LOW/MEDIUM/HIGH.
