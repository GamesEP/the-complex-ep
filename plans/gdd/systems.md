# Sistemas

Status: drafted

## Hub

`server/features/hub/`

**Qué hace:** es el mundo donde aparece el jugador al entrar al juego y desde donde arma su grupo.

**Dónde vive:** el hub es el **place del Lobby**, un place distinto del **place del Run** dentro del
mismo universo; el grupo viaja de uno a otro por teletransporte (ver Grupos). El mundo del Lobby
se construye en Studio, no desde código. Ver [docs/places.md](../../docs/places.md).

**Reglas:**

- **Todos los jugadores del servidor se ven entre sí.** Cambia (2026-12-23) la regla anterior, en la
  que cada uno veía el hub vacío: un juego para jugar con amigos necesita un sitio donde se vean.
- Los jugadores no chocan entre sí en el Lobby, para que nadie pueda tapar un puesto.
- La lista muestra a los jugadores conectados a ese mismo servidor de hub, nada más. Ver
  jugadores de otros servidores no está en la v1.
- Los controles del Lobby **todavía no están diseñados**: de momento el Lobby usa los controles de
  personaje por defecto de Roblox (más la pantalla de grupo) como marcador de posición.
- Las mejoras permanentes se compran en un puesto propio, en la pared este (ver
  [unlocks.md](unlocks.md)).
- **El mercader y la armería están cerrados** durante la fase 3: se ven, pero no se abren. Solo
  funcionan en Studio, en la experiencia de pruebas y para administradores. En la fase 4 venderán
  cosméticos y objetos para llevar a la run.

**Números:**

| | |
|---|---|
| Jugadores por servidor de hub | 24 (`Config.HUB_MAX_PLAYERS`) |

**Habla con el cliente mediante:** la lista se arma con los jugadores del servidor; el estado de
grupo de cada uno se publica como atributos del jugador (ver Grupos). *(Cerrado en `HS-03`: 24
jugadores por servidor de hub para equilibrar población y legibilidad en móvil. Si con todos a la vista
un móvil baja de 30 FPS, se baja este número.)*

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
- Al iniciar la run, todo el grupo se teletransporta del place del Lobby al place del Run, a un
  servidor privado reservado solo para esa run, y vuelve al Lobby cuando la run termina. La run
  empieza sola al llegar el grupo, sin una segunda pantalla de inicio. *(El viaje solo está probado con
  un jugador: ver [docs/places.md](../../docs/places.md).)* Cada run tiene el servidor entero para sus
  hordas, que es lo que deja mantener la velocidad también en móvil.

**Números:**

| | |
|---|---|
| Máximo de jugadores por grupo | 4 (`Config.PARTY_MAX_PLAYERS`) |
| Tiempo para responder a una invitación, y para poder volver a invitar al mismo jugador | 20 segundos (`Config.PARTY_INVITE_SECONDS`) |

**Habla con el cliente mediante:** el grupo de cada jugador, su rol (líder o miembro) y si el
grupo es abierto o privado, como atributos en el jugador. Invitar, aceptar, rechazar, entrar,
salir, expulsar e iniciar la run son remotos declarados en el contrato.

**Reglas cerradas (`HS-03`):**
- **Grupo privado:** solo por invitación del líder (sin botón de "pedir unirse" para evitar spam en móvil).
- **Expulsión y traspaso de líder:** el líder puede expulsar miembros mientras están en el Hub, y el expulsado solo vuelve con una invitación, aunque el grupo esté abierto; si el líder se desconecta, el liderazgo pasa automáticamente al miembro más antiguo del grupo.
- **Desconexión en run:** no hay reconexión a mitad de una run en v1 (coherente con el cierre del grupo al iniciar). Si un jugador abandona la run, las **salas siguientes** re-escalan la dificultad al número de jugadores activos restantes.

### Seguir juntos después de la run

*(Construido: `RP-29`–`RP-31`. Falta probar la vuelta en grupo publicada, con dos cuentas.)*

- **Otra vez juntos.** Al terminar, ganando o perdiendo, cada miembro tiene 30 segundos
  (`Config.REPLAY_VOTE_SECONDS`) para elegir entre jugar otra vez y volver al Lobby. Se resuelve antes
  si todos ya eligieron.
  - Quienes eligen seguir empiezan otra run en el mismo servidor, con la misma dificultad y ajustada a
    los que quedan.
  - Los demás, incluido quien no contestó, vuelven juntos al Lobby. Pulsar *Volver al Lobby* por segunda
    vez sale al momento, en solitario.
  - Los que se quedan esperan a que los demás se hayan ido, hasta 20 segundos por cada uno
    (`Config.REPLAY_DEPART_SECONDS`). Quien sigue esperando su viaje pasado ese tiempo empieza la run
    con ellos y sale de ella en cuanto el viaje funciona; si falla del todo, un aviso le deja
    reintentarlo.
  - Jugando solo, los dos botones actúan al instante.
- **La vuelta es en grupo.** Vuelven al mismo servidor del Lobby del que salieron y siguen siendo un
  grupo. Si ese servidor se cerró o está lleno, viajan juntos a otro. Quien vuelve más tarde y solo
  puede acabar en un servidor distinto en ese caso.
- **Si parte del grupo sigue en una run**, el grupo del Lobby son los que están allí, y es un grupo
  normal: puede invitar, cambiar la dificultad y salir. Lo lidera el líder original si está y, si no,
  el miembro más antiguo; el liderazgo no vuelve a saltar después. Quien llega más tarde se une solo si
  hay sitio, el grupo no se ha ido y no lo habían expulsado ni se había salido. No se guardan plazas.
  Tras 20 segundos (`Config.REUNION_SETTLE_SECONDS`) el líder original ya no recupera el liderazgo.
