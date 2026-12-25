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
- Placa compacta de vida del jugador en la esquina superior izquierda (valor actual / máximo,
  marcas de cuarto y aviso visual al bajar la vida), con los buffs temporales recogidos apilados
  debajo (barra y cuenta atrás en segundos) solo mientras están activos.
- Pastilla de sector/progreso de la sala en la parte superior central: dificultad activa (`FÁCIL` /
  `NORMAL` / `DIFÍCIL` / `ZONA MUERTA`), planta/sala (en Hito 2) y oleada o enemigos restantes (los
  avisos de habilidades enemigas —Coloso, Paso Fantasma y Oh— aparecen como un icono triangular
  amarillo con `!` directamente sobre la cabeza de cada enemigo, sin carteles de texto invasivos).
- Si la run lleva Protocolos, una segunda línea en esa misma pastilla con sus nombres y lo que suman
  (`RETO SEMANAL · Horda · Prisa · +20%`). En móvil, si son más de tres, solo cuántos son.
- Barra de vida del jefe (`UNIT // OH — TITÁN DEL SECTOR`) en la parte inferior central cuando el
  jefe está vivo en la sala (libre de colisiones con el banner superior de `UpgradeChoice` y fuera
  de las zonas táctiles); cuando está visible, las placas urgentes de carga pesada, aturdimiento o
  escape de agarre se apilan justo encima sin solaparse.
- Arco radial de actuadores circulares en la esquina inferior derecha con recarga visible: ataque
  (con anillo de carga del ataque pesado y pulso de escape al estar atrapado), dash, bloqueo/parry
  y las 3 habilidades activas que el jugador ha ganado en la run (`Config.ABILITY_SLOTS`; ver Mejoras
  de run en [systems.md](systems.md)) con emblema, barrido de recarga y cuenta atrás, intercambiables con
  `1`/`2`/`3` (o clic / cruceta en mando) y lanzables con `E` / `Y` / `R1` (o lanzamiento directo
  `U`/`I`/`O` en el esquema *Solo teclado*, o toque directo en móvil), mostrando dinámicamente las
  teclas del esquema activo, además de indicadores discretos para pasivas de movimiento activas
  (doble salto, doble dash).
- En todas las pantallas, cada acción con atajo muestra la tecla, el botón del ratón o el botón del
  mando que se tiene en la mano, y cambia al coger otro. En táctil no se muestra ninguno.
- Quién trajo cada bendición de la run (`Bendición del Filo, de Ana`), bajo la vida del grupo.
- Botón discreto `≡`, el mismo en el Hub (arriba a la derecha), `StartScreen` y `CombatHud` (en la
  esquina, junto al rango de estilo) y en todos los dispositivos, que abre la ventana **AJUSTES**
  (`client/features/controls/ui/ControlsModal.luau`) sin pausar la run. También la abren `T` y el botón
  Select del mando. Tiene tres pestañas; en táctil se abre en la segunda:
  - **CONTROLES:** el jugador elige entre **Movimiento (Clásico)**, **Apuntado con ratón** (con
    opciones de asistencia, dash al cursor y mira en el suelo) y **Solo teclado**, con resumen visual
    de atajos en vivo (los botones del mando si hay uno en uso; en táctil no sale).
  - **AUDIO:** volumen de la música y volumen de los efectos, de 0 a 100 %.
  - **GRÁFICOS:** temblor de cámara, de 0 a 100 %, y cuatro interruptores para que el juego vaya más fluido:
    **sombras del escenario** y **sombras de enemigos** (activas de serie), **zonas de suelo ligeras** (los
    charcos y sellos pierden el halo, el humo, las chispas y la luz, pero no su borde) y **efectos ligeros**
    (menos chispas, humo, escombros y luces, y el fuego del escenario apagado).
  - Los avisos de peligro no cambian nunca. Todo se guarda por jugador y solo cambia en su pantalla.
- **Combate profundo** (`CD-02`–`CD-08`, ver [systems.md](systems.md)):
  - La **letra de Rango de Estilo** propia, grande y con su color, en la esquina superior
    derecha, con una barra de progreso a la siguiente letra y la letra del escuadrón debajo
    (solo con compañeros). Solo se ve durante la run (`CD-04`).
  - Sobre cada élite, una **barra de blindaje** encima de la de vida y un aura del color de su
    afijo (`CD-02`). Los enemigos que se pueden rematar con Golpe de Gracia **brillan** con un
    contorno blanco dorado que late (`CD-07`).
  - Si el jugador tiene la pasiva de Sobrecarga, su **medidor azul** bajo la letra de estilo
    (`SOBRECARGA` y su tecla o botón cuando está lleno, `SOBRECARGA ACTIVA` mientras dura), y en
    táctil un botón `SOB` sobre el arco de acciones que solo aparece con el medidor lleno (`CD-08`).
  - La letra de estilo **se hincha y vuelve** cuando sube (`CD-04`).
  - Sobre cada enemigo que te tiene como objetivo, una **marca roja ▼** que solo ves tú (`CD-03`).
  - El Golpe de Gracia tiene su propio estallido blanco dorado y una sacudida de cámara más fuerte
    que la del parry (`CD-07`); la esquiva perfecta, un anillo azul (`CD-05`).

