# Changelog — Penguin Space Agency

## 0.03.2-r1 — Time Warp
- Gestor central `src/physics/time_warp.gd`: Pausa, x0.25, x0.5, x1, x2, x5, x10, x25, x50, x100. Mateix pas fix (1/60 s), més o menys passos; sense `Engine.time_scale`.
- Límits comprovats a cada pas: motor x5, atmosfera x10, espai x100; a prop del terreny, impacte i reinici: x1. El límit rebaixa la selecció i no torna a pujar sol.
- Pressupost de CPU de 8 ms per fotograma i màxim 100 passos per tic; el retard no s'acumula. L'indicador mostra el ritme real.
- Tecles `+`, `-`, `1`, `P` (i `Espai`); botons tàctils i indicador. La vista del planeta passa de `P` a `M`.
- Proves noves: `tests/run_time_warp.gd`.

## 0.03.1-r2 — millora gràfica del planeta
- Oceà i terreny: una sola malla contínua amb shader (`polar_surface.gdshader`). Eliminades les columnes verticals i les bandes planes; fons costaner, degradats, onades, reflexos, escuma, neu, gel, roca i penya-segats.
- El mostreig inclou les costes exactes, de manera que el dibuix segueix el perfil de col·lisió.
- Muntanyes: tres capes de paral·laxi per shader (`polar_mountains.gdshader`), amb perfils irregulars, esperons, neu i boira. Substitueixen els triangles i el panorama SVG.
- Gel marí amb siluetes irregulars; retirades les línies d'onades, esquerdes i estrats dibuixades a part.
- Globus: costes deformades amb soroll, profunditat oceànica, relleu, casquets irregulars, gel marí i badia polar sense vores rectes. La qualitat ja no canvia la geografia.
- Cel: aurora de cortines irregulars i raigs solars sense patró periòdic.
- Soroll sense `sin()` compartit (`noise_common.gdshaderinc`); validador GLES3 adaptat.
- Sense canvis a física, coet, UI, radi ni gravetat.

## 0.03.1-r1 — redisseny visual del Penguin-1 (pas 1/8)
- Nous SVG per a càpsula, dipòsit, motor i aletes: volum, panells, metall, finestra, emblema PSA i inscripció PENGUIN-1.
- Mateixes mides i punts d'encaix: sense canvis de codi, física, col·lisions, controls ni UI.

## 0.03.1 — llum del motor
- Nou `src/rendering/engine_glow.gd`: halo a la tovera i bassa de llum càlida al terra i la plataforma; s'esvaeix en 90 m i es desactiva en qualitat LOW. Només visual.

## 0.03.1 — r4 (revisió gràfica, Godot 4.8)
- Tres panorames polars vectorials originals, amb paral·laxi dependent de càmera, glaceres, neu, boira i relleu precalculat.
- Cel polar diürn continu, estrelles sense parpelleig, núvols texturats irregulars i glacials, transició de la superfície al globus i millora dels biomes orbitals.
- Mar amb bandes especulars, gel animat, facetes i reflexos simulats.
- Plataforma amb braços telescòpics, purga durant el compte enrere, cancel·lació reversible, formigó texturat, marques i logo PSA.
- Redisseny dels quatre components del Penguin-1, identificació vectorial PENGUIN-1, metall, detall i importació 2×.
- Fum de textura suau amb límits segons qualitat, flama progressiva, correcció de la fossa de gasos, temperatura visual del motor i explosió ponderada per massa, combustible i velocitat.
- F10 / ◉ oculta la trajectòria també; control provisional LOW/MEDIUM/HIGH.
- Configuració Android conservada i documentada. Validació headless: 44 proves físiques + 20 d'integració correctes. Quatre shaders comprovats amb GLSL ES adaptat. Sense APK ni captures de pantalla reals en aquest entorn.
- Cap modificació a `src/physics/`, `SimConfig` ni `tests/run_validation.gd`. Versió de producte mantinguda a 0.03.1; r4 identifica el lliurament de treball.


## v0.03.1 (revisió gràfica)
- Fum, neu i resplendor a l’enlairament, balises, canonada, mode sense interfície (F10 / ◉) i exportació Android.

## v0.03.1 (revisió r3) — Nou ambient
- Capvespre polar amb aurora i estrelles, serralades per capes, pingüins, iglús, focus i bandera.

## v0.03.1 (revisió r2) — Millora gràfica (Godot 4.8)
- Cel més profund i raigs de sol; muntanyes amb carena, neu i boirina; gradients al gel, roca i mar.
- Postprocés (resplendor, color, vinyeta), neu i tema nou per a la interfície.