- **Resultado del grupo.** Cada jugador recibe un título por lo que mejor hizo (más compañeros
  revividos, más parries, mejor estilo, más daño...). Todos reciben uno distinto, no es una
  clasificación y no paga nada. Cada título va a quien más parte tuvo de esa cuenta dentro del grupo:

  | Título | Por |
  |---|---|
  | Mano Tendida | Compañeros revividos |
  | Muro Vivo | Parries |
  | Azote de Jefes | Daño a jefes |
  | Danza de Acero | Mejor estilo, por encima de D |
  | Segador | Enemigos derribados |
  | Filo Incansable | Daño |
  | Paso Firme, Lealtad de Hierro, Testigo de la Purga, Brasa Encendida | A quien no destacó en nada |

---

## Protocolos de Contención

`server/features/run/`, `shared/features/run/`

**Qué hace:** da a quien ya venció a OhMyGon una forma de hacer la run más difícil a cambio de más
Cenizas.

**Reglas:**

- Se desbloquean al completar la primera run. El líder los activa en el panel de grupo, y todos los
  miembros tienen que tenerlos desbloqueados.
- Se suman a la dificultad elegida; no la sustituyen.
- Ninguno añade una mecánica que el juego no haya enseñado antes (pilar 3).

**Números:**

| Protocolo | Qué cambia | Cenizas |
|---|---|---|
| Horda | 25% más enemigos por oleada; los que no caben a la vez entran en grupos según mueren otros | +10% |
| Acero | Un élite más por oleada, desde la planta 1 | +10% |
| Prisa | Los enemigos se mueven un 15% más rápido | +10% |
| Sangre Cara | Los enemigos hacen un 25% más de daño | +10% |
| Sequía | Los drops de curación curan la mitad | +5% |
| Lazo Frágil | Revivir a un compañero cuesta 3 segundos más | +5% |

Los seis juntos dan +50%. Los números se ajustan jugando. El Reto semanal usa dos de ellos
([progression.md](progression.md)).

---

## Inicio de run y Dificultad (sin clases)

`server/features/run/`

**Decidido (VS-01):** siguiendo el Pilar 1 (*todos empiezan iguales*), las 3 clases fijas de prueba
quedan retiradas del arranque. Antes de empezar la run, la pantalla inicial permite elegir la
**Dificultad** (`Fácil`, `Normal`, `Difícil` o `Zona Muerta`) y pulsar **Iniciar Run**. Todos los
jugadores arrancan con la misma espada (`TestSword`), estadísticas base (`100` HP, velocidad `26`)
y **0 habilidades equipadas**; al instante reciben su primera oferta **1-de-3** sin pausar para
empezar a construir su build a partir de **sus habilidades activas desbloqueadas**, mejoras de
estadísticas y pasivas de movimiento (`Doble Salto`, `Doble Dash`).

**Cambia VS-01 (2026-12-22):** el pool ya no son las 9 habilidades para todos. Cada jugador empieza
con 3 (`Torbellino`, `Estocada`, `Santuario`) y desbloquea las demás ([unlocks.md](unlocks.md)).

---

## Combate

`server/features/combat/`

**Qué hace:** decide los golpes del jugador y de los enemigos, y el daño que hacen.

**Reglas:**

- Movimientos básicos, que todo jugador tiene siempre: moverse, saltar, dash, **bloqueo / parry**,
  el ataque básico que encadena un combo y el **ataque pesado cargado** (manteniendo pulsado el
  botón de ataque durante 0,8 segundos). Son los que definen la alta velocidad del juego, así que su
  rapidez y fluidez son lo primero que se ajusta.
- **Ataque pesado cargado:** pulsar rápido Atacar ejecuta el combo normal sin demora; mantener pulsado Atacar durante **0,8 segundos** (`Config.HEAVY_CHARGE_SECONDS`) carga un ataque pesado: un corte frontal de `160°` y `13` studs que hace `55` de daño (`Config.HEAVY_ATTACK_ARC`, `Config.HEAVY_ATTACK_RANGE`, `Config.HEAVY_ATTACK_DAMAGE`). Es igual para todos: los ataques pesados por clase se retiraron con las clases (`VS-01`). Durante la carga el jugador se desplaza más despacio (`Config.HEAVY_CHARGE_MOVE_MULTIPLIER`), muestra barra de progreso en el HUD y puede cancelar soltando antes o usando Dash/Bloqueo. **Solo los ataques pesados enemigos y estados de control** (aturdimiento, empuje o agarre) interrumpen la carga; los golpes ligeros hacen daño sin cancelarla.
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
- Cada control (ataque, dash, cada habilidad) tiene que poder usarse con teclado y ratón, solo
  teclado, táctil y mando (ver [technical.md](technical.md)).
- **Esquemas de control opcionales en escritorio:** el jugador puede elegir en cualquier momento
  (Hub, pantalla inicial o durante la run, ventana **AJUSTES**: botón `≡`, tecla `T` o Select en el mando) entre tres esquemas
  guardados por jugador, sin cambiar nunca alcances, hitboxes ni reglas de servidor:
  - **Movimiento (Clásico):** igual que en mando y táctil — los ataques básicos y
    habilidades toman la dirección en la que se mueve o mira el personaje, enganchan al enemigo más
    alineado dentro del cono frontal de 120° (±60°) e impulsan al jugador hacia él frenando justo
    en el punto dulce medio del alcance de ataque para conectar en el centro sin pasarse de largo.
  - **Apuntado con ratón (por defecto desde 2026-12-30; quien ya guardó otro esquema lo
    conserva):** mantiene exactamente el mismo ritmo, impulso de aproximación, punto
    dulce y bloqueo de objetivo que el modo clásico, pero toma la dirección proyectada desde el
    cursor del ratón sobre el plano horizontal del personaje en lugar de la dirección de
    movimiento. Incluye opciones para activar/desactivar la asistencia sobre el cursor, elegir si
    el Dash sigue el movimiento (`WASD`, por defecto) o el cursor, y mostrar u ocultar el indicador
    de mira en el suelo. Las habilidades de zona centradas en el jugador (como *Santuario*) siguen
    lanzándose siempre a los pies del jugador para mantener paridad total entre plataformas.
  - **Solo teclado:** pensado para jugar con ambas manos sin ratón (`WASD` movimiento, `Espacio`
    salto, `J` ataque / ataque pesado, `K` bloqueo / parry, `L` o `Shift` dash, `U` / `I` / `O`
    lanzamiento directo de las ranuras 1 / 2 / 3), ocultando el puntero durante el combate activo
    hasta que se mueva el ratón o se abra un menú.
  - **Teclas de los dos esquemas con ratón** *(decidido 2026-12-30)*: clic izquierdo ataque /
    ataque pesado, clic derecho o `F` bloqueo / parry, `Shift` dash (la única tecla de dash por
    ahora) y **`Q` / `E` / `R` lanzan directamente las ranuras 1 / 2 / 3**: ya no hay que elegir
    ranura y luego lanzarla. En mando se sigue eligiendo con la cruceta y lanzando con `Y` / `R1`.
  - En todos los esquemas de teclado, **`1` / `2` / `3` / `4` eligen las tarjetas del 1-de-3** (y
    el hueco a sustituir al reemplazar una habilidad).
  - En táctil o mando, el apuntado usa siempre dirección de movimiento + asistencia de 120° incluso
    si el jugador dejó activo *Apuntado con ratón* en PC.
