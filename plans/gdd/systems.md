# Sistemas

Status: drafted

## Hub

`server/features/hub/`

**Qué hace:** es el mundo donde aparece el jugador al entrar al juego y desde donde arma su grupo.

**Reglas:**

- En el hub cada jugador está solo: no ve los avatares de los demás jugadores del servidor. Los
  demás existen para él únicamente en la lista de jugadores. Así el hub se siente como su
  espacio propio, y el grupo es algo que elige formar, no gente que se le cruza.
- La lista muestra a los jugadores conectados a ese mismo servidor de hub, nada más. Ver
  jugadores de otros servidores no está en la v1.

**Números:**

| | |
|---|---|
| Jugadores por servidor de hub | 24 (`Config.HUB_MAX_PLAYERS`) |

**Habla con el cliente mediante:** la lista se arma con los jugadores del servidor; el estado de
grupo de cada uno se publica como atributos del jugador (ver Grupos). *(Cerrado en `HS-03`: 24
jugadores por servidor de hub para equilibrar población y legibilidad en móvil.)*

---

## Grupos

`server/features/party/`

**Qué hace:** permite formar un grupo de 1 a 4 jugadores en el hub y llevarlo a una run.

**Reglas:**

- Todo jugador empieza sin grupo. Si inicia una run sin grupo, juega solo: un grupo de 1.
- Quien crea el grupo es el líder. Solo el líder inicia la run.
- Un grupo es **abierto** o **privado**, y lo elige el líder.
  - **Abierto:** cualquier jugador del hub puede entrar sin pedir permiso mientras haya sitio.
  - **Privado:** solo se entra por invitación del líder, que el invitado acepta o rechaza.
- El grupo tiene un máximo de 4 jugadores (`Config.PARTY_MAX_PLAYERS`). Un grupo lleno no acepta
  a nadie más, sea abierto o privado.
- Cuando empieza la run, el grupo queda cerrado: nadie entra a mitad de una run. Quien quiera
  sumarse espera a que el grupo vuelva al hub.
- Al iniciar la run, todo el grupo se teletransporta a un servidor privado reservado solo para
  esa run, y vuelve al hub cuando la run termina. Cada run tiene el servidor entero para sus
  hordas, que es lo que deja mantener la velocidad también en móvil.

**Números:**

| | |
|---|---|
| Máximo de jugadores por grupo | 4 (`Config.PARTY_MAX_PLAYERS`) |
| Tiempo para responder a una invitación | 20 segundos (`Config.PARTY_INVITE_SECONDS`) |

**Habla con el cliente mediante:** el grupo de cada jugador, su rol (líder o miembro) y si el
grupo es abierto o privado, como atributos en el jugador. Invitar, aceptar, rechazar, entrar,
salir, expulsar e iniciar la run son remotos declarados en el contrato.

**Reglas cerradas (`HS-03`):**
- **Grupo privado:** solo por invitación del líder (sin botón de "pedir unirse" para evitar spam en móvil).
- **Expulsión y traspaso de líder:** el líder puede expulsar miembros mientras están en el Hub; si el líder se desconecta, el liderazgo pasa automáticamente al miembro más antiguo del grupo.
- **Desconexión en run:** no hay reconexión a mitad de una run en v1 (coherente con el cierre del grupo al iniciar). Si un jugador abandona la run, las **salas siguientes** re-escalan la dificultad al número de jugadores activos restantes.

---

## Inicio de run y Dificultad (sin clases)

`server/features/run/`

**Decidido (VS-01):** siguiendo el Pilar 1 (*todos empiezan iguales*), las 3 clases fijas de prueba
quedan retiradas del arranque. Antes de empezar la run, la pantalla inicial permite elegir la
**Dificultad** (`Fácil`, `Normal`, `Difícil` o `Zona Muerta`) y pulsar **Iniciar Run**. Todos los
jugadores arrancan con la misma espada (`TestSword`), estadísticas base (`100` HP, velocidad `26`)
y **0 habilidades equipadas**; al instante reciben su primera oferta **1-de-3** sin pausar para
empezar a construir su build a partir del pool común de **9 habilidades activas** (`Torbellino`,
`Rugido`, `Coraza`, `Estocada`, `Vórtice`, `Corte Final`, `Santuario`, `Barrera`, `Repulsión`),
mejoras de estadísticas y pasivas de movimiento (`Doble Salto`, `Doble Dash`).

