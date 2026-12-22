# The Complex

Status: agreed

## Qué es

Un hack&slash cooperativo de alta velocidad para 1 a 4 jugadores (`Config.PARTY_MAX_PLAYERS`),
con cámara isométrica, que se juega en PC, móvil y consola. Es semi-roguelite: cada run empieza
desde cero y las mejoras conseguidas dentro de ella se pierden al terminar, pero la run da una
moneda que compra mejoras permanentes.

Lo que lo diferencia de otros hack&slash (Hades, Diablo u otros de Roblox) es la combinación de:
- **Ritmo sin pausas:** ni pelear contra hordas ni elegir mejoras detiene la acción.
- **Todos empiezan iguales:** el mismo kit base para todo el grupo; cada build se arma desde cero
  durante la run.
- **Acción cooperativa contra un mismo obstáculo:** de 1 a 4 jugadores peleando juntos para superar
  a los jefes, con controles pensados desde el inicio para PC, móvil y consola.

## La idea, en una línea

Hasta cuatro jugadores se abren paso a toda velocidad por The Complex, destrozando hordas en cada
planta y volviendo más fuertes después de cada run.

## Secciones

| | |
|---|---|
| [pillars.md](pillars.md) | Las tres o cuatro cosas de las que trata el juego, y lo que descartan |
| [loop.md](loop.md) | Qué hace el jugador segundo a segundo, en una run y entre runs |
| [systems.md](systems.md) | Cada sistema: sus reglas, sus números, la carpeta de la feature que lo implementa |
| [progression.md](progression.md) | Economía: la moneda permanente, qué la da, Robux y qué se guarda |
| [unlocks.md](unlocks.md) | Lo que compra: el árbol, las habilidades, las ventajas de run y su puesto en el Lobby |
| [content.md](content.md) | Los datos: mapas, armas, personajes, enemigos |
| [ui.md](ui.md) | Cada pantalla y lo que muestra |
| [technical.md](technical.md) | Jugadores por servidor, plataformas, persistencia, presupuesto de rendimiento |
| [scope.md](scope.md) | Hitos: qué entra en la v1 y qué queda fuera explícitamente |

## Estado de un vistazo

| Sección | Estado | Nota |
|---|---|---|
| pillars | agreed | 3 pilares con descartes y fantasía definidos |
| loop | agreed | run de 5 plantas × 5 salas (15–20 min), momento, run, abandono (`HS-03`) y motivos de sesión cerrados |
| systems | agreed | Combate, Mejoras de run, Hub, Grupos (`HS-03`) y Abatido/Revivir (`HS-04`) cerrados. **Combate profundo** (2026-12-03): Dodge offset, Esquiva perfecta, Golpe de Gracia, legibilidad, Rango de Estilo, Élites, Rarezas, Sobrecarga e Infusiones `agreed` con números propuestos (todo `CD-01`–`CD-09` implementado). Falta el pago de 10 Robux |
| progression | drafted | Cenizas: cantidades y reparto en grupo cerrados. Falta el tipo de duplicador y los demás productos de Robux |
| unlocks | drafted | puesto en la pared este, 42 nodos, 3 habilidades libres + 15 por desbloquear y 4 ventajas, con precios. Nodos aprobados; falta revisar las 9 habilidades nuevas |
| content | agreed | 6 arquetipos de enemigo (`HS-01`), 4 jefes Oh/My/Gon/OhMyGon (`HS-02`), estructura de salas y dificultad cerrados |
| ui | agreed | CombatHud (+ Squad Vitals & BossPhase), UpgradeChoice, RunResult (+ Volver al hub) y HubPartyUi implementados; pantalla de Árbol pendiente de Fase 3 |
| technical | agreed | 25 enemigos simultáneos, 30 FPS móvil / 60 FPS PC, Streaming OFF, `Config.HUB_MAX_PLAYERS = 24` (`HS-03`), entrada unificada y descartes técnicos cerrados |
| scope | agreed | Corte jugable, Una planta, Run en solitario (5 plantas + Oh/My/Gon/OhMyGon) y Grupos (Hub aislado, Parties, Teleport y Revivir) implementados en `develop` con `make check` en verde; el teletransporte entre el place del Lobby y el del Run aún no se ha ejecutado |