- **Bloqueo de objetivo y aturdimiento estilo Devil May Cry:** cada golpe aplicado a un enemigo lo
  hace retroceder brevemente, interrumpe su ataque en curso y lo deja progresivamente más incapacitado
  para atacar o moverse (`hitstun` + ralentización acumulativa tras el impacto). Mientras el jugador
  no pulse dirección o apunte en la dirección general del objetivo (`Config.TARGET_LOCK_CONE`, 120°),
  el bloqueo se mantiene activo y acompaña el pequeño movimiento del enemigo para permanecer pegado;
  pulsar cualquier otra dirección rompe el bloqueo al instante para saltar a otro enemigo o alejarse.
- **Hitbox activa persistente durante el corte:** aunque el bloqueo suave fija un único objetivo para el impulso y la rotación, la fase activa de cada golpe básico (`Config.ATTACK_ACTIVE_SECONDS` / `Config.ATTACK_FINISHER_ACTIVE_SECONDS`), ataque pesado (`Config.HEAVY_ATTACK_ACTIVE_SECONDS`), Giro (`Config.SPIN_ACTIVE_SECONDS`) y Stinger (`Config.STINGER_ACTIVE_SECONDS`) mantiene una hitbox activa durante varios fotogramas que acompaña al jugador y golpea a todos los enemigos que entren en su arco/radio/corredor (una vez por enemigo y golpe), incluso al atacar al aire, cancelándose al instante con Dash, Bloqueo o control de masas.
- **Compromiso de movimiento al atacar, hitstop y cancelación en recuperación:** durante el arranque (`Startup`), el corte activo (`Active`), el impulso de aproximación (frenado cerca del objetivo a `Config.ATTACK_LUNGE_STOP_DISTANCE = 1,1` studs) y toda la recuperación (`Recovery`), el jugador no obedece `WalkSpeed` ni `AutoRotate` para evitar deslizamientos o giros bruscos entre golpes: mientras el enemigo siga fijado y el jugador no pulse dirección o apunte en su dirección general, el personaje rota hacia el objetivo para encadenar golpes con precisión. Pulsar la dirección opuesta (`> 120°`, `Config.LUNGE_ABORT_ANGLE`) durante el impulso lo aborta al instante; en recuperación, solo una dirección opuesta/de ruptura (`>= moveCancelAt`, sin golpe en búfer) o terminar por completo la recuperación (`endsAt`) devuelve el movimiento libre. Conectar un golpe dispara `hitstop` táctil (`Config.ATTACK_HITSTOP_*`) y habilita encadenar más rápido que al fallar al aire; Dash o Bloqueo cancelan en cualquier momento.
- **El Dash no rompe el combo (dodge offset):** si el jugador hace Dash en mitad del combo y
  vuelve a atacar dentro de la ventana del combo (`Config.COMBO_WINDOW`, contada desde el último
  golpe), continúa en el golpe siguiente en vez de volver al primero: golpe 1 → Dash → golpe 2 →
  golpe 3. Defenderse no cuesta el progreso del combo, y eso es lo que permite que los enemigos
  sean agresivos sin castigar al jugador por esquivar. Si la ventana vence durante el Dash, el
  combo se reinicia como siempre. *(Decidido; tomado de Bayonetta, ver
  [plans/research/referencias-hack-and-slash.md](../research/referencias-hack-and-slash.md).)*
- **Esquiva perfecta:** si el Dash empieza dentro de `Config.PERFECT_DODGE_WINDOW` antes de que un
  ataque enemigo conecte, el enemigo esquivado y los que estén a `Config.PERFECT_DODGE_RADIUS` de
  él (o del jugador, si el ataque no dice de dónde viene) quedan con el **movimiento** ralentizado
  al `Config.PERFECT_DODGE_SLOW` durante
  `Config.PERFECT_DODGE_SLOW_SECONDS`, y el jugador **recupera la carga del Dash**. Destello azul y
  `perfect-dodge.ogg`. En cooperativo **nunca se ralentiza el tiempo para todos**: solo a los
  enemigos afectados. Cuenta el primer golpe esquivado de cada Dash. La ventana la mide el
  servidor desde que le llega el Dash, que ya va retrasado por la red: la latencia la hace más
  generosa, nunca más estricta. *(Tomado del Witch Time de Bayonetta; `CD-05`.)*
  **Open:** la ralentización afecta al movimiento, no al ritmo de sus ataques (los temporizadores
  del cerebro enemigo corren en tiempo real). No bloquea nada.