---

## Combate

`server/features/combat/`

**Qué hace:** decide los golpes del jugador y de los enemigos, y el daño que hacen.

**Reglas:**

- Movimientos básicos, que todo jugador tiene siempre: moverse, saltar, dash, **bloqueo / parry**,
  el ataque básico que encadena un combo y el **ataque pesado cargado** (manteniendo pulsado el
  botón de ataque durante 0,8 segundos). Son los que definen la alta velocidad del juego, así que su
  rapidez y fluidez son lo primero que se ajusta.
- **Ataque pesado cargado:** pulsar rápido Atacar ejecuta el combo normal sin demora (cuerpo a cuerpo en Tanque/Daño; proyectiles de energía a distancia en Apoyo); mantener pulsado Atacar durante **0,8 segundos** (`Config.HEAVY_CHARGE_SECONDS`) carga un ataque pesado adaptado al rol y arma (**Impacto Sísmico** con aturdimiento en Tanque, **Desgarro** en X de doble impacto en Daño, **Orbe de Plasma** explosivo a distancia con aturdimiento en Apoyo; o corte frontal de `160°` por defecto sin clase). Durante la carga el jugador se desplaza más despacio (`Config.HEAVY_CHARGE_MOVE_MULTIPLIER`), muestra barra de progreso en el HUD y puede cancelar soltando antes o usando Dash/Bloqueo. **Solo los ataques pesados enemigos y estados de control** (aturdimiento, empuje o agarre) interrumpen la carga; los golpes ligeros hacen daño sin cancelarla.
- **Bloqueo y Parry:** mantener pulsado Bloquear (clic derecho / `F` / `L1` / botón táctil
  `"Bloquear"`) pone al personaje en guardia, con la espada cruzada delante del pecho y la mano
  izquierda apoyándola, para que se lea de un vistazo que está cubriéndose de frente. Reduce el
  daño entrante en un 70% (`Config.BLOCK_DAMAGE_REDUCTION`) a cambio de
  moverse más despacio (`Config.BLOCK_MOVE_MULTIPLIER`). Si se levanta la guardia justo antes de un
  impacto (`Config.PARRY_WINDOW`), ejecuta un **Parry**: anula todo el daño, aturde a enemigos
  cuerpo a cuerpo (`Config.PARRY_STUN_SECONDS`) y **devuelve los disparos de los Cazadores**
  hacia los enemigos a mayor velocidad (`Config.PARRY_PROJECTILE_DAMAGE`). Soltar el bloqueo tiene
  una breve recarga (`Config.BLOCK_COOLDOWN`) para evitar spam infinito de parry.
- **Saltar tiene rol defensivo:** además de servir para movilidad y obstáculos, saltar permite
  esquivar proyectiles y ataques rasos del suelo (la detección de impacto comprueba la altura `Y`).
- **Sin fuego amigo:** los ataques y habilidades de un jugador nunca dañan a sus compañeros.
- Las habilidades son de dos tipos:
  - **Habilidades activas de ataque:** ocupan uno de los 3 huecos activos (`Config.ABILITY_SLOTS`)
    y funcionan con tiempo de recarga (por ejemplo, el ataque giratorio).
  - **Mejoras de movimiento (pasivas):** siempre están activas y no ocupan hueco de habilidad
    activa. Cada una es una mejora separada que puede combinarse con las demás (por ejemplo, doble
    salto y doble dash son dos pasivas distintas que combinan juntas).
- Todos los jugadores empiezan la run con el mismo personaje y el mismo kit. No se elige clase
  ni arma antes de la run.
- Al empezar la run, cada jugador elige 1 de 3 habilidades al azar. Esa es su primera habilidad;
  las siguientes llegan como mejoras de run (1 de 3 al limpiar una sala; ver Mejoras de run).
- Cada control (ataque, dash, cada habilidad) tiene que poder usarse con teclado y ratón, con
  táctil y con mando (ver [technical.md](technical.md)).
- En los tres controles por igual (teclado/ratón, mando y táctil), tanto los ataques básicos como
  las habilidades cuerpo a cuerpo (Giro, Stinger, Ataque Pesado) toman como referencia la dirección
  en la que se mueve o mira el personaje (nunca el cursor del ratón), enganchan al enemigo más
  alineado dentro del cono frontal de 120° (±60°) e impulsan al jugador hacia él frenando justo en
  el punto dulce medio del alcance de ataque para conectar en el centro sin pasarse de largo.
