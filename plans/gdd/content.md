# Contenido

Status: drafted

## Mapas

| Nombre | Tamaño | Notas |
|---|---|---|
| Hub | <...> | Donde aparece el jugador y arma su grupo. Cada jugador lo ve vacío. |
| The Complex (Sala de combate) | 140 × 140 studs (`Config.ROOM_SIZE`), 5 plantas × 5 salas en v1 | Complejo industrial sci-fi (`assets/models/ComplexArena.rbxmx`) cuya **paleta de neones e iluminación cambia suavemente al pasar de oleada** (`Config.WAVE_THEMES`, de cyan/ámbar en Oleada 1 hasta reactor rojo/oro en Oleada 6 y verde al limpiar la sala): hormigón oscuro, acero, franjas de peligro amarillas, puerta blindada de sector con paneles holográficos en el muro norte, ventanal de observación en el muro oeste, grúas/pasarelas superiores y puentes de conductos de energía, plataforma de elevador central, rejillas de turbinas empotradas en el suelo, **4 pilares reactores sólidos en cuadrantes (`±38, ±38`, pilar SE rebajado a `8,5` studs, no escalables) y 5 búnkeres tácticos de cobertura a media altura (únicas estructuras a las que el jugador sí puede subirse encima)** (`Config.ARENA_PILLARS`) que detienen proyectiles, además de tanques criogénicos, racks de servidores, cajas de carga, barriles, consolas iluminadas, palets bajos y rampas de cables (todos sólidos y no escalables). Ver [loop.md](loop.md). |