- **Golpe de Gracia:** un enemigo con el aturdimiento acumulado al máximo
  (`Config.ENEMY_DAZE_*`, 4 acumulaciones) o por debajo de `Config.COUP_HEALTH_FRACTION` de vida
  **brilla**. El **ataque pesado** sobre él lo remata con una animación corta durante la que el
  jugador es invulnerable, y cura `Config.COUP_HEAL` al jugador y al aliado más cercano
  (`coup-de-grace.ogg`). Sostiene el ritmo sin depender de los drops y premia leer el estado del
  enemigo. Los jefes no se pueden rematar, ni una élite mientras conserve el blindaje. El aliado
  curado es el más cercano que esté en pie, a cualquier distancia. *(Tomado de Ninja Gaiden y Sifu.)*
  **Open:** la animación propia del remate; hoy se ve el corte del ataque pesado.
- **Legibilidad en cooperativo** (`CD-03`): el **dorado** (`Config.TELEGRAPH_PARRY_COLOR`) es
  exclusivo de los ataques que se pueden parrear, y su momento de parry suena siempre con el mismo
  destello (`parry-cue.ogg`). Los golpes que hay que esquivar avisan en **rojo**
  (`Config.TELEGRAPH_DODGE_COLOR`); los ataques de elemento (escarcha, peste, arcano, los de cada
  jefe) conservan su color, pero ninguno es dorado. *(Decidido 2026-12-03.)* Son parreables: golpe
  de Centinela, giro, remate de Paso Fantasma, hacha, picado de Gárgola, ráfaga del Inquisidor,
  mordisco del Sabueso, culatazo, Corte en X, y de jefes el Corte Relámpago y las Cuchillas de My
  y el Pulso de Núcleo de Oh. El enemigo que te tiene como objetivo lleva una **marca roja ▼**
  sobre la cabeza, visible solo para ti.
  **Open:** los efectos de los aliados al `Config.ALLY_VFX_OPACITY` no están hechos: obliga a pasar
  el dueño por cada función de efectos. No bloquea nada.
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
| Tiempo para encadenar el combo | 1,15 s (`Config.COMBO_WINDOW`); cadencia cancelable 0,24 s golpes ligeros / 0,34 s remate (`Config.ATTACK_INTERVAL`, `Config.ATTACK_FINISHER_INTERVAL`), búfer 0,18 s (`Config.COMBO_INPUT_BUFFER`) |
| Enganche y bloqueo suave de objetivo | Cono de 120° hasta 18 studs (retención en 120° o sin dirección pulsada hasta 22 studs durante 2,4 s), con impulso frenado en punto dulce de hasta 12 studs (11 en Giro) a 78 studs/s (`Config.AIM_ASSIST_CONE`, `Config.TARGET_LOCK_CONE`, `Config.AIM_ASSIST_RANGE`, `Config.TARGET_LOCK_BREAK_RANGE`, `Config.ATTACK_LUNGE_MAX_DISTANCE`, `Config.ATTACK_LUNGE_SPEED`) |
| Hitstun y supresión de enemigos | 0,62 s ligero / 0,82 s medio / 1,05 s pesado (+0,10 s por acumulación hasta 4), retraso de acción +0,35 s y ralentización progresiva 60% → 40% → 25% → 15% durante 1,8 s (`Config.ENEMY_HITSTUN_*`, `Config.ENEMY_DAZE_*`) |
| Velocidad al correr | 28 studs/s; la de Roblox por defecto es 16 (`Config.MOVE_SPEED`) |
| Distancia del dash | 18 studs en 0,20 s (`Config.DASH_DISTANCE`, `Config.DASH_DURATION`) |
| Recarga del dash | 0,42 s (`Config.DASH_COOLDOWN`) |
| Invulnerabilidad del dash | 0,26 s: se puede atravesar un ataque con el dash (`Config.DASH_IFRAMES`) |
| Torbellino (`spin`, antes Ataque giratorio) | 25 de daño, radio 12, impulso hasta 11 studs al punto dulce, recarga 3 s (`Config.SPIN_DAMAGE`, `Config.SPIN_RADIUS`, `Config.SPIN_LUNGE_MAX_DISTANCE`, `Config.SPIN_COOLDOWN`) |
| Estocada (`stinger`, antes Stinger) | Embestida perforante de hasta 26 studs en 0,34 s (frena en punto dulce ante objetivo bloqueado), 35 de daño en corredor de 6,5 studs, recarga 4,1 s (`Config.STINGER_DAMAGE`, `Config.STINGER_DISTANCE`, `Config.STINGER_DURATION`, `Config.STINGER_COOLDOWN`) |
| Corte Final (`overdrive`, Definitiva; antes Over Drive) | Carga energía 0,75 s y desata 3 ondas crecientes a distancia cada 0,34 s (56 studs, ancho 9, daño 38 / 42 / 55), recarga 10,5 s (`Config.OVERDRIVE_COOLDOWN`, `Config.OVERDRIVE_WAVE_INTERVAL`, `Config.OVERDRIVE_WAVE_DAMAGE`) |
| Probabilidad de drop al matar enemigo | 30% (`Config.DROP_CHANCE`), reparto 40/30/30 entre curación, daño y velocidad (`Config.DROP_WEIGHTS`) |
| Curación de drop | +25 vida (`Config.DROP_HEAL_AMOUNT`) |
| Buff de ataque | ×1,5 daño durante 10 s (`Config.BUFF_DAMAGE_MULTIPLIER`, `Config.BUFF_DAMAGE_DURATION`) |
| Buff de velocidad | ×1,35 velocidad durante 10 s (`Config.BUFF_SPEED_MULTIPLIER`, `Config.BUFF_SPEED_DURATION`) |
| Buff de defensa (mapa) | 50% de reducción de daño durante 12 s; aparece cada 22 s (`Config.BUFF_DEFENSE_REDUCTION`, `Config.BUFF_DEFENSE_DURATION`, `Config.DEFENSE_SPAWN_INTERVAL`) |
| Bloqueo y Parry | 70% de reducción al bloquear (`Config.BLOCK_DAMAGE_REDUCTION`), ventana de Parry de 0,25 s (`Config.PARRY_WINDOW`), disparo reflejado 25 de daño (`Config.PARRY_PROJECTILE_DAMAGE`), recarga al soltar 0,45 s (`Config.BLOCK_COOLDOWN`) |
| Huecos de habilidades activas por jugador | 3 (`Config.ABILITY_SLOTS`) |
| Habilidades ofrecidas al empezar la run | 3 (`Config.START_ABILITY_CHOICES`) |
| Esquiva perfecta | ventana de 0,15 s antes del impacto; ralentiza al 30% durante 1,5 s a los enemigos a ≤ 8 studs del esquivado (`Config.PERFECT_DODGE_WINDOW`, `Config.PERFECT_DODGE_SLOW`, `Config.PERFECT_DODGE_SLOW_SECONDS`, `Config.PERFECT_DODGE_RADIUS`) *(propuesto, por ajustar)* |
| Opacidad de VFX de aliados | 55% (`Config.ALLY_VFX_OPACITY`) *(propuesto)* |
| Golpe de Gracia | disponible bajo 15% de vida o con 4 acumulaciones de aturdimiento vivas; cura 5 HP; 0,6 s de invulnerabilidad (`Config.COUP_HEALTH_FRACTION`, `Config.COUP_DAZE_STACKS`, `Config.COUP_HEAL`, `Config.COUP_INVULN_SECONDS`) *(propuesto)* |