- **Bloqueo de objetivo y aturdimiento estilo Devil May Cry:** cada golpe aplicado a un enemigo lo
  hace retroceder brevemente, interrumpe su ataque en curso y lo deja progresivamente más incapacitado
  para atacar o moverse (`hitstun` + ralentización acumulativa tras el impacto). Mientras el jugador
  no pulse dirección o apunte en la dirección general del objetivo (`Config.TARGET_LOCK_CONE`, 120°),
  el bloqueo se mantiene activo y acompaña el pequeño movimiento del enemigo para permanecer pegado;
  pulsar cualquier otra dirección rompe el bloqueo al instante para saltar a otro enemigo o alejarse.
- **Hitbox activa persistente durante el corte:** aunque el bloqueo suave fija un único objetivo para el impulso y la rotación, la fase activa de cada golpe básico (`Config.ATTACK_ACTIVE_SECONDS` / `Config.ATTACK_FINISHER_ACTIVE_SECONDS`), ataque pesado (`Config.HEAVY_ATTACK_ACTIVE_SECONDS`), Giro (`Config.SPIN_ACTIVE_SECONDS`) y Stinger (`Config.STINGER_ACTIVE_SECONDS`) mantiene una hitbox activa durante varios fotogramas que acompaña al jugador y golpea a todos los enemigos que entren en su arco/radio/corredor (una vez por enemigo y golpe), incluso al atacar al aire, cancelándose al instante con Dash, Bloqueo o control de masas.
- **Compromiso de movimiento al atacar, hitstop y cancelación en recuperación:** durante el arranque (`Startup`), el corte activo (`Active`), el impulso de aproximación (frenado cerca del objetivo a `Config.ATTACK_LUNGE_STOP_DISTANCE = 1,1` studs) y toda la recuperación (`Recovery`), el jugador no obedece `WalkSpeed` ni `AutoRotate` para evitar deslizamientos o giros bruscos entre golpes: mientras el enemigo siga fijado y el jugador no pulse dirección o apunte en su dirección general, el personaje rota hacia el objetivo para encadenar golpes con precisión. Pulsar la dirección opuesta (`> 120°`, `Config.LUNGE_ABORT_ANGLE`) durante el impulso lo aborta al instante; en recuperación, solo una dirección opuesta/de ruptura (`>= moveCancelAt`, sin golpe en búfer) o terminar por completo la recuperación (`endsAt`) devuelve el movimiento libre. Conectar un golpe dispara `hitstop` táctil (`Config.ATTACK_HITSTOP_*`) y habilita encadenar más rápido que al fallar al aire; Dash o Bloqueo cancelan en cualquier momento.
- En el corte de prueba, el personaje lleva equipada una espada (`Config.TEST_SWORD_MODEL`).
- Al morir por daño del jugador, cada enemigo tiene un 30% de probabilidad (`Config.DROP_CHANCE`)
  de soltar un objeto recogible en el suelo:
  - **Curación (`heal`):** restaura vida (`Config.DROP_HEAL_AMOUNT`); si el jugador tiene la vida
    llena, no lo consume para que pueda usarlo más tarde o un compañero.
  - **Buff de ataque (`damage`):** aumenta el daño de ataques básicos y habilidades durante unos
    segundos (`Config.BUFF_DAMAGE_MULTIPLIER`, `Config.BUFF_DAMAGE_DURATION`).
  - **Buff de velocidad (`speed`):** aumenta la velocidad de movimiento durante unos segundos
    (`Config.BUFF_SPEED_MULTIPLIER`, `Config.BUFF_SPEED_DURATION`) y permite realizar **Doble Dash**
    (2 cargas seguidas de Dash) mientras el buff está activo.
- **Buff de defensa en el mapa (`defense`):** cada cierto tiempo durante el combate
  (`Config.DEFENSE_SPAWN_INTERVAL`) aparece un escudo recogible en el suelo (máximo 1 activo a la
  vez) que otorga un **50% de defensa** (`Config.BUFF_DEFENSE_REDUCTION`) durante
  `Config.BUFF_DEFENSE_DURATION` segundos, acumulable con el bloqueo.

**Números:**

Valores de prueba del corte de combate, para ajustar jugando:

| | |
|---|---|
| Vida del jugador | 100 (`Config.PLAYER_MAX_HEALTH`) |
| Golpes del combo básico | 3, con daño 10 / 10 / 20: el último es el fuerte (`Config.COMBO_HITS`, `Config.COMBO_DAMAGE`) |
| Ataque pesado cargado | Mantener Atacar 0,8 s (`Config.HEAVY_CHARGE_SECONDS`): 55 de daño en arco frontal de 160° y 13 studs (`Config.HEAVY_ATTACK_DAMAGE`, `Config.HEAVY_ATTACK_RANGE`, `Config.HEAVY_ATTACK_ARC`) |
| Tiempo para encadenar el combo | 1,15 s (`Config.COMBO_WINDOW`); cadencia cancelable 0,27 s golpes ligeros / 0,38 s remate (`Config.ATTACK_INTERVAL`, `Config.ATTACK_FINISHER_INTERVAL`), búfer 0,18 s (`Config.COMBO_INPUT_BUFFER`) |
| Enganche y bloqueo suave de objetivo | Cono de 120° hasta 18 studs (retención en 120° o sin dirección pulsada hasta 22 studs durante 2,4 s), con impulso frenado en punto dulce de hasta 12 studs (11 en Giro) a 78 studs/s (`Config.AIM_ASSIST_CONE`, `Config.TARGET_LOCK_CONE`, `Config.AIM_ASSIST_RANGE`, `Config.TARGET_LOCK_BREAK_RANGE`, `Config.ATTACK_LUNGE_MAX_DISTANCE`, `Config.ATTACK_LUNGE_SPEED`) |
| Hitstun y supresión de enemigos | 0,62 s ligero / 0,82 s medio / 1,05 s pesado (+0,10 s por acumulación hasta 4), retraso de acción +0,35 s y ralentización progresiva 60% → 40% → 25% → 15% durante 1,8 s (`Config.ENEMY_HITSTUN_*`, `Config.ENEMY_DAZE_*`) |
| Velocidad al correr | 28 studs/s; la de Roblox por defecto es 16 (`Config.MOVE_SPEED`) |
| Distancia del dash | 18 studs en 0,20 s (`Config.DASH_DISTANCE`, `Config.DASH_DURATION`) |
| Recarga del dash | 0,42 s (`Config.DASH_COOLDOWN`) |
| Invulnerabilidad del dash | 0,26 s: se puede atravesar un ataque con el dash (`Config.DASH_IFRAMES`) |
| Ataque giratorio (`1`) | 25 de daño, radio 12, impulso hasta 11 studs al punto dulce, recarga 3 s (`Config.SPIN_DAMAGE`, `Config.SPIN_RADIUS`, `Config.SPIN_LUNGE_MAX_DISTANCE`, `Config.SPIN_COOLDOWN`) |
| Stinger (`2`) | Embestida perforante de hasta 26 studs en 0,34 s (frena en punto dulce ante objetivo bloqueado), 35 de daño en corredor de 6,5 studs, recarga 4,1 s (`Config.STINGER_DAMAGE`, `Config.STINGER_DISTANCE`, `Config.STINGER_DURATION`, `Config.STINGER_COOLDOWN`) |
| Over Drive (`3`, Definitiva) | Carga energía 0,75 s y desata 3 ondas crecientes a distancia cada 0,34 s (56 studs, ancho 9, daño 38 / 42 / 55), recarga 10,5 s (`Config.OVERDRIVE_COOLDOWN`, `Config.OVERDRIVE_WAVE_INTERVAL`, `Config.OVERDRIVE_WAVE_DAMAGE`) |
| Probabilidad de drop al matar enemigo | 30% (`Config.DROP_CHANCE`), reparto 40/30/30 entre curación, daño y velocidad (`Config.DROP_WEIGHTS`) |
| Curación de drop | +25 vida (`Config.DROP_HEAL_AMOUNT`) |
| Buff de ataque | ×1,5 daño durante 10 s (`Config.BUFF_DAMAGE_MULTIPLIER`, `Config.BUFF_DAMAGE_DURATION`) |
| Buff de velocidad | ×1,35 velocidad durante 10 s (`Config.BUFF_SPEED_MULTIPLIER`, `Config.BUFF_SPEED_DURATION`) |
| Buff de defensa (mapa) | 50% de reducción de daño durante 12 s; aparece cada 22 s (`Config.BUFF_DEFENSE_REDUCTION`, `Config.BUFF_DEFENSE_DURATION`, `Config.DEFENSE_SPAWN_INTERVAL`) |
| Bloqueo y Parry | 70% de reducción al bloquear (`Config.BLOCK_DAMAGE_REDUCTION`), ventana de Parry de 0,25 s (`Config.PARRY_WINDOW`), disparo reflejado 25 de daño (`Config.PARRY_PROJECTILE_DAMAGE`), recarga al soltar 0,45 s (`Config.BLOCK_COOLDOWN`) |
| Huecos de habilidades activas por jugador | 3 (`Config.ABILITY_SLOTS`) |
| Habilidades ofrecidas al empezar la run | 3 (`Config.START_ABILITY_CHOICES`) |