## [0.03.1] — Poliment Visual Polar (GL Compatibility)
Canviat
- Sense canvis a la física (`src/physics/*`, `SimConfig`, `tests/run_validation.gd` intactes).
- `assets/shaders/starfield.gdshader`: nebulosa freda/turquesa amb soroll fractal lleuger de 2 octaves, quarta capa d'estrelles de fons i pics de difracció de 4 puntes en estrelles brillants amb lleugera variació cromàtica.
- `assets/shaders/atmosphere_sky.gdshader`: conserva la identitat d'altitud racionalitzada sincronitzada amb `AtmosphereSystem` (H = 7.500 m, fade 45–50 km), i afegeix dispersió de Mie / disc solar, escalfament crepuscular a l'horitzó, ombrejat dia/nit a l'anell orbital i cintes d'aurora polar animades (10,5–52 km).
- `src/rendering/atmosphere_renderer.gd`: permet que `u_star_visibility` baixi a `0.0` a baixa altitud densa (`atmo_ratio > 0.72`) per a un cel diürn net, i sincronitza `u_time`, `u_sun_dir`, `u_aurora_strength` i `u_nebula_strength`.
- `src/rendering/planet_renderer.gd`: globus orbital amb plataforma continental, ombrejat de terminador dia/nit i halo turquesa; 3 capes de muntanyes locals amb boira aèria progressiva; estrat geològic mitjà i esquerdes glacials; penya-segat costaner a +240 m amb escuma; ones animades i reflexos solars a la badia Est; blocs de gel bisellats i silueta del far polar ("El far del sud") a l'illot de +2.000 m.
- `src/rendering/cloud_layer_renderer.gd`: deriva eòlica diferenciada per capa (baixa, mitjana, cirrus i orbital) fent servir `delta`, amb núvols esculpits amb cresta il·luminada i ombra inferior freda.
- `src/rendering/launchpad_renderer.gd`: hangar polar, dipòsits criogènics esfèrics LOX/LH2, cúpula de telemetria, deflector metàl·lic interior a la fossa, focus de llum volumètrica cap al coet, columna de purga criogènica des de la torre i partícules de neu arrossegada pel vent.
- `src/rendering/rocket_effects.gd`: fins a 4 diamants de Mach animats en atmosfera densa, fums volumètrics amb halo/ombra/cresta, boira criogènica en repòs a plataforma, flaix inicial i doble ona expansiva en explosions, i cràters amb brasers persistents.

[0.03] — Atmosfera Real, Combustible, Aerodinàmica i Predicció de Trajectòria
### Afegit
- **Model atmosfèric unificat (`src/physics/atmosphere_system.gd`)**: densitat i pressió exponencials ($H = 7.500\text{ m}$), suavitzat hermític entre $45\text{ km}$ i $50\text{ km}$, temperatura polar, velocitat del so, nombre de Mach i pressió dinàmica ($q$). Font única compartida entre física i shader del cel (`atmosphere_sky.gdshader`).
- **Propulsió de massa variable i combustible (`src/physics/propulsion_system.gd`)**: massa seca de $3.000\text{ kg}$ + $7.000\text{ kg}$ de combustible ($10.000\text{ kg}$ en humit), compensació d'altitud per a empenta ($180\text{ kN}$ SL / $200\text{ kN}$ VAC) i $I_{sp}$ ($270\text{ s}$ SL / $300\text{ s}$ VAC) amb cabal màssic constant ($\dot{m} \approx 67{,}98\text{ kg/s}$, cremat $\approx 102{,}97\text{ s}$), càlcul de $\Delta v$ restant (Tsiolkovsky), centre de masses (CoM), centre de pressió (CoP), marge estàtic i moment d'inèrcia dinàmic.
- **Aerodinàmica i estabilitat (`src/physics/aerodynamics_system.gd`)**: resistència direccional (frontal, cua i lateral), pic d'ona transònic al voltant de Mach $1{,}02$, parell restaurador weathercock amb amortiment físic + sòl d'amortiment crític ($\zeta = 0{,}72$) quan $SM > 0$, inestabilitat sense aletes ($SM < 0$) i indicador d'escalfament aerodinàmic ($\propto \sqrt{\rho}\,v^3$).
- **Predictor de trajectòria (`src/physics/trajectory_predictor.gd`)**: classificació `SUBORBITAL`, `ORBIT` i `ESCAPE`, elements keplerians exactes al buit, integració numèrica amb drag dins l'atmosfera, càlcul d'apoapsi (AP), periapsi (PE), temps a AP/PE i punt d'impacte.
- **Renderitzat de trajectòria (`src/rendering/trajectory_renderer.gd`)**: anell del límit atmosfèric de $50\text{ km}$, estela real de vol, corba predita discontínua, marcadors AP/PE i `X` d'impacte.
- **HUD de vol v0.03 (`scenes/ui/flight_hud.tscn`, `src/ui/flight_hud.gd`)**: barra de combustible, $\Delta v$, temps de cremat, massa, $I_{sp}$, Mach, $q$, atmosfera %, calor %, drag, marge estàtic, AP/PE, `T -> AP`, avisos dinàmics (reserva, esgotat, calor, inestabilitat), selectors de trajectòria `[V]`, aerodinàmica, aletes i vectors CoM/CoP, i informe post-vol ampliat (Max Q, Mach màxim, pèrdues de $\Delta v$).
- **Vectors de depuració i efectes**: visualització de CoM, CoP i vectors $V$, $D$, $F$ dins `penguin_rocket.gd`; efectes transònics i d'escalfament a `rocket_effects.gd` i `rocket_part_visual.gd`.
- **Proves unitàries i d'integració (`tests/run_validation.gd`)**: validació headless de l'atmosfera, propulsió, aerodinàmica, predicció de trajectòria, integració `PhysicsWorld.step()` (incloent `fuel_exhausted`) i classificació d'impactes.

## [0.02] — Primer Coet Funcional (`PENGUIN-1`)
- Coet modular `PENGUIN-1` (càpsula, dipòsit, aletes i motor) amb compte enrere de 3 s, ignició, control d'empenta/rotació multitàctil, SAS, càmera amb vibració en pantalla i classificació d'aterratge.
- `FlightHud`, `AttitudeGauge`, `ThrottleSlider`, `HoldTouchButton` i efectes de ploma/explosió.

## [0.01] — Base Planetària i Física
- Planeta `Polàris` ($R = 300\text{ km}$, $g_0 = 9{,}8\text{ m/s}^2$), vectors 64-bit (`Vec2D`), origen flotant (`FloatingOrigin`), `TestProbe`, càmera orbital amb gestos tàctils, capa de núvols, shaders d'estrelles i atmosfera, i `DebugHud`.