**Habla con el cliente mediante:** los remotos `Attack`, `Dash` y `Spin` (eventos del jugador) y
atributos en el jugador para la vida y las recargas. Ver [docs/combat.md](../../docs/combat.md).

### Ritmo

**Qué hace:** mantiene el combate rápido y fluido con el kit ágil del jugador, pero con oleadas
legibles que llegan desde el perímetro y escalan limpiamente entre dificultades sin agobiar en
`Fácil` o `Normal`.

**Reglas:**

- **Grupos vivos y equilibrados.** Cada oleada aplica `Config.WAVE_SIZE_MULT` (`×1,25`) sobre la
  tabla de sala antes del multiplicador de dificultad y cooperativo; los jefes no se multiplican.
  El total vivo nunca pasa de `Config.MAX_ACTIVE_ENEMIES`. Con Horda, los que no caben esperan fuera y
  entran de `Config.WAVE_RESERVE_GROUP` (`4`) en 4 según mueren otros; la oleada no acaba hasta matarlos.
- **Sin oleadas encadenadas a mitad de pelea.** La siguiente oleada solo entra cuando **toda la
  oleada actual ha sido eliminada** (`Config.WAVE_CHAIN_REMAINING = 0`), seguida de un respiro de
  `Config.WAVE_GAP_SECONDS` (`1,6 s`) para recoger drops y reposicionarse.
- **Los enemigos aparecen lejos del jugador.** Las oleadas se reparten por el anillo exterior junto
  a los muros (`Waves.spawnRingFar`), rotado en cada oleada y filtrando cualquier punto a menos de
  `Config.ENEMY_MIN_SPAWN_DISTANCE` (`48` studs) de cualquier jugador vivo (en solitario o
  cooperativo), de modo que ningún enemigo aparezca de golpe encima del grupo.
- **Presión justa y legible.** Como máximo 2 Centinelas atacan a la vez a un jugador
  (`Config.AI_MAX_MELEE_ATTACKERS`), los Cazadores escalonan sus disparos
  (`Config.AI_RANGED_STAGGER_SECONDS = 0,85 s`) y mantienen `26` studs, y las velocidades base
  mantienen al jugador (`28` studs/s) siempre más rápido que cualquier perseguidor en las cuatro
  dificultades.

**Números:**

| | |
|---|---|
| Tamaño de las oleadas | ×1,25 sobre la tabla de cada sala (`Config.WAVE_SIZE_MULT`) |
| Transición entre oleadas | Solo al limpiar toda la oleada actual (`0` vivos), tras `1,6 s` (`Config.WAVE_CHAIN_REMAINING`, `Config.WAVE_GAP_SECONDS`) |
| Distancia mínima de aparición | Anillo perimetral a `≥ 48` studs de cada jugador vivo (`Config.ENEMY_MIN_SPAWN_DISTANCE`) |
| Atacantes cuerpo a cuerpo simultáneos | 2 por jugador (`Config.AI_MAX_MELEE_ATTACKERS`) |
| Velocidad base de los enemigos (`Normal`) | Centinela 15, Cazador 10,5, Detonante 19,5, Coloso 13,5, Artillero 11, Voltaico 17,5 studs/s (`Config.ENEMY_KINDS`) |


---

## Rango de Estilo

`server/features/style/` (la regla pura en `shared/features/style/StyleRank.luau`)

Status: agreed (reglas) · números por ajustar jugando

**Qué hace:** puntúa cómo pelea cada jugador con una letra **D → C → B → A → S → SS → SSS**. Es
un tutorial sin texto (pilar 3): enseña que variar, esquivar y no recibir golpes es lo correcto.
*(Tomado de Devil May Cry.)*

**Reglas:**

- Cada jugador tiene su letra y una barra. Sube al conectar golpes, y sube **más** con parry,
  esquiva perfecta, romper un blindaje, Golpe de Gracia y pegar a un enemigo que un aliado tiene
  aturdido (combo de equipo).
- **Repetir la misma acción rinde cada vez menos**: las últimas `Config.STYLE_REPEAT_MEMORY`
  acciones se recuerdan y una repetida da una fracción de los puntos.
- La barra **se vacía con el tiempo** si no pega a nadie.
- **Recibir daño baja 2 letras** (`Config.STYLE_HIT_PENALTY_RANKS`). Duele sin borrar todo.
- No hay ranking entre jugadores: cada uno ve su letra, y el HUD muestra también la **letra del
  escuadrón** (la media), para que en cooperativo sea un objetivo común y no una competencia.
- Subir de letra suena con `style-rank-up.ogg`; llegar a SSS, con `style-rank-sss.ogg`. Lo oye solo
  quien subió.
- Bloquear o parrear un golpe **no** cuesta estilo: solo un golpe que entra.