**Habla con el cliente mediante:** los remotos `Attack`, `Dash` y `Spin` (eventos del jugador) y
atributos en el jugador para la vida y las recargas. Ver [docs/combat.md](../../docs/combat.md).

### Ritmo

**Qué hace:** mantiene el combate frenético, al estilo hack and slash: siempre hay algo que cortar
cerca y nunca se espera a que aparezca el siguiente enemigo.

**Reglas:**

- **Hordas, no grupos sueltos.** Cada oleada trae un 50% más de enemigos que su tabla de sala
  (`Config.WAVE_SIZE_MULT`); los jefes no se multiplican. Los enemigos básicos mueren rápido (un
  Centinela cae con dos golpes del combo) para que la sensación sea abrirse paso entre muchos.
- **Las oleadas se encadenan.** La siguiente entra cuando a la actual le quedan
  `Config.WAVE_CHAIN_REMAINING` enemigos vivos, tras una pausa mínima (`Config.WAVE_GAP_SECONDS`).
  La última oleada de la sala sí hay que limpiarla para que abra la puerta. El total vivo nunca pasa
  de `Config.MAX_ACTIVE_ENEMIES`.
- **La horda aparece cerca.** Las oleadas aparecen en un anillo alrededor del grupo
  (`Config.ENEMY_SPAWN_RING_RADIUS`) y no junto a las paredes; cada oleada gira el anillo para
  rellenar los huecos de la anterior.
- **Los enemigos presionan.** Corren casi tanto como el jugador, sus preparaciones de ataque son
  cortas pero siempre visibles, se recuperan rápido y hasta 3 Centinelas atacan a la vez a un
  jugador (`Config.AI_MAX_MELEE_ATTACKERS`). Los Cazadores se quedan más cerca y saltan hacia
  atrás con menos frecuencia, para que perseguirlos no se coma la pelea.

**Números:**

| | |
|---|---|
| Tamaño de las oleadas | ×1,5 sobre la tabla de cada sala (`Config.WAVE_SIZE_MULT`) |
| Encadenado de oleadas | La siguiente entra con 2 vivos, tras 0,5 s (`Config.WAVE_CHAIN_REMAINING`, `Config.WAVE_GAP_SECONDS`) |
| Distancia de aparición | 30 studs alrededor del grupo (`Config.ENEMY_SPAWN_RING_RADIUS`) |
| Atacantes cuerpo a cuerpo simultáneos | 3 por jugador (`Config.AI_MAX_MELEE_ATTACKERS`) |
| Velocidad de los enemigos | Centinela 20, Cazador 13, Detonante 26, Coloso 17, Artillero 14, Voltaico 22 studs/s (`Config.ENEMY_KINDS`) |

Medido en Studio con un bot que persigue y combea, en las mismas tres salas de la Planta 1: el
tiempo de combate sin ningún enemigo a menos de 14 studs bajó del 58–64% al 17–35%, el máximo de
enemigos vivos subió de 5–6 a 10–12, y las salas se limpian en 11–20 s en lugar de 20–28 s.

---

## Mejoras de run

`server/features/upgrades/`

**Qué hace:** da al jugador mejoras que duran solo esa run.

**Reglas:**

- Al limpiar una sala, cada jugador recibe sus propias 3 mejoras al azar y elige 1 por su cuenta,
  en paralelo al resto del grupo para no frenar el ritmo.
- Las mejoras de run se pierden al terminar la run, se gane o se pierda. Lo único que se conserva
  es la moneda permanente (ver [progression.md](progression.md)).
