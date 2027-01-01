# Pantallas

Status: agreed

Este documento cubre en detalle las pantallas del corto plazo (**Corte jugable** y **Hito 2: Una
planta**). Las pantallas de hitos posteriores (Hub, Lista de jugadores, Árbol de progresión y
Revivir del grupo) se diseñarán cuando arranque su hito.

## Dirección visual: Reliquia Gótica

Toda la interfaz sigue un mismo sistema visual **Gótico de Fantasía Oscura** (**Reliquia Gótica**,
inspirado en *Diablo* y *Darkest Dungeon*, especificado en detalle en
[docs/ui-design-system.md](../../docs/ui-design-system.md)):

- **Forma = función:** los paneles del Hub, el indicador superior de cámara y las tarjetas de mejora
  usan piedra obsidiana/pizarra oscura (`#0d0d0f` / `#161419`), marcos de hierro forjado espinoso,
  bronce antiguo (`#8c6239`), oro viejo (`#c5a059`), sellos de cera roja (`#800c0c`), brillos de
  brasa/fuego y tipografía con serifas dramáticas; los controles de combate usan medallones
  circulares de hierro forjado con anillos semánticos luminosos y el puntero de escritorio muestra
  una daga medieval forjada proceduralmente.
- **Sin colisiones entre zonas:** la parte superior central queda reservada a la moldura de
  cámara/sector y al banner de mejoras 1-de-3; la barra de vida del jefe se ancla en la parte
  inferior central para no chocar nunca con elecciones pendientes ni con los controles táctiles
  laterales.

**En móvil, una hoja abierta quita los controles.** Mientras una tienda, un cartel de decisión o una
ceremonia ocupan la pantalla del móvil, el joystick y el botón de salto de Roblox se esconden, y vuelven al
cerrarla. En tablet la ventana queda por encima de ellos y se puede seguir andando.

## Idiomas