## Preguntas abiertas

### Corto plazo (Corte jugable → Hito 2)
- **Resuelto (VS-01):** Se mantiene intacto el **Pilar 1** (*todos empiezan iguales*): se retiran las clases fijas de prueba; todos inician con la espada básica, estadísticas iguales y 0 habilidades activas, armando su build desde cero con las elecciones 1-de-3 al inicio y al limpiar cada sala (usando el pool completo de 9 habilidades activas, mejoras de stats y pasivas de movimiento).
- **Resuelto (VS-02):** El Coloso mantiene la combinación embestida → agarre inmediato (esquivable con Dash tras el aturdimiento) y el jefe **Oh** es inmune al hitstun (solo responde a stuns duros al 50% de duración).
- **Resuelto (VS-12 / VS-21):** Al limpiar una sala se abre la puerta blindada norte para pasar manualmente a la siguiente; en PC las tarjetas 1-de-3 se eligen con **`Q` / `E` / `F`** (además de clic/toque/mando).
- **Open:** los números de ajuste del combate (velocidad, dash, combo, vida, daño). No bloquean el código: se ajustan jugando en Studio.

### Combate profundo (referencias DMC, Bayonetta y Hades; `CD-01`–`CD-09`)
- **Resuelto (2026-12-03):** se adoptan Dodge offset, Élites con blindaje (afijos Blindado y Veloz), Esquiva perfecta, legibilidad cooperativa, Rango de Estilo, Rarezas, Golpe de Gracia, Sobrecarga (como tarjeta) e Infusiones con Dúos personales. Se implementan primero Dodge offset y Élites.
- **Resuelto:** pueden ser élite todos los tipos salvo Detonante, Esqueleto y Sabueso.
- **Resuelto (2026-12-03):** dorado = parreable, rojo = esquivar (`CD-03`); Sobrecarga pasiva con R / L3 (`CD-08`); infusiones y Dúos según la propuesta de Claude, a revisar (`CD-09`).

### Hitos posteriores (Run completa, Grupos y v1)
- **Resuelto (`HS-01`–`HS-04`):** Definidos **Artillero** (`area`) y **Voltaico** (`contact`), ataques de **My**, **Gon** y **OhMyGon** (2 fases) en [content.md](content.md); `HUB_MAX_PLAYERS = 24`, `PARTY_INVITE_SECONDS = 20`, privado solo por invitación, traspaso automático de líder, re-escalado por abandono y reglas de revivir (`8` studs, `5 s`, sin reinicio por daño normal, `50%` HP) en [systems.md](systems.md), [loop.md](loop.md) y [technical.md](technical.md).
- **Open:** controles del Lobby. El Lobby usa los controles de personaje por defecto de Roblox como marcador de posición; no hay un diseño de cómo se mueve el jugador por el hub ([technical.md](technical.md), [docs/places.md](../../docs/places.md)).
- **Resuelto (2026-12-22):** la moneda es **Cenizas**, con cantidades y pago completo por jugador; se compra en un puesto en la pared este del Lobby; 3 habilidades libres y el resto por desbloquear, lo que cambia el pool de 9 para todos de `VS-01` ([progression.md](progression.md), [unlocks.md](unlocks.md)).
- **Open:** revisar las 9 habilidades nuevas y cuántas entran en la v1 ([unlocks.md](unlocks.md)). Bloquea `RP-26`.
- **Open:** botones para volver a tirar una oferta y para la cuarta tarjeta ([unlocks.md](unlocks.md)). Bloquea esas dos ventajas.
- **Open:** tipo de duplicador/buffos de Robux ([progression.md](progression.md)). Bloquea la fase de monetización.