**Open:** la sacudida de la letra al subir no está hecha; hoy cambia de letra y de color sin
animación. No bloquea nada.

**Qué da:**

- **Llena la Sobrecarga** más rápido cuanto más alta la letra (ver Sobrecarga).
- **Más drops:** si quien mata está en la letra S o más, la probabilidad de drop de esa muerte
  sube (`Config.STYLE_DROP_BONUS`).
- **Nota al final de la run:** `RunResult` muestra a cada jugador su letra media (ponderada por
  tiempo) y su mejor letra.
- Solo cuenta mientras se pelea una run: en el Hub, en pausa y en la pantalla de resultado ni sube
  ni baja. Empieza en D en cada run nueva o reintento.
- **No** multiplica la moneda permanente (decidido).

**Números** (propuestos, para ajustar en Studio):

| | |
|---|---|
| Umbrales por letra | D 0 · C 50 · B 130 · A 240 · S 380 · SS 560 · SSS 780 puntos (`Config.STYLE_THRESHOLDS`). Bajados tras el playtest del 2026-12-03 (subía muy lento): un combo limpio más un pesado ya llega a C |
| Puntos por evento | golpe 10 · remate 20 · pesado 35 · habilidad 30 · parry 60 · esquiva perfecta 60 · rotura de blindaje 80 · Golpe de Gracia 70 · combo de equipo +15 (`Config.STYLE_POINTS`) |
| Repetición | se recuerdan las últimas 3 acciones; repetida rinde 50% (`Config.STYLE_REPEAT_MEMORY`, `Config.STYLE_REPEAT_FACTOR`) |
| Decaimiento | 12 puntos/s tras 4 s sin pegar (`Config.STYLE_DECAY_PER_SECOND`, `Config.STYLE_DECAY_DELAY`). Antes 40/s tras 2 s: bajaba demasiado rápido |
| Golpe recibido | −2 letras (`Config.STYLE_HIT_PENALTY_RANKS`) |
| Bonus de drop | +10% desde S (`Config.STYLE_DROP_BONUS`) |

**Habla con el cliente mediante:** atributos en el jugador (`Attr.Player.StyleRank`,
`StylePoints`), sin remotos: los eventos que dan puntos ya los decide el servidor.

---

## Sobrecarga

`server/features/combat/` y `server/features/style/` (las reglas en `shared/features/style/Overcharge`)

Status: agreed (reglas) · números por ajustar jugando

**Qué hace:** una habilidad activa con un medidor en lugar de recarga. El medidor se llena
peleando, más rápido cuanto más alta la letra de estilo. Lleno, se lanza y transforma al jugador
durante unos segundos. *(Tomado del Devil Trigger de
DMC.)*

**Reglas:**

- **Es una habilidad activa y ocupa uno de los 3 huecos**: si hay que activarla, es una activa.
  Se consigue, sube de nivel y se reemplaza en el 1-de-3 como cualquier otra, y es de las
  gratuitas. Quien no la tiene en un hueco no tiene medidor. *(Decidido 2026-12-30; revierte la
  tarjeta pasiva con tecla propia del 2026-12-03.)*
- **No sale en la elección inicial**: sería la única habilidad en la primera sala, y vacía.
- El medidor se llena con los mismos puntos que da el Rango de Estilo, más rápido cuanto más alta
  la letra; no se llena mientras la Sobrecarga está activa.
- **Se lanza desde su hueco** cuando el medidor está lleno, con la tecla, el botón o el actuador
  táctil de ese hueco. Es instantánea: no apunta ni corta el golpe en curso.
- **Cada nivel llena el medidor más rápido y alarga la transformación**; no tiene daño ni recarga
  que escalar.
- **Reemplazarla vacía el medidor.** Una transformación en curso termina con normalidad.
- Activa: más daño, más velocidad, regeneración de vida y **no se le puede aturdir** durante
  `Config.OVERCHARGE_SECONDS` (más lo que añade el nivel).
- Si dos o más jugadores la activan con menos de `Config.OVERCHARGE_SYNC_WINDOW` de diferencia,
  es **Sobrecarga Sincronizada**: un bonus extra para todos los que la activaron.
- Corte Final (`overdrive`) sigue en el pool como habilidad activa: son cosas distintas.

**Números** (propuestos): medidor lleno con 400 puntos de estilo en D, +15% por letra; +30% daño,
+20% velocidad, 3 HP/s durante 8 s; cada nivel por encima del 1, +15% de llenado y +1 s (a nivel 4,
×1,45 y 11 s); sincronizada +15% daño dentro de 2 s
(`Config.OVERCHARGE_LEVEL_METER_STEP`, `Config.OVERCHARGE_LEVEL_SECONDS_STEP`,
`Config.OVERCHARGE_METER_POINTS`, `Config.OVERCHARGE_RANK_STEP`, `Config.OVERCHARGE_DAMAGE_MULT`,
`Config.OVERCHARGE_SPEED_MULT`, `Config.OVERCHARGE_REGEN`, `Config.OVERCHARGE_SECONDS`,
`Config.OVERCHARGE_SYNC_WINDOW`, `Config.OVERCHARGE_SYNC_BONUS`).

**Habla con el cliente mediante:** atributos en el jugador (medidor y estado activo) y el remoto
`UseAbility` de las demás habilidades.

---

## Infusiones

`server/features/upgrades/` y `server/features/combat/` (las reglas puras en `shared/features/upgrades/Infusions`)

Status: agreed (propuesta de Claude aceptada 2026-12-03 sin revisar en detalle) · números por ajustar jugando

**Qué hace:** cambia el **comportamiento** de las acciones básicas, no solo sus números, para que
el combo mismo sea distinto de una run a otra. *(Tomado de las bendiciones y Dúos de Hades.)*

**Reglas:**

- Las infusiones son **un tipo más de tarjeta del 1-de-3**, junto a habilidades, estadísticas y
  pasivas de movimiento.
