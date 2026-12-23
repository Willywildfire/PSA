# DEVELOPMENT.md — Penguin Space Agency (v0.03.1)

## Arquitectura
- **Motor**: Godot 4.2+ (`GL Compatibility`), paisatge Android `1920x1080`, 60 FPS, offline.
- **Precisió**: coordenades i gravetat en doble precisió (`Vec2D`, `CelestialBodyData`) amb `FloatingOrigin` per evitar jitter lluny de Polàris.
- **Arrel de composició**: `scenes/main.tscn` -> `src/main.gd` (`MainWorld`).

## Constants físiques clau (`src/config/sim_config.gd`)
| Paràmetre | Valor |
|---|---|
| Planeta `Polàris` | $R = 300.000\text{ m}$, $g_0 = 9{,}8\text{ m/s}^2$ ($\mu = 8{,}82\times 10^{11}\text{ m}^3/\text{s}^2$) |
| Atmosfera | $H_{\text{top}} = 50.000\text{ m}$, escala $H = 7.500\text{ m}$, fade $45\text{–}50\text{ km}$, $\rho_0 = 1{,}225\text{ kg/m}^3$, $P_0 = 101.325\text{ Pa}$ |
| Massa `PENGUIN-1` | $3.000\text{ kg}$ seca + $7.000\text{ kg}$ combustible = $10.000\text{ kg}$ humida |
| Motor | $180\text{ kN}$ / $270\text{ s}$ (SL) → $200\text{ kN}$ / $300\text{ s}$ (VAC), $\dot{m} \approx 67{,}98\text{ kg/s}$, $t_{\text{burn}} \approx 102{,}97\text{ s}$ |
| $\Delta v$ teòric | $\approx 3.188\text{ m/s}$ (SL) / $\approx 3.542\text{ m/s}$ (VAC) |
| Vel. orbital / escapament | $v_{\text{circ}}(50\text{ km}) \approx 1.587{,}45\text{ m/s}$ · $v_{\text{esc}}(0\text{ km}) \approx 2.424{,}87\text{ m/s}$ |
| Estabilitat estàtica | CoM humit $5{,}465\text{ m}$ · CoP amb aletes $2{,}840\text{ m}$ (SM $+2{,}625\text{ m}$) · sense aletes $6{,}200\text{ m}$ (SM $-0{,}735\text{ m}$) |

## Controls
- **Teclat (escriptori)**:
  - `W` / `S`: augmentar / reduir potència del motor.
  - `A` / `D`: rotació esquerra / dreta.
  - `Enter` (o `KP Enter`): iniciar / cancel·lar compte enrere de llançament.
  - `X`: tallar motor (o cancel·lar compte enrere) · `Z`: potència al `100%`.
  - `T`: commutar SAS · `V`: mostrar/oculta trajectòria.
  - `Espai`: pausa / reprendre · `R`: reiniciar.
  - `C` / `Home`: centrar càmera · `L`: vista base/plataforma · `P`: vista planeta complet.
- **Tàctil / Ratolí**: lliscador vertical de potència (`ThrottleSlider`), botons multitàctils de rotació (`HoldTouchButton`), gestos de pinça/arrossegament per càmera i botons del HUD per a `LLANÇAR`, `TALLAR [X]`, `SAS`, `Trajectòria`, `Aero`, `Aletes`, `Vectors`, `Vibració`, `Debug` i commutador `PENGUIN-1` / `Sonda`.

## Validació
Executa les proves headless amb Godot 4.2+:
```bash
godot --headless --path penguin_space_agency --script res://tests/run_validation.gd
```

## Estructura dels paquets v0.03
1. `penguin_space_agency_v0.03_part1.zip` (31 fitxers): configuració, shaders, SVGs, càmera, física v0.03, renderitzadors base i `debug_hud.gd`.
2. `penguin_space_agency_v0.03_part2a.zip` (7 fitxers): `scenes/main.tscn`, `scenes/ui/debug_hud.tscn`, `src/main.gd`, `src/entities/penguin_rocket.gd`, `src/rendering/rocket_effects.gd`, `src/rendering/rocket_part_visual.gd`, `src/rendering/trajectory_renderer.gd`.
3. `penguin_space_agency_v0.03_part2b.zip` (8 fitxers): `scenes/ui/flight_hud.tscn`, `src/ui/flight_hud.gd`, `src/ui/attitude_gauge.gd`, `src/ui/throttle_slider.gd`, `src/ui/hold_touch_button.gd`, `tests/run_validation.gd`, `CHANGELOG.md`, `DEVELOPMENT.md`.
4. `penguin_space_agency_v0.03_complete.zip` (46 fitxers): projecte sencer llest per descomprimir i obrir a Godot 4.2+.

## Gràfics (revisió actual)
- Braços i detalls de la torre: `launchpad_renderer.gd::_draw_tower_details`.
- Flames: `rocket_effects.gd::_draw_engine_flame` i `_plume`.
- Qualitat: `SimConfig.quality` (0-2) controla el fum d’enlairament, la resplendor i el postprocés (LOW el desactiva, neu inclosa).
