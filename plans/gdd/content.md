# Contenido

Status: drafted

## Mapas

| Nombre | Tamaño | Notas |
|---|---|---|
| Hub | <...> | Donde aparece el jugador y arma su grupo (el place del Lobby; sala construida en Studio, `places/lobby/`). Se ve a todos los jugadores del servidor. En el centro del estrado está el emblema del Complejo (la C cruzada por la espada, con un anillo de runas). |
| The Complex (Sala de combate) | 140 × 140 studs (`Config.ROOM_SIZE`), 5 plantas × 5 salas en v1 | Complejo industrial sci-fi (mapa `ComplexArena`, construido en Studio: `places/run/Workspace/Maps/`) cuya **paleta de neones e iluminación cambia suavemente al pasar de oleada** (`Config.WAVE_THEMES`, de cyan/ámbar en Oleada 1 hasta reactor rojo/oro en Oleada 6 y verde al limpiar la sala): hormigón oscuro, acero, franjas de peligro amarillas, puerta blindada de sector con paneles holográficos en el muro norte, ventanal de observación en el muro oeste, grúas/pasarelas superiores y puentes de conductos de energía, plataforma de elevador central, rejillas de turbinas empotradas en el suelo, **4 pilares reactores sólidos en cuadrantes (`±38, ±38`, pilar SE rebajado a `8,5` studs, no escalables) y 5 búnkeres tácticos de cobertura a media altura (únicas estructuras a las que el jugador sí puede subirse encima)** (`Config.ARENA_PILLARS`) que detienen proyectiles, además de tanques criogénicos, racks de servidores, cajas de carga, barriles, consolas iluminadas, palets bajos y rampas de cables (todos sólidos y no escalables). **Hitos fijos en todas las variantes de arena:** el Obelisco Rúnico siempre en el centro (el jugador aparece justo al sur), La Plañidera y el Elevador de Oleadas en el flanco oeste, y el Confesionario en Ruinas al norte. Ver [loop.md](loop.md). |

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
| **Centinela** (cuerpo a cuerpo) | Caballeros góticos blindados del Complejo en 4 variantes de arma (`EnemyMelee` espada + escudo, `EnemyMeleeDual` espadas dobles, `EnemyMeleeAxe` hacha pesada y `EnemyMeleeMace` mazo triturador). **Espada:** **Paso Fantasma** (3 desplazamientos ultrarrápidos + remate inesquivable que exige Parry). **Dobles hojas:** **ataque giratorio DPS** (`1,6 s`) + **Corte Cruzado en X** (proyectil de aire corto a `12` studs si el jugador intenta huir). **Hacha:** **lanzamiento de hacha giratoria** (`13–42` studs) + **Furia Desarmada** (al correr a recoger el hacha clavada sube velocidad `+25%` y lanza puñetazos rápidos). **Mazo:** **golpe sísmico en el suelo** (`15,5` studs, aturde `1,3 s`) + **Rompeguardias** (su `meleeStrike` hace el doble de daño a la guardia/bloqueo). | Hacer Parry obligatorio al remate de Paso Fantasma; castigar o parrear el Corte Cruzado en X; evitar los puñetazos veloces del hacha desarmada; evitar bloquear en seco al Centinela de Maza y saltar su onda sísmica. |
| **Cazador** (a distancia) | Tiradores góticos de armadura cobalto en 4 variantes, con salto evasivo (`20` studs, CD `7 s`): **Cazador de Brujas** (`rifle`, ballesta pesada): cada 3 disparos lanza un **Virote Marcador** azul que reduce la defensa del jugador un `15%` durante `4 s`. **Inquisidor de Trabuco** (`shotgun`): abanico de 4 perdigones (`36°`) + **Culatazo** (si el jugador está a melé y su salto evasivo está en enfriamiento, golpea con la culata para empujarlo). **Mago de Vitral** (`plasma`): ráfaga de 2 fragmentos arcanos + rayo cargado que fija su línea roja (`0,45 s`). **Artillero de Órgano** (`minigun`): ráfaga de 6 proyectiles no reflejables + **Sobrecalentamiento** (al acabar la ráfaga libera vapor caliente en radio de `5` studs durante `1 s`). | Esquivar el Virote Marcador azul, respetar el Culatazo si se presiona al Trabuco, salir lateralmente del rayo del Mago de Vitral y esperar a que disipe el vapor del Artillero de Órgano antes de pegarse. |
| **Alquimista de la Peste** (`area`, negación de zona y DoT) | Reemplazo del Artillero (`EnemyArea`, `30` HP base): médico de la peste con sombrero de ala ancha, máscara de pico, gafas tóxicas, arnés trasero de madera con 3 frascos verdes y pulverizador de bronce. **Rociada de Miasma:** barre un cono amplio con ácido y gas tóxico continuo. **Bombardeo de Viales:** arroja 3 frascos en arco que crean charcos corrosivos persistentes que dañan y reducen la defensa (`-25%`). **Niebla de Esporas:** libera una nube densa a su alrededor que oscurece la visión mientras se reposiciona a otro flanco. **Punto Débil (Reacción en Cadena):** un impacto directo por la espalda sobre sus frascos verdes lo detona al instante, matándolo y dejando un gran charco ácido que daña también a los enemigos cercanos. | No quedarse quieto en los charcos corrosivos y rodear su espalda para reventar los frascos del arnés y desencadenar la reacción en cadena contra su escuadrón. |
| **Flagelante de Tormenta** (`contact`, por contacto) | Caballero rápido de armadura azul marino y bobinas Tesla (`EnemyContact`, `28` HP base). Presiona en espiral con aura eléctrica pasiva y **Sobrecarga de Contacto** (`5,5` studs, `2,8 s`). **Descarga Final (al morir):** al caer a `0` HP libera un arco eléctrico de `6` studs que aturde `0,5 s` a jugadores cercanos y recarga el aura de otro Flagelante cercano. | Golpear al límite del alcance, usar Dash con i-frames y no quedarse pegado al rematarlo para evitar su Descarga Final. |
| **Portador de Pólvora** (`exploder`, explosivo) | Corredor suicida (`EnemyExploder`, `14` HP) con mecha de `0,8 s` y explosión ovalada con fuego amigo (`24` a jugadores, `30` a enemigos). **Mecha Inestable (pasiva):** incluso si muere por un golpe normal antes de encender su mecha, cae al suelo y detona a los `0,6 s` de todas formas. | Rematarlo y apartarse de inmediato durante los `0,6 s` de Mecha Inestable, o aprovechar su detonación contra enemigos pesados. |
| **Coloso** (`grabber`, agarrador) | Gólem gótico gigante (`EnemyGrabber`, `90` HP): combina **agarre** (`6` HP/s, 10 pulsaciones para soltarse), **embestida de toro** (`16–34` studs, empuja y aturde `1,1 s`) y **Pisada Sísmica** (`0,65 s` de aviso, `4` HP + fuerte empuje) si el jugador intenta rodearle la espalda para esquivar el agarre. | Esquivar la embestida lateralmente, no confiarse a su espalda ante la Pisada Sísmica y liberar rápido a compañeros atrapados. |
| **Caballero de la Ventisca** (`frostKnight`, tanque CC) | Tanque lento de armadura escarchada con corona de carámbanos, mortero de mano helado y relicario de cristal azul en la espalda (`EnemyFrostKnight`, `76` HP base, `-35%` daño frontal). **Aliento de Glaciar:** cono continuo gélido que acumula **Escarcha** (ralentiza movimiento y velocidad de ataque). **Muro de Carámbanos:** golpea el suelo levantando una línea de estalagmitas de hielo sólidas que bloquean paso y proyectiles. **Novas del Relicario (reactiva):** al recibir daño cuerpo a cuerpo sostenido desata una onda helada que empuja y deja el suelo resbaladizo. **Punto Débil:** golpear el relicario de su espalda lo rompe, aturdiéndolo `3 s` y eliminando su capacidad de aplicar Escarcha. | Flanquear su espalda para romper el relicario azul, rodear o aprovechar el Muro de Carámbanos y no encadenar combos infinitos frente a él sin esperar la Nova. |
| **Nigromante del Osario** (`necromancer`, invocador / soporte) | Liche esquelético flotante de túnica púrpura, corona de cráneos, grimorio encadenado y báculo de tres calaveras (`EnemyNecromancer`, `28` HP base). Mantiene máxima distancia detrás de sus aliados. **Alzar de las Grietas:** invoca 2–3 **Esqueletos Despojos** (`skeleton`, `8` HP, mueren de 1 golpe pero corren rápido a rodear). **Descarga Necrótica:** proyectiles lentos verde-violeta que persiguen ligeramente al jugador. **Vínculo de Hueso:** canaliza un haz hacia un aliado pesado otorgándole un escudo de huesos flotantes que absorbe el siguiente impacto fuerte. **Paso Espectral:** al acercarse demasiado se disuelve en ceniza y reaparece atrás dejando humo púrpura que oscurece la visión. | Cortar su línea de retaguardia cuanto antes, limpiar rápido los Esqueletos Despojos y parrear o esquivar las Descargas Necróticas teledirigidas. |
| **Predicador de Reliquias** (`preacher`, soporte / aura) | Clérigo gótico (`EnemyPreacher`, `24` HP base). Canaliza **Bendición de Reliquia** (escudo dorado + prisa a 3 aliados), retrocede con salto evasivo y usa **Censura Cegadora** (`0,9 s` aviso dorado -> destello frontal de `12` studs que aturde `0,7 s` si el jugador lo mira de frente). | Priorizarlo en retaguardia y girar la mirada o hacer Dash detrás de él al ver el destello dorado de Censura Cegadora. |
| **Centinela Gárgola** (`gargoyle`, aéreo / emboscada) | Gárgola alada (`EnemyGargoyle`, `26` HP base) que flota sobre coberturas, dispara ráfagas de 3 proyectiles y ejecuta **Picado Carmesí**. **Piel de Piedra (al bajar de 40% HP):** cae al suelo plegando las alas durante `2 s`, reduce el daño recibido en `60%` y regenera `8` HP salvo que el jugador rompa la piedra con un golpe pesado o Parry. | Guardar un golpe pesado para romper su petrificación antes de que se cure y vigilar su picado aéreo. |
| **Carcelero de Cadenas** (`jailer`, tanque / gancho) | Verdugo acorazado (`EnemyJailer`, `62` HP base). Lanza una **Cadena de Hierro** que engancha, arrastra y aturde. **Grillete de Lastre (pasiva):** cada impacto de su cadena o golpe cuerpo a cuerpo aplica `2,5 s` de lentitud (`-25%` velocidad de movimiento). | Esquivar la cadena lateralmente y usar Dash (en vez de caminar lento bajo Grillete) si intenta encerrarte con un Coloso o Detonante. |
| **Inquisidor Sombrío** (`inquisitor`, asesino / teletransporte) | Acechador con máscara de pico (`EnemyInquisitor`, `26` HP base). Se desvanece para aparecer a la espalda con ráfaga doble, escapa al bajar de `55%` HP y deja un **Señuelo de Humo** durante `1,5 s` en su posición anterior tras desaparecer. | No malgastar combos en el Señuelo de Humo y responder a su aparición trasera con Parry o Dash. |
| **Sabueso Autómata** (`hound`, enjambre / presión rápida) | Bestia mecánica cuadrúpeda (`EnemyHound`, `12` HP base) que muerde en salto. **Instinto de Manada (pasiva):** gana `+15%` de velocidad de movimiento y velocidad de ataque por cada otro Sabueso vivo en un radio de `20` studs. | Romper la manada de inmediato con cortes amplios o áreas antes de que escalen su velocidad en grupo. |