**El jugador puede:**
- Leer su vida, sus recargas y el avance de la sala de un vistazo sin quitar la vista del centro.
- En móvil, usar los controles táctiles dedicados (ataque, salto, dash y hasta 3 botones de
  habilidad activa) dispuestos en arco en la esquina inferior derecha, sin solaparse entre sí ni
  con el joystick izquierdo.

**En pantalla pequeña (móvil):**
- El texto secundario y los nombres largos de habilidades se ocultan: quedan iconos + número de
  recarga.
- El indicador de sala/oleada se compacta en una pastilla arriba respetando el `inset` superior de
  Roblox (`Layout.inset()`).
- Los botones táctiles de acción ocupan el cuadrante inferior derecho con área de toque amplia y
  dejan libre la parte superior para `UpgradeChoice`.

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
  Nv.2`) y el atajo de selección (**`Q` / `E` / `F`** en PC, clic/toque directo o cruceta/botón en
  mando). Mientras el banner está visible, `Q` / `E` / `F` eligen tarjeta sin activar Dash,
  Habilidad ni Bloqueo (`Shift` y ratón siguen activos para pelear sin cortes).
- Con la ventaja *Visión Amplia* hay una cuarta tarjeta (`G`, o cruceta abajo), y con *Mano del
  Destino* un botón para volver a tirar la oferta (`C`, o pulsar el stick derecho).
- Un indicador de cola (`+N`) junto al banner cuando hay más elecciones pendientes detrás de la
  actual.
- El **marco de cada tarjeta lleva el color de su rareza** (azul Rara, violeta Épica, dorado
  Legendaria; la Común conserva el marco normal) y la etiqueta lleva la rareza delante
  (`ÉPICA · HABILIDAD`; `CD-06`). Las infusiones llevan el color de su familia y la etiqueta
  `INFUSIÓN` o `DÚO`; si la ranura ya tiene una, el texto dice qué reemplaza (`CD-09`).
- Si el jugador elige reemplazar una habilidad activa con los 3 huecos llenos, el banner pasa
  momentáneamente a mostrar los 3 huecos actuales para elegir cuál sustituir (con los mismos
  atajos `Q` / `E` / `F`, clic o toque).

**El jugador puede:**
- Elegir una de las 3 opciones al instante con **`Q` / `E` / `F`** (PC), clic, cruceta/botón
  (mando) o tocando directamente la tarjeta (móvil), mientras sigue corriendo, esquivando y atacando.
- Ignorar el banner temporalmente y seguir peleando: la elección permanece en cola hasta que el
  jugador la resuelva o pase de planta (donde las pendientes se resuelven al azar).

**En pantalla pequeña (móvil):**
- Las 3 tarjetas se mantienen en una sola fila estrecha arriba (bajo el `inset` superior), usando
  icono + título corto + dato numérico, sin párrafos descriptivos.
- Nunca invade la mitad inferior de la pantalla para no estorbar el joystick ni los botones de
  combate.

---

## Aviso de progreso guardado

`client/features/persistence/ui/ProfileNotice.luau`

**En pantalla cuando:** el progreso guardado del jugador tarda en cargar o no se pudo cargar, en el
Lobby y en la Run. Si carga a tiempo, no aparece nada. No recibe clics ni toques.

**Muestra:** una línea en la parte superior central, con una barra de color a la izquierda. Va justo
debajo de las cartas de mejora; en pantalla pequeña ocupa el sitio del título del banner, que queda
tapado mientras dura. Solo en una pantalla tan estrecha que el texto pase a dos líneas puede llegar a
las cartas.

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
- Solo, el **título** del jugador, y los botones **Reintentar run** y **Volver al Lobby**. Los dos actúan al
  instante.

**En grupo** (ver Seguir juntos en [systems.md](systems.md)):
- Una fila por jugador con su nombre, su título y lo que eligió: `ELIGIENDO…`, `LISTO` o `VUELVE AL LOBBY`.
- Los botones son **Otra vez juntos**, con los segundos que quedan, y **Volver al Lobby**, que un segundo
  después de elegirlo dice **Salir ya**.
- Mientras se espera a los que se van, una línea lo dice. Si el viaje al Lobby falla, otra lo dice y el
  jugador vuelve a elegir.

**El jugador puede:**
- Reiniciar la run/planta inmediatamente con un toque o botón de confirmación, sin pasos extra.
- Preparar para la siguiente run una bendición que ya tenga. Comprar, solo en el Lobby. Si ese hueco lo llena
  otro, una línea le dice que su carga no se gasta.

**En pantalla pequeña (móvil):**
- Panel centrado compacto con el resumen, las Cenizas y el botón **Reintentar** grande en la parte
  inferior del panel. El resumen y las Cenizas van en dos columnas si el ancho alcanza; si no, uno
  debajo del otro. Si no cabe todo, se quita el subtítulo y se desplaza el centro; las filas del grupo y
  los botones siguen a la vista.

---

## StartScreen (antes `ClassSelect`)

`client/features/run/ui/StartScreen.luau`

**En pantalla cuando:** el jugador acaba de entrar y la run todavía está en `preparing`. Mientras
está abierta, los enemigos esperan.

**Muestra:**
- Selector de dificultad (`Fácil`, `Normal`, `Difícil` y `Zona Muerta`) con el resumen de
  multiplicadores activos (`Cantidad`, `Daño`, `Velocidad`, `Vida`) sincronizado por servidor
  (`ChooseDifficulty` -> `World.Difficulty`).
- Resumen del kit base compartido (Pilar 1: espada base, 100 HP, 3 huecos de habilidades que se
  arman con tarjetas 1-de-3 durante la run) y botón principal **INICIAR RUN**.

**El jugador puede:**
- Elegir la dificultad y pulsar **INICIAR RUN** con clic, toque o mando para arrancar la Sala 1 y
  recibir al instante su oferta inicial 1-de-3 sin pausar.

---

## Pantallas de hitos posteriores

- **Hub y Lista de jugadores** (`client/features/party/ui/HubPartyUi/`): se hizo en el hito de
  **Grupos** (`HS-26`). Las reglas están en Hub y Grupos de [systems.md](systems.md); cómo está
  hecha, en [docs/hub-and-party.md](../../docs/hub-and-party.md).
- **Cartel de revivir del grupo** (`client/features/revive/ui/WipeReviveModal.luau`): muestra la
  cuenta atrás de `Config.WIPE_REVIVE_SECONDS`, el botón **RENDIRSE** y, encima, el de revivir: con el
  precio leído de Roblox o, si el jugador tiene un revivir guardado, ese, gratis. Sin ninguno de los dos no
  hay botón. Mientras alguien paga, todos leen **ALGUIEN ESTÁ PAGANDO…** y la cuenta atrás se detiene; quien
  paga no puede rendirse, y si ya lo había hecho su voto se retira. Si un compañero tiene un revivir guardado
  y el jugador no, una línea lo dice: **{nombre} TIENE UN REVIVIR GUARDADO**; el botón de pagar sigue ahí. Cómo está hecho: [docs/revive.md](../../docs/revive.md).
- **Árbol de progresión permanente** (`client/features/progression/ui/`, `RP-08`): se abre en el
  puesto de la pared este del Lobby ([unlocks.md](unlocks.md)). Una ventana con cuatro pestañas,
  **Árbol**, **Habilidades**, **Ventajas** y **Hazañas**, y el saldo de Cenizas siempre a la vista. El árbol
  muestra **una rama a la vez**, con un selector de las 6: 42 nodos juntos no se leen en un
  teléfono. El aspecto de cada nodo está en
  [docs/ui-design-system.md](../../docs/ui-design-system.md#tree-node).
  Tocar algo solo lo elige: se compra con el botón, que lleva el precio o dice por qué no se puede.
  **Hazañas** (`RP-32`) es una lista a todo lo ancho, sin nada que comprar: cada una con su nombre, lo que
  pide, sus Cenizas, si está cumplida y si da insignia. Las de 25 rescates y 3 runs llevan una barra con la
  cuenta.
- **Bendiciones** (`RP-38`): en el panel de grupo del ascensor, el botón **BENDICIONES** y, en móvil, la
  tercera pestaña. Muestra las cargas que
  tiene el jugador, los dos huecos del grupo y quién llenó cada uno, el tiempo que queda del impulso y
  los productos con su precio. Las reglas están en Robux, en [progression.md](progression.md).
- **Protocolos** (`RP-33`): los elige el líder, o quien juega solo, en el panel de grupo: el botón
  **PROTOCOLOS** junto a la dificultad y, en móvil, una pestaña propia. Hay seis interruptores con su
  nombre, su efecto y las Cenizas que suman, el total, y el Reto semanal como un solo botón con sus dos
  nombres y si el premio de la semana sigue por ganar. Los demás miembros ven lo mismo sin poder
  tocarlo. Bloqueados, dicen `COMPLETA UNA RUN PARA DESBLOQUEAR`, o a quién le falta la primera victoria
  si es un grupo; si el progreso de alguien todavía carga o no se pudo cargar, dicen eso y de quién es. Si
  alguno se apaga solo (entra alguien sin desbloquearlos, cambia la dificultad o empieza otra semana), un
  aviso lo dice una vez, a todo el grupo. Si la run tiene que empezar sin alguno, otro aviso dice por qué. Mientras carga un perfil están apagados sin aviso.