> Maps live as tracked models under `assets/`. Spawns on one are offsets from the model's
> pivot, never world positions — see [CLAUDE.md](../../CLAUDE.md#two-kinds-of-world-and-which-rule-applies).

**Estructura de salas por planta:**
- En el **Hito 2 (MVP de una planta)**, las 5 salas se juegan en **orden fijo**, diseñadas a mano
  para validar ritmo, combate, elecciones de 1 de 3 y jefe.
- En la **run completa (5 plantas)**, las salas normales de cada planta se eligen al azar de un
  pool propio de la planta, manteniendo la sala 5 reservada al jefe cuando esa planta tiene jefe.

## Jefes

Por ahora hay un solo jefe: **OhMyGon**. Se pelea por partes a lo largo de la run y entero al
final. La **Planta 1 no tiene jefe** (sirve para calentar y armar las primeras mejoras de la run),
y cada jefe ocupa la última de las 5 salas de su planta (no hay sala extra).

| Jefe | Dónde aparece | Notas |
|---|---|---|
| **Oh** (`BossOh`, `OH — TITÁN DEL SECTOR`) | Planta 2 | Primera parte de OhMyGon, peleada sola (`650` HP base, `11` studs de altura, resistencia del `50%` a aturdimientos). Titán mecánico pesado con núcleo de reactor expuesto y mazo sísmico, con **3 ataques telegrafiados**: (1) **Demolición Frontal** — barre un cono delantero de `115°` y `24` studs (`0,85 s` de aviso con abanico rojo en el suelo, `20` de daño y aturdimiento de `0,9 s`); (2) **Salto Titánico** — salto parabólico hacia el jugador lejano (`16–55` studs, círculo rojo en la zona de aterrizaje) que golpea un radio de `18` studs al caer (`25` de daño, aturdimiento de `1,1 s`); (3) **Pulso de Núcleo** — sobrecarga su reactor (`1,0 s`) y dispara **2 anillos escalonados de 10 orbes de plasma en 360°** (`14` de daño por orbe, bloqueables con pilares o reflejables con Parry). |
| **My** (`BossMy`, `MY — FILO DEL SECTOR`) | Planta 3 | Segunda parte, peleada sola (`700` HP base, inmune al hitstun normal, resistencia del `50%` a stuns duros). Unidad ágil con doble hoja fotónica y propulsores violeta/cian, con **3 ataques telegrafiados**: (1) **Corte Relámpago** — telegrafía una línea de carga (`0,65 s`) y encadena `2–3` dashes cortantes dejando estela energética (esquivable lateralmente o reflejable con Parry al cruce); (2) **Barrido Fotónico** — carga un rayo continuo (`0,85 s`) y barre un arco de `140°` (obliga a saltar por encima, cubrirse tras un pilar o atravesarlo con Dash); (3) **Cuchillas en Cruz** — salta hacia atrás y dispara 4 proyectiles cortantes en abanico (reflejables con Parry). |
| **Gon** (`BossGon`, `GON — NÚCLEO DE CONTENCIÓN`) | Planta 4 | Tercera parte, peleada sola (`780` HP base, inmune al hitstun normal, resistencia del `50%` a stuns duros). Unidad pesada de contención con generadores esmeralda/ámbar, con **3 ataques telegrafiados**: (1) **Lluvia de Contención** — marca `4–5` zonas circulares en la sala (`1,1 s` de aviso) que detonan y dejan áreas dañinas durante `4 s`; (2) **Pozo Gravitatorio** — abre un vórtice en el suelo (`0,9 s`) que atrae hacia el centro y explota al terminar (exige Dash/salto para romper el tirón); (3) **Anillo Sísmico Doble** — emite 2 ondas rasas consecutivas en el suelo (obliga a saltar en ritmo o usar Dash). |
| **OhMyGon** (`BossOhMyGon`, `OHMYGON — FUSIÓN DEL COMPLEJO`) | Planta 5 (la última) | Oh, My y Gon fusionados (`1100` HP base, **2 fases**, inmune al hitstun normal, resistencia del `50%` a stuns duros). **Fase 1 (`100% → 50%` HP):** alterna ataques ya aprendidos de Oh (Demolición Frontal / Salto Titánico), My (Corte Relámpago / Barrido Fotónico) y Gon (Lluvia de Contención / Pozo Gravitatorio). **Transición (`50%` HP):** pausa telegráfica de `1,5 s` con invulnerabilidad, empuje visual no dañino, iluminación a rojo núcleo e indicador `FASE 2` en `BossBar`. **Fase 2 (`<50%` HP):** cadencia `25%` más rápida y combos encadenados de los patrones ya enseñados (ej. Pozo Gravitatorio + Salto Titánico, Barrido Fotónico + Pulso de Núcleo), sin introducir mecánicas nuevas. |

Pelear las tres partes por separado antes enseña al grupo los ataques de cada una, para que en la
fusión reconozca lo que está viendo. *(Cerrado en `HS-02`.)*

## Dificultad

Antes de empezar a pelear (en la pantalla de inicio de run, o en el Hub si va en grupo), el grupo elige uno de **4
niveles de dificultad** (`Config.DIFFICULTIES`, replicado en `workspace.World:GetAttribute("Difficulty")`).
La dificultad recalibra la cantidad de enemigos por oleada, su daño, su velocidad de movimiento y su
vida. Los jefes (`isBoss = true`, como **Oh**) escalan vida, daño y velocidad, pero **nunca se
duplican** (siempre aparece 1 jefe).

| Dificultad | Id | Cantidad | Daño | Velocidad | Vida |
|---|---|---|---|---|---|
| **Fácil** | `easy` | `×0,70` (mín. 1) | `×0,60` | `×0,82` | `×0,75` |
| **Normal** | `normal` | `×1,00` | `×1,00` | `×1,00` | `×1,00` |
| **Difícil** | `hard` | `×1,25` | `×1,25` | `×1,12` | `×1,20` |
| **Zona Muerta** | `deadzone` | `×1,50` | `×1,55` | `×1,22` | `×1,40` |

## Enemigos

Cada tipo obliga al grupo a hacer algo distinto; una sala se diseña mezclándolos.

| Tipo | Qué hace | Qué le pide al jugador |
|---|---|---|
| **Centinela** (cuerpo a cuerpo) | Caballeros góticos blindados del Complejo (armadura carmesí y hierro, low-poly facetado, ojos y filos incandescentes) en 4 variantes de arma (`EnemyMelee` espada + escudo, `EnemyMeleeDual` espadas dobles, `EnemyMeleeAxe` hacha pesada y `EnemyMeleeMace` mazo triturador), con animaciones esqueléticas propias de cada arma: reposo, caminar, ataque, ataque especial, aturdimiento y muerte. Las unidades con **una sola espada (`EnemyMelee`)** activan **Paso Fantasma**: muestran un icono triangular amarillo (`!`) sobre la cabeza, encadenan al menos **3 desplazamientos ultrarrápidos en distintas direcciones** dejando estelas neón de silueta para rodear y lanzar un **tajo sorpresa inesquivable** (`12` de daño, ignora i-frames de Dash, salto y bloqueo pasivo; **solo puede evitarse haciendo Parry** a tiempo tras el destello). Las unidades con **espadas dobles** ejecutan un **ataque giratorio DPS** periódico (`1,6 s`, ticks de `4,5` de daño cada `0,25 s` en radio de 8 studs). Las unidades con **hacha (`EnemyMeleeAxe`)** pueden **lanzar su hacha giratoria a media distancia** (`13–42` studs, `0,65 s` de aviso con icono `!`, `14` de daño, reflejable con Parry); **si fallan, el hacha queda clavada en el suelo y el enemigo corre desarmado a recogerla** antes de volver a pelear. Las unidades con **mazo (`EnemyMeleeMace`)** alzan el mazo por encima de la cabeza (`0,76 s`, anillo sísmico de aviso en el suelo) y **golpean el suelo** desatando una onda de `15,5` studs (`11` de daño) que **tambalea y aturde** a los jugadores alcanzados durante `1,3 s` (reducido al bloquear). | Hacer **Parry obligatorio** al remate de Paso Fantasma; esquivar o devolver el hacha lanzada y castigar al enemigo mientras corre a recogerla; **saltar** o usar **Dash** para evitar la onda sísmica del mazo; esquivar o hacer Parry al resto de golpes y al giro de espadas dobles. |
| **Cazador** (a distancia) | Tiradores góticos de armadura cobalto que empuñan el arma a dos manos, con animación marcada de **retroceso al disparar** (cada disparo, trazadora o rayo sale del cañón del arma y baja a la altura de esquiva al llegar al jugador; empiezan a girarse hacia el jugador poco antes de disparar, con un giro suave y no de golpe), salto evasivo y muerte, en 4 variantes: rifle de plasma (`EnemyRanged`, encapuchado con capa violeta, visor cian y rifle largo de rieles brillantes) y cañón de plasma (`EnemyRangedCarbine`, máscara de gas de tres lentes, dos tanques de plasma a la espalda y abrigo largo), capaces de **cargar al máximo poder su arma con un láser guía cilíndrico que fija su línea en rojo (`0,45 s` antes de disparar) y lanza un rayo cilíndrico devastador** (`22`/`20` de daño); escopeta de energía (`EnemyRangedShotgun`, caballero de corona de pinchos y cadenas con una escopeta corta de boca ancha incandescente), que **dispara 4 líneas trazadoras en abanico divergente (`36°`, `5` de daño por proyectil) mientras apunta al frente**; y variante ocasional con **metralleta rotativa** (`EnemyRangedMinigun`, el más corpulento: ribetes dorados, visor ámbar de rejilla, cintas de munición y gatling de seis cañones con tambor amarillo) que dispara **ráfagas repetidas de 6 líneas trazadoras rápidas no reflejables con Parry** (`canParry = false`, `2,5` de daño por proyectil, pero bloqueables, saltables o esquivables tras cobertura). Si el jugador se acerca a menos de `11` studs, **retroceden dando un salto evasivo rápido** (`20` studs, enfriamiento de `7 s`). | Salir lateralmente, saltar o usar Dash al fijarse el rayo cargado (o bloquearlo), abrir hueco entre las 4 líneas de la escopeta o devolverlas con Parry, ir a por el tirador tras forzar su salto evasivo, usar cobertura/bloqueo/salto contra la metralleta rotativa (sin Parry) o devolver bolas de energía con Parry. |
| **Artillero** (`area`, en área) | Médico de la peste blindado en oliva y tela verde rasgada, con máscara de pico y gafas tóxicas, mochila de bombas de pinchos y tanque de ácido, una bomba de pinchos en una mano y un mortero de mano en el otro antebrazo (`EnemyArea`, `24` HP base); se planta, apunta el mortero al cielo y acusa el retroceso del disparo. Mantiene distancia media (`28` studs) y dispara proyectiles en arco que marcan zonas circulares de peligro en el suelo (`radio 11 studs`, `1,15 s` de aviso creciente con anillo de impacto) antes de detonar (`11` de daño) y dejar una **zona activa de plasma/ácido durante `3,5 s`** (`7` de daño cada `0,55 s`, saltable o esquivable con Dash). Respeta la regla de exclusión sobre jugadores atrapados por un Coloso. | Salir de la zona marcada antes de la detonación (Dash o correr), saltar si el borde te alcanza y presionar al Artillero cuando entra en recarga. |
| **Voltaico** (`contact`, por contacto) | Caballero rápido de armadura azul marino y oro, con casco-jaula coronado de visor eléctrico, núcleo de arco en el pecho, dos bobinas Tesla a la espalda y garras-tridente doradas (`EnemyContact`, `28` HP base); avanza encorvado con las garras atrás y abre los brazos al cargar la sobrecarga. Presiona en aproximación curva/espiral y activa periódicamente una **Sobrecarga de Contacto** (aura eléctrica cian/amarilla muy visible de `5,5` studs, `0,55 s` de aviso y `2,8 s` activa) que **inflige daño automático al tocarlo** (`7` de daño cada `0,65 s`, atravesable con i-frames de Dash o reducible con Bloqueo). | Mantener distancia de golpeo en el punto dulce del arma, usar habilidades/rango o atravesarlo con Dash (i-frames) en lugar de pegarse a su cuerpo mientras tiene el aura activa. |
| **Detonante** (explosivo) | Corredor rápido y achaparrado de armadura óxido-naranja, con visor-horno enrejado, una bomba enjaulada con la mecha encendida sobre la cabeza, núcleo incandescente enjaulado en el pecho, dinamita en un hombro y cargas de latón en el otro (`EnemyExploder`), con animación de carrera frenética, mecha (`0,8 s`: se encoge, tiembla y abre los brazos justo antes de estallar) y muerte. Su explosión ovalada (`24` de daño a jugadores, `30` a otros enemigos) daña tanto a jugadores cercanos como a otros enemigos dentro del radio (`Config.ENEMY_KINDS.exploder.enemyDamage`). | Matarlo de lejos, alejarse (o saltar cerca del borde), o atraerlo hacia un grupo de enemigos para usar su explosión a favor. |
| **Coloso** (agarrador) | Gólem gótico gigante de hierro violeta envuelto en cadenas, con casco coronado de visor en T, chimeneas a la espalda, hombreras con ventanas de arco y enormes guanteletes con runas en cruz (`EnemyGrabber`, 6,2 studs), con animación de pisada pesada, carga de embestida, **embestida rápida para atrapar** (`lunge`), abrazo opresivo al sujetar y muerte. Avisa con un **icono triangular amarillo (`!`)** sobre la cabeza y embiste; si atrapa al jugador, lo inmoviliza quitándole `6` de vida por segundo (`Config.ENEMY_KINDS.grabber.grabDamagePerSecond`). Si el jugador se mantiene fuera de su alcance de agarre (entre `16` y `34` studs), hace una **embestida de toro**: se agacha bajando el hombro con brillo rojo y el icono `!` (`0,68 s`), y luego carga en línea recta (`0,6 s`, dirección fijada al arrancar); a quien atropella le quita `10` de vida, lo **lanza unos 17 studs** y lo **aturde `1,1 s`** (enfriamiento de `6,5 s`). Bloquear reduce el daño y deja el empuje y el aturdimiento a la mitad; el Parry no sirve contra un placaje. | Esquivar la embestida con Dash al ver el icono de alerta sobre su cabeza; si queda atrapado, pulsar el botón de ataque 10 veces (`Config.GRAB_ESCAPE_PRESSES`) o recibir ayuda de compañeros atacando al agarrador. Contra la embestida de toro (brillo rojo), **salir de la línea de carga** con un Dash lateral o bloquearla. |

| **Predicador de Reliquias** (`preacher`, soporte / aura) | Clérigo gótico de mitra alta y túnica oscura que alza un relicario dorado (`EnemyPreacher`, `24` HP base). Mantiene distancia detrás de la línea frontal y canaliza una **Bendición de Reliquia** que otorga **escudo dorado (`RelicShield`) y prisa de movimiento (`RelicHasteUntil`)** a los aliados cercanos mediante un sello rúnico en el suelo y haces de luz. | Priorizarlo al verlo en la retaguardia o cortar su canalización antes de que blinde a los pesos pesados. |
| **Centinela Gárgola** (`gargoyle`, aéreo / emboscada) | Gárgola de piedra gótica con alas desplegadas que **flota por encima de la cobertura baja** (`hoverHeight`, `EnemyGargoyle`, `26` HP base). Alterna ráfagas aéreas con un **Picado Carmesí** que se lanza sobre el jugador y detona un cráter de piedra en impacto. | Vigilar su elevación sobre las coberturas, esquivar el picado con Dash lateral y castigar su aterrizaje. |
| **Carcelero de Cadenas** (`jailer`, tanque / gancho) | Verdugo acorazado de hierro forjado y cadenas incandescentes (`EnemyJailer`, `62` HP base). Lanza una **Cadena de Hierro** a media distancia que **engancha, arrastra y aturde** al jugador hacia su alcance de cuerpo a cuerpo. | Esquivar lateralmente o usar cobertura al ver su aviso de lanzamiento; bloquear/parry si entra en corto alcance. |
| **Inquisidor Sombrío** (`inquisitor`, asesino / teletransporte) | Acechador con máscara de pico y dobles hojas en los antebrazos (`EnemyInquisitor`, `26` HP base). Se desvanece en **velo sombrío** para aparecer a la espalda del jugador con una **ráfaga doble**, y vuelve a desaparecer al bajar de `55%` de vida. | Responder al sello sombrío con Parry o Dash y rematarlo mientras su escape está en enfriamiento. |
| **Sabueso Autómata** (`hound`, enjambre / presión rápida) | Bestia mecánica cuadrúpeda con columna de púas incandescentes (`EnemyHound`, `12` HP base). Ataca en **manadas rápidas** con mordiscos en salto para sacar al jugador de su cobertura. | Limpiar la manada con cortes amplios, Torbellino, Rugido o Descarga antes de quedar rodeado. |

### Vida

Unos enemigos tienen que aguantar más que otros, para que cada tipo tenga su papel: los peligrosos
pero frágiles caen rápido, los Centinelas aguantan más cuanto más pesada es su arma, y
el Coloso es el muro de la oleada. Como retiene a un compañero, derribarlo tiene que ser una
decisión del grupo, no un golpe suelto. Valores en `Normal` (escalados por `Config.DIFFICULTIES`):

| Enemigo | Vida | Contra el combo básico (40 de daño) |
|---|---|---|
| Sabueso Autómata (manada) | 12 | 1 golpe / área |
| Portador de Pólvora (explosivo) | 14 | 1–2 golpes |
| Cazador: ballesta / trabuco / vitral / órgano | 18 / 22 / 22 / 28 | 2–3 golpes (órgano, 1 combo) |
| Artillero / Predicador de Reliquias | 24 / 24 | 2–3 golpes |
| Centinela Gárgola / Inquisidor Sombrío | 26 / 26 | ~1 combo |
| Voltaico (por contacto) | 28 | 1 combo |
| Centinela: espada / doble hoja / hacha / maza | 24 / 30 / 34 / 42 | 2–3 golpes la espada; ~1 combo el resto |
| Carcelero de Cadenas | 62 | ~1,5–2 combos |
| Coloso | 90 | 2+ combos |

Cada variante de arma puede tener su propia vida (`health` en su entrada de
`Config.ENEMY_KINDS`); si no la define, usa la de su tipo.

**Decidido (VS-02):** se mantiene la combinación embestida → agarre del Coloso sin enfriamiento
extra de agarre (el aturdimiento de `1,3 s` acaba antes de que agarre, así que un Dash a tiempo
escapa limpiamente), y el jefe **Oh** es completamente inmune al hitstun normal (solo responde a
stuns duros al 50% de duración).

Los números de cada tipo (vida, velocidad, daño, alcance, tiempos) están en
`Config.ENEMY_KINDS`, sus ataques en `Config.ENEMY_ATTACKS`, y las oleadas de cada sala en
`Config.FLOORS`. Las 6 oleadas fijas de la antigua sala de prueba (`Config.WAVES`, con **Oh** en la
oleada 6) ya no se juegan: desde la run de 5 plantas, Oh aparece en la sala 5 de la planta 2.

El Coloso es el caso extremo: el único enemigo que castiga ir solo, porque un compañero puede
salvarte. En los tres controles (PC, mando y móvil) se escapa pulsando el mismo botón de ataque
(`Attack` -> remoto `GrabEscape`).

- **Ayuda en paralelo:** los compañeros pueden atacar al Coloso en cualquier momento (pulse el
  botón el jugador atrapado o no). Cada golpe de un compañero daña al Coloso y además suma
  progreso de liberación (`Config.GRAB_ALLY_HIT_PROGRESS`); matarlo libera de inmediato.
- **Escape y castigo:** hacen falta **10 pulsaciones** (`Config.GRAB_ESCAPE_PRESSES`) para soltarse,
  y mientras está sujeto pierde **6 HP/s** (`Config.ENEMY_KINDS.grabber.grabDamagePerSecond`). Mientras
  el jugador está atrapado, **el resto de enemigos lo ignoran sin quedarse quietos** (en cooperativo
  siguen persiguiendo a los demás jugadores libres; en solitario merodean por la sala esquivando al
  jugador atrapado) para evitar muertes instantáneas injustas sin congelar la escena. Tras
  liberarse hay 1 s de inmunidad (`Config.GRAB_IMMUNITY_SECONDS`) y el Coloso entra en `recover`.
- **IA táctica de escuadrón y anti-agrupación:** en lugar de lanzarse todos juntos o dejarse
  "hacer bolita" fácilmente, los enemigos se reparten los **360° alrededor del jugador** en
  sectores angulares distintos con cambios impredecibles de flanco cada pocos segundos:
  - **Dispersión y ataque en pinza (melee):** como máximo 2 Centinelas atacan a un
    mismo jugador simultáneamente (`Config.AI_MAX_MELEE_ATTACKERS`), curvando su aproximación
    desde lados opuestos; el resto ocupa sectores distintos en el anillo de flanqueo
    (`Config.AI_FLANK_RADIUS`) y toma el relevo cuando un atacante entra en `recover` (retroceso
    diagonal táctico) o muere. La repulsión cuadrática (`Config.ENEMY_SPACING = 9.5`) impide que
    se apilen en un solo bloque.
  - **Fuego cruzado y cadencia escalonada (Cazadores):** se reparten en sectores opuestos a
    gran separación (`Config.AI_RANGED_SPACING = 16`) y escalonan sus disparos
    (`Config.AI_RANGED_STAGGER_SECONDS`).
  - **Intercepción en arco y emboscada (Detonante y Coloso):** el Detonante combina predicción
    de trayectoria con aproximación curva por su propio sector para cortar el paso, y el Coloso
    rodea hacia el punto ciego antes de embestir.
  - **Reparto cooperativo:** en grupos de 2 a 4 jugadores, los enemigos reparten presión entre el
    equipo (`Config.AI_COOP_CROWD_PENALTY`) en lugar de hacer fila detrás de un único jugador.
- **Fuego amigo del Detonante:** al detonar en un volumen ovalado (`blastRadius` × `blastHeight`),
  daña a cualquier jugador dentro del óvalo y también a los demás enemigos cercanos
  (`Config.ENEMY_KINDS.exploder.enemyDamage`), permitiendo al jugador usar su explosión como ventaja
  táctica. Los enemigos eliminados por la explosión pueden soltar drops normalmente.