- Entre las 3 opciones puede haber habilidades nuevas (activas o pasivas de movimiento) o mejoras
  de estadísticas. Si el jugador ya tiene llenos los 3 huecos de habilidad activa
  (`Config.ABILITY_SLOTS`), una opción de habilidad activa nueva se convierte al azar en una de
  estas tres variantes (mezcladas dentro del pool de las 3 tarjetas):
  - una mejora de una habilidad activa que ya tiene;
  - la habilidad nueva, reemplazando una que ya tiene (el jugador elige cuál);
  - una mejora de estadísticas (vida, daño, velocidad...).
- El juego no se pausa mientras se elige. Los enemigos siguen activos; elegir rápido es parte del
  ritmo.
- Las elecciones sin hacer se acumulan en una cola **sin tope dentro de la misma planta**: si el
  jugador limpia varias salas sin elegir, tiene todas esas elecciones pendientes y las resuelve en
  orden cuando quiera.
- Al pasar de planta, todas las elecciones que sigan en la cola se resuelven al azar. Así nadie
  arrastra elecciones de una planta a otra, y quien no tuvo tiempo de elegir no se queda atrás.

**Números:**

| | |
|---|---|
| Mejoras ofrecidas por elección | 3 (`Config.UPGRADE_CHOICES`) |

**Habla con el cliente mediante:** las ofertas activas y el contador de cola se replican por
jugador (atributos o evento servidor→cliente al generarse una oferta); elegir una opción usa un
remoto `PickUpgrade` declarado en el contrato (y `ReplaceAbility` o parámetro de hueco cuando
corresponde reemplazar). Ver pantalla `UpgradeChoice` en [ui.md](ui.md).

---

## Muerte y revivir

`server/features/revive/`

**Qué hace:** decide qué pasa cuando un jugador cae y cuándo se pierde la run.

**Reglas:**

- Un jugador que se queda sin vida cae, pero no sale de la run. Un compañero en pie puede
  revivirlo.
- Mientras quede al menos un jugador en pie, la run sigue.
- Para revivir a un compañero caído hay que quedarse a su lado 5 segundos. Exige parar de pelear
  en medio de la horda: es el riesgo de salvar a alguien.
- Si todo el grupo cae, la partida muestra un cartel a todos: pagar **10 Robux** para revivir al
  grupo, o rendirse. El cartel dura 20 segundos.
  - Cualquier jugador del grupo puede pagar. Un solo pago revive a todo el grupo.
  - Se puede pagar cada vez que el grupo entero cae, y el precio nunca sube.
  - Si alguien paga, el grupo revive y la run continúa.
  - Si nadie paga en 20 segundos, o todos se rinden, la run se pierde y el grupo vuelve al hub.

**Números:**

| | |
|---|---|
| Precio del revivir del grupo | 10 Robux (producto de desarrollador; su id va en `Config.ENV_IDS`, no en el código) |
| Tiempo del cartel de revivir | 20 segundos (`Config.WIPE_REVIVE_SECONDS`) |
| Tiempo junto a un compañero para revivirlo | 5 segundos (`Config.ALLY_REVIVE_SECONDS`) |
| Radio de proximidad para revivir | 8 studs (`Config.ALLY_REVIVE_RADIUS`) |
| Vida restaurada al revivir un compañero | 50% de vida máxima (`Config.ALLY_REVIVE_HEALTH_FRACTION`) |

**Habla con el cliente mediante:** atributos `Downed` (bool) y `ReviveProgress` (`0..1`) replicados
en cada `Player`, consumidos por el anillo diegético de revivir y el HUD de escuadrón.

**Reglas cerradas (`HS-04`, revivir entre compañeros sin Robux en Fase 2):**
- **Interrupción del canal:** recibir daño normal **no** reinicia los `5 s` de canalización; el progreso solo se detiene/reinicia si el compañero sale del radio de `8` studs, queda abatido o recibe un **stun duro / agarre** (ej. Coloso o mazo).
- **Vida al revivir:** el compañero vuelve al combate con el **50%** de su vida máxima y una breve inmunidad al levantarse.
- **Derrota total en Fase 2 (sin monetización aún):** cuando todo el grupo cae, `ReviveRules` invoca un hook de extensión (`onWipeOffer`) que en Fase 2 lleva directamente a la derrota (`RunResult`), dejando el punto exacto preparado para el cartel de `10 Robux` cuando se implemente monetización.

**Open (fase de monetización):** ¿hay un máximo de pagos de 10 Robux por run, y con cuánta vida / estado de enemigos vuelve el grupo al revivir pagando? Bloquea únicamente el producto de desarrollador.
