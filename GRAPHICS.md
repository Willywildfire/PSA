# Penguin Space Agency — Gràfics 0.03.1 (revisió r4)

## Direcció artística
Paisatge polar semiestilitzat, llum freda de dia, neu i gel blavosos, metall industrial i taronja PSA. La revisió r4 parteix del ZIP r3: **no modifica el model físic, les col·lisions, el radi, la gravetat ni les masses i dimensions del coet**. La geografia visual de la vista orbital és una aproximació artística; la superfície local i la costa de col·lisió continuen depenent de `CelestialBodyData`.

## Arquitectura i recursos
| Sistema | Implementació |
|---|---|
| Origen flotant | `floating_origin.gd`; totes les posicions físiques són `Vec2D` en metres, transformades a pantalla a l'últim moment. |
| Paisatge | `planet_renderer.gd`; tres panorames SVG de 2048×414 amb serralades, cares rocoses, neu, glaceres i boira; perspectiva i paral·laxi dependents de càmera. Transició a relleu local i globus orbital. Crestes del relleu secundari precalculades, abans de dibuixar. |
| Art vectorial | `assets/svg/polar_ridge_{far,mid,near}.svg`; reproduïbles amb `python3 tools/generate_landscape.py` (llavor fixa). `cloud_bank.svg`, `cloud_cirrus.svg`, `vapor_puff.svg` són textures transparents reutilitzables. |
| Terreny i aigua | Mostres del radi físic; estrats, esquerdes, penya-segat, onades, bandes especulars, gel marí amb facetes, reflex aproximat i deriva lenta. L'aigua està representada en secció 2D; no és una simulació hidrodinàmica. |
| Plataforma | `launchpad_renderer.gd` i `scenery_renderer.gd`: torre amb gelosia, escales, baranes, braços telescòpics, umbilicals, dipòsits, hangar, radom, antena, balises, marques i logotip PSA. Braços/purga reaccionen al compte enrere i es restauren en cancel·lar-lo. |
| PENGUIN-1 | Càpsula, dipòsit, motor i aletes SVG independents, escala d'importació 2× i mipmaps; gradients cilíndrics, panells, marca PENGUIN-1, logo, reblons, finestres i detalls mecànics. Mantenen els identificadors i les dimensions de `RocketPartVisual` per al futur editor modular. |
| Efectes | `rocket_effects.gd`: flama de quatre capes, diamants de Mach, expansió per densitat, transició d'encesa/apagada, raig limitat a la fossa a baixa altitud, vapor i neu, fragments amb gravetat, flaix i ona expansiva. Intensitat de l'impacte ponderada amb velocitat, massa i combustible; fum limitat per densitat. Reiniciar elimina els efectes persistents. |
| Càmera | Seguiment/zoom existent, vibració de càmera en píxels sense modificar física. F10 o ◉ oculta HUD i trajectòria i manté el control de retorn. |
| Núvols | `cloud_layer_renderer.gd`: capes baixa/mitjana/cirrus amb textures irregulars i deriva angular; baixa/mitjana qualitat en redueixen densitat. Núvols orbitals atmosfèrics i sobre el globus. |

## Shaders (CanvasItem / GL Compatibility)
- `atmosphere_sky.gdshader`: color continu segons densitat, altitud i escala; disc/halo solar, dispersió i aurora atenuada a gran altitud. Posició i densitat atmosfèrica informades per `AtmosphereRenderer`.
- `starfield.gdshader`: magnituds i temperatures estables, banda làctia i nebulosa discreta; aparició progressiva en ascens i mapa orbital. Sense parpelleig de magnitud ni cromatisme temporal.
- `planet_globe.gdshader`: mapa determinista de soroll fractal, oceans, costes, casquets, relleu, tundra, vegetació i regions àrides estilitzades, il·luminació direccional i núvols en deriva. Màscara costanera de 2048 mostres de la geografia física i correcció analítica de la badia nord. El globus és una representació 2D artística, no una textura cartogràfica 3D.
- `post_fx.gdshader`: gradació, vinyeta molt suau, neu i bloom per mostreig de mipmaps; desactivat a LOW.

## Qualitat
`SimConfig.quality` és un enter visual (0/1/2), independent de física. HIGH és el valor inicial original; el botó de prova HIGH/MEDIUM/LOW el canvia. El menú definitiu, persistència de preferències i optimització global corresponen a versions posteriors.

| Paràmetre | LOW | MEDIUM | HIGH |
|---|---:|---:|---:|
| Màxim partícules de fum físic visual | 36 | 72 | 110 |
| Neu | 18 | 35 | 55 |
| Espurnes | 26 | 52 | 80 |
| Partícules del vapor de plataforma | 20 | 42 | 70 |
| Mostres del terreny local | 96 | 128 | 160 |
| Segments de cada capa de flama | 7 | 10 | 14 |
| Octaves de soroll del planeta | 3 | 4 | 5 |
| Densitat núvols | 2/3 | 4/5 | 100% |
| Postprocés | Desactivat | Bloom 0,20 | Bloom 0,35 |

Els efectes emesos guarden posicions en metres, no depenen del coet després d'emetre's i tenen límits de quantitat. Els panorames són textures estàtiques, sense regeneració per fotograma. Els elements decoratius es descarten quan queden fora de pantalla o segons el LOD.

## Validació (23/12/2026)
- Godot **4.8 stable oficial**, GL Compatibility al projecte.
- Importació del projecte i execució headless: sense errors observats.
- `tests/run_validation.gd`: 44 comprovacions físiques originals correctes, 0 errors.
- `tests/run_visual_smoke.gd`: 20 comprovacions d'integració correctes, 0 errors. Exercita escena, compte enrere/cancel·lació, ignició/ascens/tall de motor, canvi de càmera a 50 m, 1, 10, 30, 50 i 100 km, costa/illot, vista orbital, qualitat i efectes d'impacte. Les altituds són punts de la càmera de l'assaig, no una trajectòria real completa fins a 100 km.
- `tools/validate_gles3.py`: els quatre fragments compilats amb Mesa OpenGL ES 3.2 després d'adaptar els built-ins de Godot. És una comprovació GLSL separada, no una confirmació de renderització de l'escena en Android.
- Inspecció dels SVG rasteritzats mitjançant Godot: textures no buides i dimensions correctes.

## Limitacions i tasques pendents
- L'entorn de treball té el renderer dummy headless i no permet una pantalla gràfica. No s'han pogut generar captures reals abans/després ni verificar visualment tots els fotogrames a la pantalla. Les transicions, l'estètica final de l'escena, el 60 FPS, consum, GPU i resolucions Android requereixen comprovació real.
- L'aigua té reflexos i onades aproximats, no reflexions dinàmiques completes de les muntanyes ni refracció física. El terreny orbital té biomes procedurals artístics.
- No s'ha generat APK: a l'entorn falten les plantilles Android Godot 4.8, Java SDK, Android SDK/platform-tools i keystore de depuració. El preset està preparat sense contrasenyes/claus.
- No s'ha implementat acceleració temporal, redisseny global del HUD, auditoria general ni editor de construcció modular (versions posteriors).

## Proves i captures al teu ordinador
Descomprimeix, importa `project.godot` amb Godot 4.8 i prem F5. Per comprovar via terminal:
```bash
godot --headless --path . --script res://tests/run_validation.gd
godot --headless --path . --script res://tests/run_visual_smoke.gd
```
Amb una pantalla i Godot executant el renderitzador real:
```bash
godot --path . --script res://tests/run_visual_smoke.gd -- --captures
```
El segon mode genera PNG reals a `user://visual_validation/` i imprimeix el camí. No és necessari per jugar.
