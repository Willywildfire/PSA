# GRAPHICS.md — Penguin Space Agency (v0.03.1)

Documentació de l'arquitectura gràfica, shaders, partícules, recursos visuals, nivells de detall i limitacions de la versió **0.03.1**.

## 1. Arquitectura gràfica
- **Motor / Renderitzador**: Godot 4.8 amb **GL Compatibility** (compatible amb Android ARM64-v8a).
- **Resolució de referència**: `1920 × 1080` horitzontal adaptable (`canvas_items`, `expand`).
- **Origen flotant**: `FloatingOrigin` manté les coordenades físiques en doble precisió (`Vec2D`) i transforma a píxels de pantalla sense *jitter* a gran altitud ni en vista orbital.
- **Mode cinematogràfic**: tecla `F10` (escriptori) o botó flotant `◉` (mòbil) per ocultar/recuperar la interfície.

## 2. Shaders (`assets/shaders/`)
| Shader | Funció principal | Paràmetres clau |
|---|---|---|
| `atmosphere_sky.gdshader` | Cel polar continu sincronitzat amb `AtmosphereSystem` (`H = 7.500 m`, fade `45–50 km`), dispersió Mie solar, capvespre polar, aurora boreal (12–52 km) i halo orbital. | `u_cam_altitude_m`, `u_meters_per_pixel`, `u_cam_up`, `u_sun_dir`, `u_aurora_strength` |
| `planet_globe.gdshader` | Vista planetària de Polàris des de l'espai. Línia de costa enllaçada amb la superfície física mitjançant `u_land`. | `u_land`, `u_sun`, `u_octaves` (3/4/5 segons qualitat) |
| `starfield.gdshader` | Fons espacial multicapa amb magnituds i temperatures de color variades, Via Làctia subtil, nebuloses tènues i *diffraction spikes*. | `u_star_visibility`, `u_parallax_offset`, `u_nebula_strength` |
| `post_fx.gdshader` | Postprocés de pantalla: bloom suau només en fonts lluminoses saturades, correcció de color, vinyeta, neu polar prop del terra i *dithering*. | `u_bloom`, `u_snow` |

## 3. Renderitzadors (`src/rendering/`)
- **`PlanetRenderer`**: vista orbital (`planet_globe.gdshader`) + vista local amb 3 capes de muntanyes facetades en perspectiva atmosfèrica, estrats geològics, esquerdes glacials, penya-segat costaner (+240 m), onades animades amb reflexos solars, icebergs flotants i far del sud (+2.000 m).
- **`LaunchpadRenderer`**: plataforma de formigó amb fossa deflector de flames, hangar de muntatge, dipòsits criogènics esfèrics, radom de telemetria, llums LED volumètrics, purga criogènica umbilical, neu aixecada pel vent i **braços de servei retràctils** (`_draw_tower_details`) que es retiren durant el compte enrere i es restauren en cancel·lar.
- **`SceneryRenderer`**: colònia de pingüins, iglús, fanals, bandera animada, balises de torre i fum d'enlairament en *pool* fix sense crear nodes.
- **`CloudLayerRenderer`**: 3 capes locals (cumulus baixos, estratocumulus intermedis, cirrus alts) + franges meteorològiques orbitals amb deriva diferent per altitud.
- **`AtmosphereRenderer`**: sincronitza `starfield.gdshader`, `atmosphere_sky.gdshader` i la neu de `post_fx.gdshader` amb l'altitud i el zoom reals.
- **`RocketEffects`**: flama multicapa dependent de la potència i pressió atmosfèrica (amb diamants de xoc en atmosfera i expansió ampla al buit), fum volumètric persistent, neu aixecada, con transònic (Mach ~1), brillantor de reentrada, explosions dinàmiques (`_draw_blast` + partícules + fragments amb gravetat) i cràters amb brases.
- **`RocketPartVisual`**: renderització modular de les parts del coet (`penguin1_capsule.svg`, `penguin1_tank.svg`, `penguin1_engine.svg`, `penguin1_fins.svg`) reutilitzables per a l'editor de la v0.04.

## 4. Nivells de qualitat gràfica (`SimConfig.quality`)
Controlables en temps real amb el botó `LOW / MEDIUM / HIGH` al marge dret (el menú definitiu arribarà a la v0.03.3). No alteren mai la física:

| Paràmetre | `LOW` (0) | `MEDIUM` (1) | `HIGH` (2) |
|---|---|---|---|
| `planet_globe.gdshader` (`u_octaves`) | 3 | 4 | 5 |
| `post_fx.gdshader` (PostLayer) | Desactivat | Activat (`u_bloom = 0.20`) | Activat (`u_bloom = 0.35`) |
| Neu de pantalla i vent de plataforma | Desactivada | Activa (14 partícules) | Activa (24 partícules) |
| Fum d'enlairament (`SceneryRenderer`) | 20 partícules | 42 partícules | 70 partícules |
| Brases d'explosió (`_draw_blast`) | 10 | 18 | 30 |
| Onades d'oceà (`PlanetRenderer`) | 32 | 60 | 90 |
| Densitat de núvols locals | 1/3 | 1/2 | Tots |
| Nebulosa (`u_nebula_strength`) | 0.45 | 0.80 | 1.00 |

## 5. Recursos visuals (`assets/svg/`)
- `penguin1_capsule.svg`, `penguin1_tank.svg`, `penguin1_engine.svg`, `penguin1_fins.svg` (amb ombrejat cilíndric, juntes, reblons, finestra amb reflex, emblema PSA i tovera metàl·lica).
- `launchpad_tower.svg`, `psa_logo.svg`, `beacon_icon.svg`, `test_probe.svg`.

## 6. Limitacions detectades
- L'entorn d'execució actual no disposa del binari de Godot 4.8 ni de l'SDK d'Android, de manera que les proves headless (`tests/run_validation.gd`), les captures reals de pantalla i la compilació de l'APK de depuració s'han d'executar localment a Godot 4.8.