Todas las pantallas existen en español y en inglés ([technical.md](technical.md#idiomas)). Los
textos de este documento son los del español, que es el idioma de origen.

- El inglés es corto y natural, de una longitud cercana a la del español: las cajas, los saltos de
  línea y el ancho de los botones son los mismos en los dos.
- Toda pantalla tiene que leerse completa en los dos idiomas a 667×375, sin cortar ninguna etiqueta.
- Incluye la cortina de carga, los avisos del mundo 3D y los carteles de interacción del Lobby.

---

## CombatHud

`client/features/combat/ui/`

**En pantalla cuando:** el jugador está dentro de una sala o run activa.

**Muestra:**
- Placa compacta de vida del jugador en la esquina superior izquierda (valor actual / máximo dentro de la
  barra, una marca en el primer cuarto y otra en el tercero, cambio de color al bajar la vida y, por un instante, el tramo que se acaba de
  perder). Debajo, una sola placa con el escuadrón: nombre, vida o estado y barra de cada compañero (azul
  aliado mientras está sano).
- Los buffs y debuffs temporales, en una fila bajo la vida y solo mientras duran: el emblema de cada uno, sus
  segundos y un borde que se vacía. No llevan nombre. Los debuffs van primero y llevan un rombo rojo en la esquina.
- En un móvil en horizontal esa columna deja libre el joystick: si no cabe todo, dejan de salir primero quién
  trajo las bendiciones y después las pasivas. La vida, el escuadrón y los buffs salen siempre, así que en los
  móviles más bajos, con el escuadrón completo y dos filas de buffs, la última entra un poco en su zona.
- Pastilla de sector/progreso de la sala en la parte superior central: dificultad activa (`FÁCIL` /
  `NORMAL` / `DIFÍCIL` / `ZONA MUERTA`), planta/sala (en Hito 2) y oleada o enemigos restantes (los
  avisos de habilidades enemigas —Coloso, Paso Fantasma y Oh— aparecen como un `!`
  naranja en un círculo, directamente sobre la cabeza de cada enemigo, sin carteles de texto invasivos).
- Si la run lleva Protocolos, una segunda línea en esa misma pastilla con sus nombres y lo que suman
  (`RETO SEMANAL · Horda · Prisa · +20%`). En móvil, si son más de tres (o más de dos en el Reto Semanal), solo cuántos son; en vertical, si hay más de uno, y
  sin `RETO SEMANAL`.
- Barra de vida del jefe, con su nombre encima y su vida en números dentro, en la parte inferior central cuando el
  jefe está vivo en la sala (libre de colisiones con el banner superior de `UpgradeChoice` y fuera
  de las zonas táctiles); cuando está visible, las placas urgentes de carga pesada, aturdimiento o
  escape de agarre se apilan justo encima sin solaparse.
- Arco radial de actuadores circulares en la esquina inferior derecha con recarga visible, cada uno con su
  emblema y sin palabras ni abreviaturas: ataque
  (con anillo de carga del ataque pesado y pulso de escape al estar atrapado), dash, bloqueo/parry
  y las 3 habilidades activas que el jugador ha ganado en la run (`Config.ABILITY_SLOTS`; ver Mejoras
  de run en [systems.md](systems.md)) con barrido de recarga, cuenta atrás y su nivel en puntos (no en móvil), cada una con su tecla de
  lanzamiento directo (`Q`/`E`/`R` con ratón, `U`/`I`/`O` en *Solo teclado*, toque directo en
  móvil; en mando se elige con la cruceta y se lanza con `Y` / `R1`, y solo ahí se resalta la
  elegida, con un aro claro y un rombo debajo), mostrando dinámicamente las teclas del esquema activo, además de indicadores discretos para pasivas de movimiento activas
  (doble salto, doble dash).
- En todas las pantallas, cada acción con atajo muestra la tecla, el botón del ratón o el botón del
  mando que se tiene en la mano, y cambia al coger otro. En táctil no se muestra ninguno.
- Quién trajo cada bendición de la run (`Bendición del Filo, de Ana`), bajo la vida del grupo.
- Botón discreto `≡`, el mismo en el Hub (arriba a la derecha), `StartScreen` y `CombatHud` (en la
  esquina, junto al rango de estilo) y en todos los dispositivos, que abre la ventana **AJUSTES**
  (`client/features/controls/ui/ControlsModal.luau`) sin pausar la run. También la abren `T` y el botón
  Select del mando. Tiene tres pestañas; en táctil se abre en la segunda:
  - **CONTROLES:** el jugador elige entre **Movimiento (Clásico)**, **Apuntado con ratón** (con
    opciones de asistencia, dash al cursor y mira en el suelo) y **Solo teclado**, cada uno con una línea que dice
    cómo se apunta, y debajo los atajos en vivo (los botones del mando si hay uno en uso; en táctil no salen). Con
    mando o en táctil avisa de que el esquema es para teclado y ratón.
  - **AUDIO:** volumen de la música y volumen de los efectos, de 0 a 100 %.
  - **GRÁFICOS:** temblor de cámara, de 0 a 100 %, y cuatro interruptores para que el juego vaya más fluido:
    **sombras del escenario** y **sombras de enemigos** (activas de serie), **zonas de suelo ligeras** (los
    charcos y sellos pierden el halo, el humo, las chispas y la luz, pero no su borde) y **efectos ligeros**
    (menos chispas, humo, escombros y luces, y el fuego del escenario apagado).
  - Durante la run nunca tapa la vida del jugador ni, en táctil, el joystick y el salto, que se siguen usando con
    la ventana abierta. Se cierra sola cuando empieza la oferta de revivir al escuadrón.
  - Los avisos de peligro no cambian nunca. Todo se guarda por jugador y solo cambia en su pantalla.
- **Combate profundo** (`CD-02`–`CD-08`, ver [systems.md](systems.md)):
  - La **letra de Rango de Estilo** propia, grande y con su color, en la esquina superior
    derecha, con una barra de progreso a la siguiente letra y la letra del escuadrón debajo
    (solo con compañeros). Solo se ve durante la run (`CD-04`).
  - Sobre cada élite, una **barra de blindaje** encima de la de vida y un aura del color de su
    afijo (`CD-02`). Los enemigos que se pueden rematar con Golpe de Gracia **brillan** con un
    contorno blanco dorado que late (`CD-07`).
  - El hueco de la Sobrecarga muestra su **medidor** donde los demás muestran la recarga: se llena
    con el medidor, sin atenuarse, y cuenta atrás la transformación mientras dura
    (`CD-08`).
  - La letra de estilo **se hincha y vuelve** cuando sube (`CD-04`).
  - Sobre cada enemigo que te tiene como objetivo, una **marca roja ▼** que solo ves tú (`CD-03`).
  - El Golpe de Gracia tiene su propio estallido blanco dorado y una sacudida de cámara más fuerte
    que la del parry (`CD-07`); la esquiva perfecta, un anillo azul (`CD-05`).

**El jugador puede:**
- Leer su vida, sus recargas y el avance de la sala de un vistazo sin quitar la vista del centro.
- En móvil, usar los controles táctiles dedicados (ataque, salto, dash y hasta 3 botones de
  habilidad activa) dispuestos en arco en la esquina inferior derecha (de `64` unidades, y `80` el ataque), sin solaparse entre sí ni
  con el joystick izquierdo.

**En pantalla pequeña (móvil):**
- El texto secundario y los nombres largos de habilidades se ocultan: quedan iconos + número de
  recarga.
- El indicador de sala/oleada se compacta en una pastilla arriba respetando el `inset` superior de
  Roblox (`Layout.inset()`).
- Los botones táctiles de acción ocupan el cuadrante inferior derecho con área de toque amplia y
  dejan libre la parte superior para `UpgradeChoice`. Con un diálogo encima (la oferta de revivir, el final de la
  run) se esconden, igual que el joystick y el salto.

---

## HurtOverlay

`client/features/combat/ui/HurtOverlay.luau`

**En pantalla cuando:** el jugador recibe daño, durante `Config.HURT_SECONDS` (`0,9 s`).

**Muestra:**
- Los **bordes de la pantalla en rojo**, más fuertes en el lado del que vino el golpe y cuanta más vida
  quitó. Un daño sin origen conocido enciende los cuatro.
- Un **arco rojo alrededor del personaje** que apunta a quien golpeó, o al centro de la explosión o del
  charco. Hasta 3 a la vez (`Config.HURT_MARKS`).

Solo lo ve quien recibe el daño, queda por debajo del HUD y *Efectos ligeros* no lo cambia. No hay números
de daño: se aprende jugando ([pillars.md](pillars.md)).

---

## UpgradeChoice

`client/features/upgrades/ui/`

**En pantalla cuando:** el jugador tiene al menos una elección de 1 de 3 pendiente (al iniciar la
run o al limpiar una sala). Nunca pausa el juego ni bloquea el movimiento ni los ataques.

**Muestra:**
- Un **banner compacto en la parte superior** con 3 tarjetas cortas en horizontal: cada tarjeta
  muestra icono, nombre corto, efecto en pocas palabras (ej. `+20% daño`, `Doble dash`, `Torbellino
  Nv.2`) y el atajo de selección (**`1` / `2` / `3`** en PC, clic/toque directo o cruceta/botón en
  mando). La fila de números no es de nada más, así que con el banner visible se sigue peleando
  con todas las teclas, habilidades incluidas.
- Con la ventaja *Visión Amplia* hay una cuarta tarjeta (`4`, o cruceta abajo), y con *Mano del
  Destino* un botón para volver a tirar la oferta (`C`, o pulsar el stick derecho).
- Un indicador de cola (`+N`) junto al banner cuando hay más elecciones pendientes detrás de la
  actual.
- El **marco de cada tarjeta lleva el color de su rareza** (azul Rara, violeta Épica, dorado
  Legendaria; la Común conserva el marco normal) y la etiqueta lleva la rareza delante
  (`ÉPICA · HABILIDAD`; `CD-06`); con Legendaria no cabe el tipo y va sola. Una habilidad que entraría en lugar
  de otra dice `REEMPLAZAR`. Las infusiones llevan el color de su familia, un **marco doble** que ninguna rareza
  tiene (en un Dúo, la línea interior es de la segunda familia) y la etiqueta `INFUSIÓN` o `DÚO`; si la ranura ya
  tiene una, el texto dice qué reemplaza (`CD-09`).
- Si el jugador elige reemplazar una habilidad activa con los 3 huecos llenos, el banner pasa
  momentáneamente a mostrar los 3 huecos actuales para elegir cuál sustituir (con los mismos
  atajos `1` / `2` / `3`, clic o toque). Se vuelve a la oferta con el botón **Volver**, `Retroceso`, o `B` o
  cruceta abajo en mando.

**El jugador puede:**
- Elegir una de las 3 opciones al instante con **`1` / `2` / `3`** (PC), clic, cruceta/botón
  (mando) o tocando directamente la tarjeta (móvil), mientras sigue corriendo, esquivando y atacando.
- Ignorar el banner temporalmente y seguir peleando: la elección permanece en cola hasta que el
  jugador la resuelva o pase de planta (donde las pendientes se resuelven al azar).

**En pantalla pequeña (móvil):**
- Las tarjetas se mantienen en una sola fila arriba (bajo el `inset` superior), a la derecha de la vida y sin
  tapar ningún botón de combate, usando icono + título corto + dato numérico, sin párrafos descriptivos. Con el
  móvil en vertical van una debajo de otra, y cuatro van de dos en dos.
- Cuatro tarjetas van sin icono, y la etiqueta dice una sola cosa: `REEMPLAZAR`, o la rareza, o el nivel o el
  tipo. Una infusión que reemplaza a otra lo dice ahí, sin nombrar la que se pierde.
- Volver a tirar y volver son iconos, junto a la placa del sector; en el primero se lee cuántas tiradas quedan.
- Nunca invade la mitad inferior de la pantalla para no estorbar el joystick ni los botones de
  combate.

---

## Aviso de progreso guardado

`client/features/persistence/ui/ProfileNotice.luau`

**En pantalla cuando:** el progreso guardado del jugador tarda en cargar o no se pudo cargar, en el
Lobby y en la Run. Si carga a tiempo, no aparece nada. No recibe clics ni toques.

**Muestra:** una línea en la parte superior central, con una barra de color a la izquierda. Va justo
debajo de la placa del sector o, si hay cartas de mejora por elegir, debajo de ellas; con el móvil en
horizontal, donde ahí no cabe, sube a la franja de los botones de Roblox. Con el móvil en vertical queda a la
derecha de la vida. Nunca tapa una carta, la vida ni la placa del sector. Sobre un diálogo, el inicio o el resultado va
arriba, sin tapar el título ni el botón de cerrar. Espera mientras está abierta la oferta de revivir al
equipo, y los ajustes quedan por encima.

- Si la carga lleva más de 4 s: `Cargando tu progreso…` (barra azul), hasta que termine.
- Si no se pudo cargar: `No pudimos cargar tu progreso. Lo que ganes en esta sesión no se
  guardará.` (barra naranja) durante 10 s. Reaparecer no lo repite.

---

## RunResult

`client/features/run/ui/`

**En pantalla cuando:** el grupo vence a OhMyGon (victoria) o cae entero y nadie lo revive (derrota).

**Muestra:**
- Estado claro (**Planta completada** o **Derrota**).
- Resumen breve de la run: salas superadas, tiempo y enemigos derrotados.
- La **nota de estilo** del jugador: letra media y mejor letra alcanzada (`CD-04`).
- Quién trajo cada bendición de la run: `Bendición del Filo, de Ana`.
- Las **Cenizas** ganadas, desglosadas en enemigos, salas, plantas y jefes, con el total y el saldo
  nuevo. Lo que sumaron los Protocolos, la Bendición de la Fortuna y el impulso, y el premio del Reto
  semanal, tienen su línea solo si los hubo. Si la partida no se pudo guardar, una sola línea lo
  dice en su lugar: `Esta partida no se pudo guardar: no suma Cenizas.`
- Solo, el **título** del jugador, y los botones **Reintentar run** (también con `Enter`) y **Ir al Lobby**. Los
  dos actúan al instante.

**En grupo** (ver Seguir juntos en [systems.md](systems.md)):
- Una fila por jugador con su nombre, su título y lo que eligió: `ELIGIENDO…`, `LISTO` o `AL LOBBY`.
- Los botones son **Otra vez**, con los segundos que quedan, y **Ir al Lobby**, que un segundo después de
  elegirlo dice **Salir ya**. `Enter` no vota: podría retirar sin querer un «ir al Lobby» ya dado.
- Mientras se espera a los que se van, una línea lo dice. Si el viaje al Lobby falla, otra lo dice y el
  jugador vuelve a elegir.

**El jugador puede:**
- Reiniciar la run/planta inmediatamente con un toque o botón de confirmación, sin pasos extra.
- Preparar para la siguiente run una bendición que ya tenga. Comprar, solo en el Lobby. Si ese hueco lo llena
  otro, una línea le dice que su carga no se gasta.

**En pantalla pequeña (móvil):**
- Ocupa la pantalla, con los dos botones apilados abajo y **Reintentar** el último. Sin la planta sobre el
  titular ni el subtítulo. Solo, el resumen y las Cenizas van en dos columnas; en grupo van uno debajo del
  otro, con el escuadrón al lado en una línea por jugador. Con el móvil en vertical, todo en una columna.
- Si no cabe todo, se desplazan el resumen y las Cenizas, con las **Cenizas ganadas** fijas debajo; el
  escuadrón, las bendiciones y los botones siguen a la vista. Solo en los móviles más bajos las bendiciones
  se desplazan también.

---

## StartScreen (antes `ClassSelect`)

`client/features/run/ui/StartScreen.luau`

**En pantalla cuando:** el jugador acaba de entrar y la run todavía está en `preparing`. Mientras
está abierta, los enemigos esperan.

**Muestra:**
- Selector de dificultad (`Fácil`, `Normal`, `Difícil` y `Zona Muerta`) con una
  frase y los cuatro multiplicadores en grande y del color de la dificultad (`Enemigos`, `Daño`, `Velocidad`, `Vida`), sincronizados por servidor
  (`ChooseDifficulty` -> `World.Difficulty`).
- Resumen del kit base compartido (Pilar 1: espada base, 100 HP, 3 huecos de habilidades que se
  arman con tarjetas 1-de-3 durante la run) y botón principal **Iniciar run**.
- El botón `≡` arriba a la derecha. En un móvil en horizontal faltan los títulos de sección y los consejos.

**El jugador puede:**
- Elegir la dificultad con clic, toque, las flechas o la cruceta a los lados, y pulsar **Iniciar run** con
  clic, toque, `Enter`, `J` o mando para arrancar la Sala 1 y
  recibir al instante su oferta inicial 1-de-3 sin pausar.

---

## Pantallas de hitos posteriores

- **Hub y Lista de jugadores** (`client/features/party/ui/HubPartyUi/`): se hizo en el hito de
  **Grupos** (`HS-26`). Una ventana con cuatro pestañas: **Escuadrón** (los miembros, la dificultad y si el
  grupo es abierto), **Agentes** (quién está en el Lobby), **Protocolos** y **Bendiciones**. Tocar a alguien
  solo lo elige; expulsar, unirse e invitar son botones, y si no se puede, se lee por qué. Expulsar, salir
  del grupo y unirse a otro estando en uno piden confirmación. Con la ventana abierta, las invitaciones y los
  avisos se leen dentro de ella; con otra estación abierta (mercader, armería, desbloqueos), encima de ella.
  Comprar con Robux nunca se hace con Enter.
  Las reglas están en Hub y Grupos de [systems.md](systems.md); cómo está hecha, en
  [docs/hub-and-party.md](../../docs/hub-and-party.md).
- **Cartel de revivir del grupo** (`client/features/revive/ui/WipeReviveModal.luau`): muestra la
  cuenta atrás de `Config.WIPE_REVIVE_SECONDS`, el botón **Rendirse** y, debajo, el de revivir, que es el principal: con el
  precio leído de Roblox o, si el jugador tiene un revivir guardado, ese, gratis. Sin ninguno de los dos no
  hay botón. Mientras alguien paga, todos leen que alguien está pagando y la cuenta atrás se detiene; quien
  paga no puede rendirse, y si ya lo había hecho su voto se retira. Si la compra no se completa, se lee.
  **Rendirse** pregunta antes, con la cuenta atrás a la vista, y dice si la run termina ya (solo, o si es el
  último voto que falta) o cuántos se han rendido. Con teclado se revive con `V`, que se lee en el botón: usa el
  guardado o abre la ventana de compra de Roblox. Enter nunca compra ni se rinde, y el foco del mando nunca
  empieza en un precio. Si un compañero tiene un revivir guardado
  y el jugador no, una línea lo dice: **{nombre} tiene un revivir guardado**; el botón de pagar sigue ahí. Cómo está hecho: [docs/revive.md](../../docs/revive.md).
- **Armería** (`client/features/weapons/ui/`): se abre en el armero del Lobby, cuando no está cerrado
  ([systems.md](systems.md)). Una lista de armas con su daño y, al lado, el detalle de la elegida; en móvil,
  primero la lista y luego el detalle. Tocar un arma solo la elige: se forja o se equipa con el botón, que
  lleva el precio o dice por qué no se puede. Forjar un arma también la equipa. Lo que hizo la última
  pulsación se lee junto al botón. De un arma que ya tiene, el detalle solo dice cómo golpea; ni el precio
  ni el saldo. En móvil, al volver a la lista el foco del mando sigue en el arma de la que se venía.
- **Árbol de progresión permanente** (`client/features/progression/ui/`, `RP-08`): se abre en el
  puesto de la pared este del Lobby ([unlocks.md](unlocks.md)). Una ventana con cuatro pestañas,
  **Árbol**, **Habilidades**, **Ventajas** y **Hazañas**, y el saldo de Cenizas siempre a la vista. El árbol
  muestra **una rama a la vez**, con un selector de las 6: 42 nodos juntos no se leen en un
  teléfono. El aspecto de cada nodo está en
  [docs/ui-design-system.md](../../docs/ui-design-system.md#tree-node).
  Debajo de cada nodo se lee su nombre y una marca: un visto si ya es del jugador, un candado si está
  bloqueado, o su precio. Cada rama dice cuántos nodos tiene el jugador. En un
  móvil apaisado las ramas son una lista a la izquierda del árbol; en el resto, botones encima.
  Tocar algo solo lo elige: se compra con el botón, que lleva el precio o dice por qué no se puede, y al
  comprar se confirma junto al botón. En móvil, primero se ve la rama o la lista y luego el detalle de lo
  elegido; al volver, la lista sigue donde estaba.
  **Hazañas** (`RP-32`) son tarjetas a todo lo ancho, sin nada que comprar: cada una con su nombre, lo que
  pide, sus Cenizas, si está cumplida y si da insignia. Las de 25 rescates y 3 runs llevan una barra con la
  cuenta.
- **Bendiciones** (`RP-38`): la cuarta pestaña del panel de grupo del ascensor, mientras haya algo en
  ella. Una lista de los productos con su precio y las cargas que tiene el jugador y, al lado, lo que hace el
  elegido, el tiempo que queda del impulso y quién llena cada uno de los dos huecos del grupo; en móvil,
  primero la lista y luego el detalle. Tocar un producto solo lo elige: se compra y se prepara con los
  botones. Las reglas están en Robux, en [progression.md](progression.md).
- **Protocolos** (`RP-33`): los elige el líder, o quien juega solo, en la tercera pestaña del
  panel de grupo. Hay seis casillas con su nombre, su efecto y las Cenizas que suman, el total, y el Reto semanal como una sola casilla con sus dos
  nombres y si el premio de la semana sigue por ganar. Los demás miembros ven lo mismo sin poder
  tocarlo. Bloqueados, dicen `Completa una run para desbloquear`, o a quién le falta la primera victoria
  si es un grupo; si el progreso de alguien todavía carga o no se pudo cargar, dicen eso y de quién es. Si
  alguno se apaga solo (entra alguien sin desbloquearlos, cambia la dificultad o empieza otra semana), un
  aviso lo dice una vez, a todo el grupo. Si la run tiene que empezar sin alguno, otro aviso dice por qué. Mientras carga un perfil están apagados sin aviso.