### Vida

Unos enemigos tienen que aguantar más que otros, para que cada tipo tenga su papel: los peligrosos
pero frágiles caen rápido, los Centinelas aguantan más cuanto más pesada es su arma, y
el Coloso es el muro de la oleada. Como retiene a un compañero, derribarlo tiene que ser una
decisión del grupo, no un golpe suelto. Valores en `Normal` (escalados por `Config.DIFFICULTIES`):

| Enemigo | Vida | Contra el combo básico (40 de daño) |
|---|---|---|
| Esqueleto Despojo (invocado) | 8 | 1 golpe |
| Sabueso Autómata (manada) | 12 | 1 golpe / área |
| Portador de Pólvora (explosivo) | 14 | 1–2 golpes |
| Cazador: ballesta / trabuco / vitral / órgano | 18 / 22 / 22 / 28 | 2–3 golpes (órgano, 1 combo) |
| Predicador de Reliquias / Centinela Gárgola / Inquisidor Sombrío | 24 / 26 / 26 | ~1 combo |
| Flagelante de Tormenta / Nigromante del Osario | 28 / 28 | 1 combo |
| Alquimista de la Peste (`area`) | 30 | 1 combo (o 1 golpe trasero a los frascos) |
| Centinela: espada / doble hoja / hacha / maza | 24 / 30 / 34 / 42 | 2–3 golpes la espada; ~1 combo el resto |
| Carcelero de Cadenas | 62 | ~1,5–2 combos |
| Caballero de la Ventisca | 76 | 2+ combos de frente (~1,5 por la espalda) |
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
- **Sinergias tácticas de escuadrón (`shared/features/enemies/Synergies` + `EnemyService/SynergyDirector`):**
  9 combinaciones coordinadas entre parejas de enemigos (anunciadas con un vínculo energético
  diegetico `synergyLink` y un pulso sonoro `enemySynergyLink`, reguladas por enfriamiento global y
  por pareja en `Config.SYNERGY_*`) con contra-jugada clara:
  1. **Desplazamiento y castigo:** *El Gancho Suicida* (`jailer` + `exploder`: arrastra al jugador hacia la mecha del Portador), *La Pinza* (`jailer` + `grabber`: arrastra al Coloso o dispara `rush` si el gancho falla) y *Congelar y Romper* (`frostKnight` + `melee:mace`: levanta el Muro de Carámbanos detrás del jugador mientras la Maza prepara `slam`).
  2. **Encierro y negación de zona:** *Suelo Lava y Láser* (`area` + `ranged:plasma`: los viales sacan de cobertura al jugador justo cuando el Mago carga `beam`), *Asfixia Eléctrica* (`hound` + `contact`: el salto del Sabueso dispara `contactSurge` del Flagelante) y *Fuego Cruzado Vertical* (`ranged:minigun` + `gargoyle`: la ráfaga suprime el suelo mientras la Gárgola lanza `gargoyleDive`).
  3. **Presión mental y sobrecarga de parry:** *Doble Espalda* (`melee:sword` + `inquisitor`: desfasa 0.55 s `phantomStep` e `inquisitorVanish`), *El Trompo Blindado* (`preacher` + `melee:dual`: prioriza escudo + prisa al Doble Hoja y activa su `spin`) y *Muralla de Carne* (`necromancer` + `ranged:rifle`: invoca los esqueletos en línea entre el jugador y el Cazador de Brujas y prepara su disparo pesado).