- Cuatro **familias**, las mismas que ya representan los enemigos: **Escarcha** (ralentiza y
  congela), **Peste** (daño en el tiempo y zonas), **Tormenta** (cadenas y velocidad) y
  **Reliquia** (escudos y apoyo).
- Cada infusión ocupa una **ranura** de acción: **Ataque**, **Dash** o **Parry**. Cada ranura
  lleva una sola infusión; una nueva en la misma ranura la reemplaza (el jugador elige).
- **Dúos:** cuando un jugador tiene infusiones de dos familias distintas, el pool puede ofrecerle
  un Dúo de esas dos, que modifica a ambas (ejemplo: Escarcha + Tormenta, los enemigos congelados
  reciben rayos en cadena con el doble de daño).
- **Primera versión: Dúos personales** (dos familias en el mismo jugador). Los **Dúos de
  escuadrón** (familias de dos jugadores distintos que se activan al pegar al mismo enemigo)
  quedan para una segunda versión.
- Cada oferta de sala suma `Config.INFUSION_CARDS_PER_ROLL` (2) infusiones al bote de candidatas,
  más cada Dúo al que el jugador ya tenga derecho. Un Dúo solo funciona mientras sus dos familias
  estén equipadas: si reemplazas una infusión y se va la familia, el Dúo se apaga hasta que vuelva.
- Las infusiones y los Dúos **no tienen rareza** en esta versión.
- Solo el **combo básico** activa la infusión de Ataque (no las habilidades ni el pesado).

| | Ataque | Dash (alrededor del jugador) | Parry (alrededor del jugador) |
|---|---|---|---|
| **Escarcha** | *Filo Helado*: cada golpe ralentiza al 55% 1,6 s | *Estela Gélida*: ralentiza al 55% | *Parry Congelante*: ralentiza al 15% 1,2 s |
| **Peste** | *Hoja Infecta*: cada golpe envenena 4/s 3 s | *Rastro Corrosivo*: envenena | *Nube Tóxica*: envenena |
| **Tormenta** | *Filo de Tormenta*: el remate encadena rayos a 2 enemigos (9) | *Paso Relámpago*: electrocuta (9) | *Parry Voltaico*: 3 rayos (15) |
| **Reliquia** | *Golpe Consagrado*: el remate da 1,5 s de defensa | *Paso Bendito*: 1,5 s de defensa al aliado más cercano | *Parry Sagrado*: cura 6 al grupo cercano |

| Dúo | Familias | Qué hace |
|---|---|---|
| *Ventisca Eléctrica* | Escarcha + Tormenta | Rayos ×2 contra enemigos ralentizados |
| *Gangrena Helada* | Escarcha + Peste | Veneno ×2 contra enemigos ralentizados |
| *Santuario Glacial* | Escarcha + Reliquia | Los efectos de Reliquia también ralentizan alrededor |
| *Descarga Pútrida* | Peste + Tormenta | Tus rayos también envenenan |
| *Diezmo* | Peste + Reliquia | Envenenar te cura 1 (como mucho cada 0,5 s) |
| *Égida Voltaica* | Tormenta + Reliquia | Los efectos de Reliquia también fulminan al enemigo más cercano (15) |

Radios: Dash 7 studs, parry 9, cadena de rayos 12, grupo de Reliquia 24 (`Config.INFUSION_*`).

**Habla con el cliente mediante:** el mismo flujo de `PickUpgrade` que el resto de tarjetas, y
atributos en el jugador con la infusión de cada ranura.

---

## Élites

`server/features/enemies/` (la regla pura de elección de afijos en `shared/features/enemies/`)

Status: agreed (reglas) · números por ajustar jugando

**Qué hace:** convierte a algunos enemigos normales en versiones más duras con **blindaje** y un
**afijo**, para que el ataque pesado, el parry y las habilidades tengan un objetivo claro y para
que el bloqueo suave + hitstun no deje a todo enemigo encerrado en combos.

**Reglas:**

- **La Planta 1 no tiene élites**: es la de calentamiento. Desde la Planta 2 aparecen y su número
  crece por planta (tabla abajo). En `Difícil` y `Zona Muerta` aparece una élite más por oleada.
  Los jefes nunca son élite.
- Una élite se reconoce de un vistazo: aura del color de su afijo, nombre con prefijo del afijo y
  una **barra de blindaje** sobre la de vida.
- **Blindaje:** mientras le queda blindaje, la élite recibe daño normal pero **los golpes no la
  aturden** (sin hitstun ni ralentización acumulativa). Cada golpe resta blindaje según su peso: el
  remate y casi todas las habilidades restan el doble que un golpe ligero, y el ataque pesado y
  las habilidades grandes, el triple.
- **Un aturdimiento duro** (parry, Rugido, Repulsión) sobre una élite blindada **no la aturde**:
  le quita la mitad del blindaje máximo. Si eso lo rompe, sí queda aturdida (con el aturdimiento
  largo de la rotura).
- **Romper el blindaje** la deja aturdida un buen rato, con sonido de metal y vitral que estalla
  (`armor-break.ogg`) y, cuando exista el Rango de Estilo, un bonus de estilo.
- **El blindaje se regenera**: si nadie le pega durante `Config.ELITE_ARMOR_REGEN_DELAY`, vuelve a
  llenarse. Obliga al grupo a comprometerse con romperlo en vez de picarlo de a poco.
- Al aparecer una élite suena `elite-spawn.ogg`.
- **Afijos de la primera versión** (uno por élite):
  - **Blindado:** blindaje ×2.
  - **Veloz:** +30% velocidad de movimiento y ataca más seguido (recuperación y recargas ÷1,3).
    El aviso de cada ataque (*windup*) dura lo mismo, para que se siga leyendo (pilar 2).
  (`Config.ELITE_AFFIXES`)

**Números** (propuestos, para ajustar en Studio):

| | |
|---|---|
| Élites por oleada | Planta 1: 0 · Planta 2: 1 por sala, en su última oleada · Plantas 3–4: 1 por oleada · Planta 5: 2 por oleada (`Config.ELITES_PER_FLOOR`) |
| Extra en `Difícil` / `Zona Muerta` | +1 por oleada (`Config.ELITE_HARD_BONUS`) |
| Vida de élite | ×1,8 sobre la del tipo (`Config.ELITE_HEALTH_MULT`) |
| Blindaje | 60% de la vida de la élite (`Config.ELITE_ARMOR_FRACTION`) |
| Daño al blindaje | daño del golpe × 1 (ligero) · × 2 (remate y habilidades medianas) · × 3 (pesado y habilidades grandes) (`Config.ELITE_ARMOR_DAMAGE_MULT`); un aturdimiento duro quita el 50% del máximo (`Config.ELITE_ARMOR_STUN_FRACTION`) |
| Aturdimiento al romperlo | 2,5 s (`Config.ELITE_ARMOR_BREAK_STUN`) |
| Regeneración | se llena entera tras 4 s sin recibir golpes (`Config.ELITE_ARMOR_REGEN_DELAY`) |

**Pueden ser élite** todos los tipos salvo el Detonante, los Esqueletos Despojos y el Sabueso
Autómata, que son de enjambre o de un solo uso (`Config.ELITE_EXCLUDED_KINDS`). *(Decidido
2026-12-03.)*

**Habla con el cliente mediante:** la barra de blindaje y el aura son instancias en el modelo del
enemigo y se replican solas; los golpes sobre blindaje llegan al atacante como golpes blindados
(chispa y hitstop de golpe blindado). Sin atributos ni remotos nuevos.

**Open:** afijos Vampírico y Relicario quedan para una segunda versión.

---

## Mejoras de run

`server/features/upgrades/`

**Qué hace:** da al jugador mejoras que duran solo esa run.

**Reglas:**

- Al limpiar una sala, cada jugador recibe sus propias 3 mejoras al azar y elige 1 por su cuenta,
  en paralelo al resto del grupo para no frenar el ritmo.
- Las mejoras de run se pierden al terminar la run, se gane o se pierda. Lo único que se conserva
  es la moneda permanente (ver [progression.md](progression.md)).
- Las habilidades activas nuevas salen solo de las que ese jugador tiene desbloqueadas
  ([unlocks.md](unlocks.md)); en grupo, cada uno tira de su propio pool.
- Entre las 3 opciones puede haber habilidades nuevas (activas o pasivas de movimiento) o mejoras
  de estadísticas. Si el jugador ya tiene llenos los 3 huecos de habilidad activa
  (`Config.ABILITY_SLOTS`), una opción de habilidad activa nueva se convierte al azar en una de
  estas tres variantes (mezcladas dentro del pool de las 3 tarjetas):
  - una mejora de una habilidad activa que ya tiene;
  - la habilidad nueva, reemplazando una que ya tiene (el jugador elige cuál);
  - una mejora de estadísticas (vida, daño, velocidad...).
- Una estadística que ya está en su tope (crítico, recarga o carga pesada) no se ofrece, y si su
  tarjeta estaba en la cola se cambia por otra: ninguna elección se gasta en nada.
- El juego no se pausa mientras se elige. Los enemigos siguen activos; elegir rápido es parte del
  ritmo.
- Las elecciones sin hacer se acumulan en una cola **sin tope dentro de la misma planta**: si el
  jugador limpia varias salas sin elegir, tiene todas esas elecciones pendientes y las resuelve en
  orden cuando quiera.
- Al pasar de planta, todas las elecciones que sigan en la cola se resuelven al azar. Así nadie
  arrastra elecciones de una planta a otra, y quien no tuvo tiempo de elegir no se queda atrás.
- **Rarezas:** cada tarjeta sale con una rareza, **Común** (gris), **Rara** (azul), **Épica**
  (violeta) o **Legendaria** (dorada), con el marco de su color. La rareza multiplica el valor de
  la mejora, y una habilidad activa nueva Épica o Legendaria entra directamente en nivel 2 (y
  una subida de nivel Épica o Legendaria sube 2 niveles, sin pasar del máximo). Las rarezas
  altas son más probables en las plantas altas. Da emoción a cada elección sin contenido nuevo.
  **La elección inicial y las pasivas son siempre Comunes**: la inicial para que todas las runs
  empiecen iguales (pilar 1), las pasivas porque se tienen o no. *(Tomado de Hades.)*

**Números:**

| | |
|---|---|
| Mejoras ofrecidas por elección | 3 (`Config.UPGRADE_CHOICES`) |
| Multiplicador por rareza | Común ×1 · Rara ×1,3 · Épica ×1,6 · Legendaria ×2; niveles: +1 · +1 · +2 · +2 (`Config.UPGRADE_RARITIES`) *(propuesto)* |
| Probabilidad de rareza | Planta 1: 70 / 22 / 7 / 1 % → Planta 5: 40 / 32 / 20 / 8 % (`Config.UPGRADE_RARITY_WEIGHTS`) *(propuesto)* |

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
  - Si nadie paga en 20 segundos, o todos se rinden, la run se pierde y el grupo elige si
    juega otra vez o vuelve al Lobby (ver Seguir juntos en Grupos).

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
- **Vida al revivir:** el compañero vuelve al combate con el **50%** de su vida máxima y una breve inmunidad al levantarse. Ningún golpe ni agarre la atraviesa.

**Decidido (2026-12-23), el revivir pagado** *(construido, `RP-35`; el producto aún no existe en Roblox)*:

- No hay máximo de pagos por run.
- El grupo vuelve con toda la vida y 3 segundos de invulnerabilidad: ningún golpe ni agarre la atraviesa.
  Los enemigos conservan la suya.
- Si un fallo impide que alguien del grupo vuelva a levantarse, el revivir se devuelve a quien lo usó.
- La cuenta atrás se detiene mientras un miembro tiene abierta la ventana de compra, 30 segundos como
  mucho.
- Un pago que llega tarde, o el segundo por la misma caída, no se pierde: queda guardado y quien lo hizo
  puede usarlo gratis en otra caída. Un aviso se lo dice en el momento.
