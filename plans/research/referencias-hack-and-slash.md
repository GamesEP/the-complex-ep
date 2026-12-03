# Referencias de diseño: Devil May Cry, Hades y otros hack & slash

Status: adoptado en parte (2026-12-03). Entraron al GDD (`plans/gdd/systems.md`) y al roadmap
(`CD-01`–`CD-09`): todo el bloque P1, Golpe de Gracia, Sobrecarga (como tarjeta, no como kit
básico) e Infusiones con Dúos personales. Puertas y salas especiales y Protocolos de Contención
siguen como propuesta. Donde este documento y el GDD difieran, manda el GDD.

Fecha: 2026-12-03 · Base: `develop` en `a69eb4c`

Este documento analiza qué mecánicas de los hack & slash de referencia encajan en *The Complex* y
cuáles no, siempre medidas contra los tres pilares ([pillars.md](../gdd/pillars.md)):

1. **Todos empiezan iguales**, la build nace en la run.
2. **Acción cooperativa legible** en PC, móvil y consola.
3. **Aprender peleando**, sin tutoriales de texto.

Y contra dos restricciones que no salen de los pilares pero mandan igual:

- **El juego nunca se pausa** (ni para elegir mejoras), y en cooperativo **no se puede ralentizar
  el tiempo para todos**: cualquier "tiempo bala" tiene que ser local (al enemigo o al jugador).
- **El servidor es la autoridad**: toda mecánica de timing fino (esquiva perfecta, parry, cancelaciones)
  tiene que tolerar la latencia de Roblox (80–200 ms en móvil).

---

## 1. Resumen: las 10 ideas que más rinden

Ordenadas por impacto sobre el juego dividido por coste de implementación.

| # | Idea | Viene de | Prioridad | Coste |
|---|---|---|---|---|
| 1 | **Rango de Estilo cooperativo** (D → SSS) que premia variedad y castiga recibir golpes | DMC | P1 | Medio |
| 2 | **Élites con Blindaje** (barra que bloquea el hitstun hasta romperla) | Hades, DMC, Diablo | P1 | Bajo |
| 3 | **Esquiva perfecta** con "Tiempo de Bruja" local sobre el enemigo esquivado | Bayonetta | P1 | Medio |
| 4 | **Dodge offset**: el combo no se reinicia al hacer Dash | Bayonetta, GoW | P1 | Bajo |
| 5 | **Rarezas** en las tarjetas 1-de-3 (Común / Raro / Épico / Legendario) | Hades | P1 | Bajo |
| 6 | **Infusiones elementales** sobre Ataque / Dash / Pesado / Parry y **Dúos** entre ellas | Hades (bendiciones y Dúos) | P2 | Alto |
| 7 | **Puertas con recompensa visible** y voto del grupo por posición | Hades | P2 | Medio |
| 8 | **Medidor de Sobrecarga** (Devil Trigger) que se llena con estilo | DMC, GoW | P2 | Medio |
| 9 | **Golpe de Gracia** sobre enemigos aturdidos al máximo, que suelta curación | Ninja Gaiden, Sifu | P2 | Bajo |
| 10 | **Protocolos de Contención** (calor opcional que multiplica la moneda permanente) | Hades (Pacto del Castigo) | P3 (Fase 3) | Medio |

Lo que **no** conviene copiar está en la sección 5.

---

## 2. Lo que The Complex ya tiene (para no proponerlo dos veces)

El combate ya toma mucho de DMC. Revisando `plans/gdd/systems.md`, `Config/Combat`,
`Config/Upgrades` y `server/features/enemies/`:

| Ya implementado | Equivalente en la referencia |
|---|---|
| Bloqueo suave de objetivo, impulso con frenado en el punto dulce, hitbox activa persistente | Lock-on y "magnetismo" de DMC |
| Hitstun acumulativo + ralentización progresiva (daze) | Hitstun / stagger de DMC |
| Hitstop al conectar, cancelación de recuperación con Dash o Bloqueo | Cancelaciones de DMC y Bayonetta |
| Parry con ventana de 0,25 s que aturde y **refleja proyectiles** | Royal Guard (DMC), Parry de Sekiro |
| Dash con i-frames (0,26 s) y Doble Dash | Dash de Hades |
| Ataque pesado cargado de 0,8 s | Ataques cargados de DMC / Hades |
| 1-de-3 **sin pausa**, con cola sin tope por planta | Bendiciones de Hades (pero Hades pausa; nosotros no, y es mejor para cooperativo) |
| 9 habilidades activas + mejoras de nivel (máx. 4) + 8 stats + 4 pasivas de movimiento | Bendiciones y Martillo de Dédalo (Hades) |
| Jefes enseñados por partes (Oh → My → Gon → OhMyGon) | Lección de enseñanza de jefes de Hades (Furias) |
| Puntos débiles en enemigos (relicario, frascos), 9 sinergias de combo entre enemigos | Enemigos con armadura y élites de Hades |
| Drops temporales (curación, daño, velocidad, defensa) | Orbes rojos/verdes de DMC |

**Conclusión:** la base de movimiento y golpe ya está en nivel "DMC ligero". Lo que falta es lo que
hace que el jugador **quiera jugar mejor** (puntuación de estilo, esquiva perfecta) y lo que hace
que **dos runs se sientan distintas** (bendiciones con identidad, rarezas, salas especiales). Ahí
están las propuestas.

---

## 3. Análisis por juego

### 3.1 Devil May Cry 5

**Qué hace bien**

- **Rango de Estilo** (D, C, B, A, S, SS, SSS): una letra con barra que sube al pegar y **no sube
  si repites la misma secuencia**. Recibir un golpe baja uno o dos rangos; esquivar ataques lo
  mantiene. El rango al final de la misión decide la nota. Es un **tutorial invisible**: sin una
  línea de texto, el jugador aprende que la variedad y no recibir daño es lo correcto.
- **Enemy Step y Jump Cancel**: saltar sobre un enemigo reinicia el salto y cancela la recuperación
  del ataque aéreo. El timing depende de cada golpe. Es técnica de jugador experto y se compra con
  orbes.
- **Estilos de Dante** (Trickster, Swordmaster, Gunslinger, Royal Guard) que se cambian en pleno
  combate. Royal Guard es el más difícil: con timing perfecto anula todo el daño y devuelve el golpe.
- **Devil Trigger**: medidor que se llena pegando; al activarlo el personaje se transforma (más
  daño, más velocidad, regenera vida) durante unos segundos.
- **Telegrafías auditivas**: los jefes avisan con voz ("¡Quieto!" de Vergil) antes de los ataques
  que se pueden parrear.

**Qué tomar**

- **Rango de Estilo** → propuesta 4.1. Encaja perfecto con "alta velocidad" y "aprender peleando".
- **Devil Trigger** → propuesta 4.8 (Sobrecarga), alimentado por el estilo.
- **Telegrafía con sonido** para los ataques parreables: ya tenemos SFX de *windup* por enemigo; la
  regla sería que **todo ataque que se puede parrear tenga un sonido de aviso propio y
  consistente** (un "ding" metálico gótico), distinto del de los ataques que hay que esquivar. Es
  barato y ayuda mucho en móvil, donde la pantalla es pequeña.

**Qué no tomar**: cambiar estilos con 4 botones extra y los comandos direccionales (atrás+adelante+
ataque). Rompen el pilar 2: no caben en un móvil.

### 3.2 Bayonetta (y Platinum en general)

**Qué hace bien**

- **Witch Time**: una esquiva en el último instante ralentiza el mundo unos segundos. En Bayonetta 3
  la duración depende de lo justa que fue la esquiva y del enemigo esquivado.
- **Dodge offset**: si mantienes el botón de ataque durante la esquiva, el combo **continúa** donde
  iba en vez de reiniciarse. El análisis de diseño más citado dice que esa libertad es lo que
  permitió hacer **enemigos mucho más agresivos** que en otros juegos del género. God of War (2018)
  copió la idea.

**Qué tomar**

- **Esquiva perfecta** → propuesta 4.3, pero el tiempo bala **no puede ser global** en cooperativo.
  Versión adaptada: el *enemigo esquivado* (y los que estén a pocos studs) queda ralentizado; el
  jugador recupera la carga del Dash.
- **Dodge offset** → propuesta 4.4. Es casi gratis: guardar el índice del combo durante el Dash.

### 3.3 Hades (y Hades II)

**Qué hace bien**

- **Bendiciones por ranura**: cada dios ofrece mejoras que ocupan una ranura concreta (Ataque,
  Especial, Lanzamiento, Dash, Llamada). Con eso cada dios tiene **identidad** (Zeus = rayos en
  cadena, Poseidón = empuje, Afrodita = Débil) y cada ranura cambia de comportamiento, no solo de
  números.
- **Dúos**: solo aparecen si tienes bendiciones de **dos dioses concretos**, y modifican esas
  bendiciones. Son la recompensa por comprometerse con una combinación.
- **Rarezas** (Común, Raro, Épico, Heroico, Legendario) con marco de color: el jugador sabe de un
  vistazo qué carta vale más.
- **Puertas con símbolo de recompensa**: antes de entrar a la sala ves qué te dará (bendición,
  martillo, vida, oro, llaves). Un laurel azul o dorado distingue recompensas de run y de meta. Las
  puertas con calavera avisan de una pelea más dura.
- **Salas especiales**: el **Pozo de Caronte** vende buffs que duran unas salas; el **Cofre
  Infernal** abre una pelea y la recompensa **se va gastando con el tiempo** (cuanto más rápido,
  más ganas); la **Puerta del Caos** cuesta vida y da una bendición con maldición temporal (en
  Hades II algunas maldiciones esconden los símbolos de las puertas).
- **Pacto del Castigo** (inspirado en las Ascensiones de *Slay the Spire*): el jugador elige
  condiciones que endurecen la run (más enemigos, jefes con "Medidas Extremas", límite de tiempo)
  a cambio de recompensas. Supergiant creó los Aspectos de arma para darle motivo a usarlo.
- **Hades II — Omega y Hex**: mantener pulsado un ataque gasta Magia para una versión potente;
  usar Omegas carga el Hex (una habilidad grande). Un recurso que se gasta y se recarga peleando.
- **Lectura del combate**: el Dash atraviesa enemigos y se combina con el ataque (*dash-strike*);
  las primeras salas son pequeñas y cerradas para aprender el Lanzamiento con seguridad.

**Qué tomar**

- **Rarezas** → propuesta 4.5. Casi gratis en `UpgradePool`.
- **Bendiciones con identidad + Dúos** → propuesta 4.6 (Infusiones). Es la palanca más grande de
  variedad que tiene el juego, y nuestros enemigos nuevos ya definen 4 "familias" temáticas
  (Escarcha, Peste, Tormenta, Reliquia) que pueden convertirse en las del jugador.
- **Puertas con recompensa** → propuesta 4.7.
- **Cofre Infernal**, **Pozo** y **Puerta del Caos** → salas especiales, propuesta 4.7.
- **Pacto del Castigo** → propuesta 4.10, para la Fase 3.
- **Omega** como idea de diseño: nuestro ataque pesado cargado ya cumple ese papel. Sin cambio.

**Qué no tomar**: la pausa al elegir bendición (nosotros ya lo hacemos mejor para cooperativo) y el
peso narrativo de diálogo entre runs (no es el foco de un juego de Roblox; ver sección 5).

### 3.4 Otros

| Juego | Mecánica | Qué tomar |
|---|---|---|
| **Ninja Gaiden 2** | *Obliteration Technique*: al desmembrar a un enemigo, un botón lo remata con una animación corta e invulnerable | **Golpe de Gracia** (propuesta 4.9) sobre enemigos con el daze al máximo |
| **Sifu** | Barra de estructura: llenarla abre un remate que **cura** | El remate cura → sostiene el ritmo sin depender de drops |
| **God of War (2018 / Ragnarok)** | Medidor de aturdimiento del enemigo + Ira (Spartan Rage); *dodge offset* | El aturdimiento ya existe; Ira = Sobrecarga (4.8) |
| **Hi-Fi Rush** | Todo (golpes, enemigos, telegrafías) cae en el pulso de la música; **premia** estar a ritmo pero **no castiga** estar fuera | Opcional (P3): telegrafías y oleadas en el pulso del BGM. Que el rango de estilo suba un poco más al pegar en el pulso, sin penalizar |
| **Ravenswatch** | Cooperativo de 4 con sinergias entre héroes; recursos compartidos que se reparten; separar el audio y el VFX de cada uno para que la pantalla se lea con 4 jugadores | **Legibilidad en cooperativo** (4.11) y **combos de equipo** (4.2) |
| **Diablo III / IV** | Élites con afijos (Blindado, Rápido, Vampírico, Escudado) | **Élites** (4.2) |
| **Dead Cells / Windblown** | Armas con "escalado" de color y mutaciones; salas desafío cronometradas | Ya cubierto por rarezas y el Cofre de Contención |

---

## 4. Propuestas para The Complex

Cada propuesta indica dónde viviría el código según las reglas de `CLAUDE.md`
(regla pura en `shared/features/`, tunables en `Config/`, estado replicado como atributo en `Attr`).

### 4.1 Rango de Estilo cooperativo — P1

**Qué es.** Cada jugador tiene un rango D → C → B → A → S → SS → SSS con una barra. Sube al pegar,
y sube **más** por variedad (no repetir la misma acción), por parry, esquiva perfecta, golpe de
gracia y por pegar a un enemigo que un compañero tiene aturdido. Baja con el tiempo sin pegar y
**cae 2 rangos al recibir daño**. El grupo tiene además un **rango de escuadrón** (la media).

**Por qué.** Es un tutorial sin texto (pilar 3): enseña que esquivar y variar es lo correcto. Da
algo que mirar en el HUD que no es la vida. Y es la base para la moneda permanente: el rango medio
de la run puede multiplicar la recompensa (Fase 3, `RP-01`).

**Cómo.**
- `shared/features/combat/StyleRank.luau`: regla pura `(estado, evento, ahora) -> estado` con
  decaimiento, penalización por repetición (ventana de las últimas N acciones) y `selfTest`.
- `Config/Style.luau`: umbrales por letra, puntos por evento, decaimiento por segundo, penalización.
- Servidor: `CombatService` emite los eventos que ya conoce (golpe conectado, parry, golpe recibido)
  y escribe `Attr.Player.StyleRank` / `StylePoints` (sin remoto nuevo).
- Cliente: letra grande con sacudida al subir en `CombatHud` (esquina superior derecha) y un SFX por
  cada letra.

**Riesgo.** En cooperativo, que se vuelva competitivo. Mitigación: no hay ranking entre jugadores,
solo el rango propio y el del escuadrón.

### 4.2 Élites con Blindaje y combos de equipo — P1

**Qué es.** A partir de la Planta 2, algunos enemigos de cada oleada aparecen como **élite**: aura
de color, un afijo y una **barra de blindaje** sobre la vida. Mientras tienen blindaje **no entran
en hitstun** con golpes ligeros (sí reciben daño). El pesado, el parry y las habilidades rompen el
blindaje mucho más rápido. Al romperlo: aturdimiento largo, SFX de cristal roto y bonus de estilo.

Afijos iniciales (pocos y legibles): **Blindado** (más blindaje), **Veloz** (+30% velocidad),
**Vampírico** (se cura al pegar), **Relicario** (escudo que hay que romper por la espalda, como el
Caballero de la Ventisca).

**Combo de equipo.** Golpear a un enemigo que otro jugador tiene en hitstun alarga el hitstun un
poco y da estilo a los dos. Premia pegar al mismo objetivo sin necesidad de voz.

**Por qué.** Hoy el bloqueo suave + hitstun acumulativo puede dejar a casi cualquier enemigo
bloqueado a combos (el problema que DMC resuelve con *super armor*). El blindaje le da sentido
al pesado y al parry, y da variedad sin modelos nuevos.

**Cómo.** `Config/Elites.luau` + regla pura `shared/features/enemies/Elites.luau` (elección de afijo
por planta y dificultad, `selfTest`). El blindaje se resuelve en el mismo punto donde hoy se aplica
el hitstun. Atributos `Attr.Enemy.Elite` y `Armor` para la barra y el aura.

### 4.3 Esquiva perfecta — P1

**Qué es.** Si el Dash empieza dentro de los últimos ~0,15 s antes de que un ataque enemigo
conectara, se activa **Esquiva Perfecta**: destello azul, sonido de "tiempo detenido", el enemigo
esquivado (y los que estén a ≤ 8 studs) queda ralentizado al 30% durante ~1,5 s, y el jugador
recupera la carga del Dash.

**Por qué.** Es la recompensa por la habilidad que más pide el género y hoy solo existe en el parry.
Da una segunda vía defensiva a quien prefiere moverse antes que bloquear.

**Cómo.** El servidor ya sabe cuándo iba a conectar cada ataque (fase activa del `AttackDef`). La
regla de la ventana con tolerancia de latencia va en `shared/features/combat/Defense.luau` (ya existe
y tiene `selfTest`). **No hay ralentización global**: solo velocidad y animación del enemigo.

**Riesgo.** La latencia móvil. La ventana se mide en el servidor con una tolerancia configurable y se
prueba en Studio con el simulador de red (`rbx-network-simulator`).

### 4.4 Dodge offset — P1

**Qué es.** Si el jugador hace Dash en mitad del combo y vuelve a atacar dentro de la ventana del
combo (`Config.COMBO_WINDOW`), sigue en el golpe siguiente en vez de volver al primero.

**Por qué.** Platinum lo usa para poder diseñar enemigos más agresivos sin castigar al jugador por
defenderse. Encaja con nuestros enemigos nuevos (Inquisidor, Sabueso), que presionan mucho.

**Cómo.** Que el Dash no reinicie el índice del combo en `CombatInput` / `CombatState`, y que el
servidor acepte el siguiente golpe. Un cambio pequeño con `selfTest` en `CombatState`.

### 4.5 Rarezas en las mejoras — P1

**Qué es.** Cada tarjeta 1-de-3 sale con rareza: **Común** (gris), **Rara** (azul), **Épica**
(violeta), **Legendaria** (dorada). La rareza multiplica el valor (por ejemplo ×1 / ×1,3 / ×1,6 /
×2), y una habilidad nueva puede salir directamente en nivel 2 si es Épica.

**Por qué.** Da emoción a cada elección sin contenido nuevo y crea momentos ("¡legendaria!"). Fase 3
puede subir la probabilidad de rareza con el árbol de habilidades.

**Cómo.** En `UpgradePool` (regla pura que ya existe), con pesos por planta en `Config/Upgrades`. El
marco de color en `UpgradeChoice`.

### 4.6 Infusiones elementales y Dúos — P2 (el cambio más grande)

**Qué es.** Un tercer tipo de mejora, además de habilidades y stats: **Infusiones** que cambian el
comportamiento de una acción básica. Hay cuatro familias, reflejo de los enemigos que ya existen:

| Familia | Identidad | Ejemplo en Ataque | Ejemplo en Dash | Ejemplo en Parry |
|---|---|---|---|---|
| **Escarcha** | ralentiza y congela | el remate aplica Escarcha | deja estela helada | el parry congela 1 s |
| **Peste** | daño en el tiempo y zonas | los golpes envenenan | deja charco corrosivo | el parry suelta nube tóxica |
| **Tormenta** | cadenas y velocidad | el remate encadena rayo a 2 enemigos | el dash electrocuta lo que atraviesa | el parry dispara rayo |
| **Reliquia** | escudos y apoyo | los golpes dan escudo pequeño | el dash da escudo al aliado más cercano | el parry cura al grupo |

Cada acción tiene **una sola** infusión (como las ranuras de Hades). Los **Dúos** aparecen cuando
tienes infusiones de dos familias (ejemplo: Escarcha + Tormenta = **"Ventisca Eléctrica"**: los
enemigos congelados reciben rayos en cadena con el doble de daño). Y los **Dúos de escuadrón**:
si dos jugadores llevan familias distintas que forman un Dúo, el efecto se activa cuando los dos
pegan al mismo enemigo.

**Por qué.** Hoy la build son 3 habilidades y stats. Las infusiones hacen que **el combo básico
mismo** cambie de una run a otra, que es lo que hace a Hades rejugable. Y los Dúos de escuadrón
son sinergia cooperativa real.

**Coste y riesgo.** Alto: diseño de unas 16 infusiones + 6 dúos, VFX por familia, balance. Pide pasar
por `design-doc` primero. Reaprovecha VFX y SFX de los enemigos de cada familia.

### 4.7 Puertas con recompensa y salas especiales — P2

**Qué es.** Al limpiar una sala se abren **2 puertas** (hoy hay una, la blindada del norte), cada
una con un símbolo de lo que da la sala siguiente: **Habilidad**, **Infusión**, **Estadística**,
**Curación grande**, **Moneda** (Fase 3) o **Élite** (calavera: pelea más dura, mejor rareza). El
grupo **vota caminando**: la puerta con más jugadores delante durante 3 s se abre. Sin remoto nuevo:
el servidor lee posiciones.

Salas especiales, una por planta como máximo:
- **Cámara de Contención** (Cofre Infernal): pelea cronometrada; la recompensa baja con el tiempo.
- **Relicario del Custodio** (Pozo de Caronte): tienda con moneda de run que sueltan los enemigos.
- **Grieta** (Puerta del Caos): cuesta 15% de vida máxima; da una mejora Legendaria con una
  maldición de 3 salas (por ejemplo: "los Sabuesos tienen +30% de velocidad").

**Por qué.** Hoy la ruta es lineal. Elegir puerta es la decisión estratégica de Hades y, con voto
por posición, también es un momento de coordinación del grupo.

**Riesgo.** Necesita que `WorldBuilder` y las arenas tengan una segunda puerta (cambio en los
generadores Lune, no en Studio), y que `FloorGenerator` decida la recompensa de cada sala por
adelantado.

### 4.8 Sobrecarga (medidor tipo Devil Trigger) — P2

**Qué es.** Un medidor que se llena con el rango de estilo. Lleno, un botón (o mantener Bloqueo +
Ataque, que cabe en móvil) activa **Sobrecarga** durante 8 s: +30% daño, +20% velocidad, regenera
vida, golpes sin hitstun recibido. Si **dos o más jugadores** la activan con menos de 2 s de
diferencia: **Sobrecarga Sincronizada**, +15% extra para todos.

**Riesgo.** Que se solape con Corte Final (Definitiva). Hay que decidir si Sobrecarga sustituye el
papel de "Definitiva" o si son cosas distintas.

### 4.9 Golpe de Gracia — P2

**Qué es.** Un enemigo con el daze al máximo (4 acumulaciones) o por debajo del 15% de vida muestra
un brillo. Pegarle con el pesado lo remata con una animación corta, **invulnerable**, que suelta
una pequeña curación (5 HP) al jugador y al aliado más cercano.

**Por qué.** Sostiene el ritmo sin depender de los drops aleatorios (Sifu, Doom) y premia leer el
estado del enemigo.

### 4.10 Protocolos de Contención (calor) — P3, Fase 3

**Qué es.** En el Hub, antes de la run, el líder activa protocolos opcionales: más élites, enemigos
más rápidos, límite de tiempo por planta, jefes con un ataque extra ("Medidas Extremas")... Cada
protocolo suma calor; el calor multiplica la moneda permanente. Puede **sustituir** o ampliar las 4
dificultades fijas (Fácil, Normal, Difícil, Zona Muerta).

**Por qué.** Es el motor de rejugabilidad a largo plazo de Hades y encaja directo con `RP-01` y
`RP-02`.

### 4.11 Legibilidad en cooperativo — P1, coste bajo

Medidas pequeñas sacadas de Hades y Ravenswatch:

- **Colores reservados**: rojo = ataque enemigo que hay que esquivar; **dorado** = ataque que se
  puede parrear; azul = aliado. Nadie más usa esos colores.
- **VFX de los aliados al 50–60% de opacidad**, los propios al 100%.
- **Sonido de aviso único** para todo ataque parreable (ver 3.1).
- Un **contorno** en el enemigo que te tiene como objetivo.

---

## 5. Lo que no conviene copiar

| Mecánica | Por qué no |
|---|---|
| Cambio de estilos de Dante con 4 botones, comandos direccionales | Rompe el pilar 2: no cabe en móvil |
| Ralentización global (Witch Time de Bayonetta tal cual) | Imposible en cooperativo; se adapta como ralentización local (4.3) |
| Juggles aéreos largos y Enemy Step | Con cámara isométrica la altura se lee mal y en móvil no hay precisión. Como mucho, una tarjeta **Lanzador** con 1 s de aire, no un sistema |
| Pausar para elegir bendición | Ya lo resolvimos mejor (sin pausa, con cola) |
| Narrativa con muchos diálogos entre runs (Hades) | Caro de producir y no es el gancho en Roblox. Una versión mínima posible: frases cortas de NPC en el Hub según la planta alcanzada |
| Comprar técnicas de combate con moneda (Jump Cancel de DMC por 50.000 orbes) | Contradice el pilar 1: la técnica no debe estar detrás de un muro de progresión |

---

## 6. Orden sugerido

1. **Antes o junto a `HS-33`** (el pase de ritmo): 4.4 Dodge offset, 4.11 Legibilidad, 4.2 Élites.
   Son baratos y cambian cómo se siente el combate que se va a rebalancear.
2. **Bloque nuevo "Combate profundo"** (entre Fase 2 y Fase 3): 4.1 Rango de Estilo, 4.3 Esquiva
   perfecta, 4.5 Rarezas, 4.9 Golpe de Gracia.
3. **Variedad de run**: 4.6 Infusiones y Dúos, 4.7 Puertas y salas especiales, 4.8 Sobrecarga.
   Conviene cerrarlas **antes** de diseñar el árbol de habilidades (`RP-02`), porque el árbol
   desbloquearía infusiones y salas.
4. **Fase 3**: 4.10 Protocolos de Contención, junto a `RP-01` / `RP-02`.

Cada bloque aprobado pasa por `design-doc` (GDD) y entra al roadmap como filas nuevas.

---

## 7. Assets con ForgeGUI

### Lo que encontré en la cuenta

- ForgeGUI está conectado a una **cuenta personal de Roblox** (tipo `user`). No hay publicación en
  grupos (`publish.roblox.oauth_group` no disponible).
- Las experiencias pertenecen al **grupo GamesEP**, y `scripts/upload-asset.sh` lo advierte: el
  audio subido por una cuenta personal **es privado de esa cuenta y suena mudo** en un juego del
  grupo.
- Por eso, el flujo correcto es generar con **entrega directa** (archivos), guardarlos en `assets/`
  y subirlos con `make sync-assets`, que ya sube al grupo y escribe `AssetIds.json`. El script
  acepta `.mp3`, que es lo que entrega ForgeGUI.
- **Modelos 3D**: ForgeGUI entrega GLB texturizados. La regla del repo es que los modelos son
  `.rbxmx` generados con Lune, y que FBX/mallas complejas solo se usan si el equipo lo pide. Una
  decoración generada por IA es justo ese caso ("objeto complejo"), pero **la decisión es del
  equipo**: hay que importar el GLB como MeshPart, subir la malla al grupo y envolverla en un
  `.rbxmx` con `PrimaryPart` y pivote explícitos.

### Lote propuesto

**Audio — hecho.** ForgeGUI rechazó la generación de sonido (`paid_generation_required`: necesita
un plan de pago), así que los 9 archivos se generaron con el generador procedural del repo, grupo
`depth` de `scripts/generate-sfx.py` (`scripts/lib/sfx_depth.py`), como `.ogg` mono en `assets/`.
Ningún `Config.SFX` los nombra todavía: cada cue se agrega con la feature que lo reproduce.

| Archivo | Para |
|---|---|
| `style-rank-up.ogg` | subir de letra (4.1) |
| `style-rank-sss.ogg` | llegar a SSS (4.1) |
| `perfect-dodge.ogg` | esquiva perfecta (4.3) |
| `elite-spawn.ogg` | aparición de élite (4.2) |
| `armor-break.ogg` | romper el blindaje (4.2) |
| `parry-cue.ogg` | aviso único de ataque parreable (4.11) |
| `coup-de-grace.ogg` | golpe de gracia (4.9) |
| `amb-cathedral-loop.ogg` | ambiente en bucle de las arenas (24 s, sin costura) |
| `amb-crypt-loop.ogg` | ambiente en bucle de plantas profundas (24 s, sin costura) |

**Decoración de arena (modelos 3D, si se aprueba el flujo de mallas)**, en el estilo gótico de los
enemigos: candelabro de hierro con velas, banco de iglesia roto, estatua de gárgola sobre pedestal,
jaula colgante con cadenas, brasero de hierro, columna de cripta agrietada, montón de escombros con
vitrales rotos, estandarte desgarrado. Todo como **decoración sin colisión de juego** o con
colisión simple, para no romper las rutas de la IA ni las arenas que reconstruye `WorldBuilder`.

---

## Fuentes

- DMC5, Rango de Estilo: [Shacknews](https://shacknews.com/article/110322/stylish-points-and-style-ranks-in-devil-may-cry-5),
  [GamesRadar](https://www.gamesradar.com/devil-may-cry-5-weapons-combo-sss-rank-how-to),
  [Supercheats](https://www.supercheats.com/devil-may-cry-5-guide/walkthrough/raising-your-style-rank)
- DMC5, Enemy Step / Jump Cancel: [ResetEra](https://www.resetera.com/threads/dmc5-nero-combat-breakdown-analysis-lots-of-gifs-warning.64268/post-11861446),
  [Samurai Gamers](https://samurai-gamers.com/devil-may-cry-5/advanced-combat-techniques-guide/)
- DMC5, Royal Guard, provocaciones y telegrafías: [Gamer Guides](https://www.gamerguides.com/devil-may-cry-5/guide/the-basics/characters),
  [Samurai Gamers (Vergil)](https://samurai-gamers.com/?p=138594),
  [Devil May Cry Wiki](https://devilmaycry.fandom.com/wiki/Actions)
- Bayonetta, Dodge Offset y Witch Time: [Screen Rant](https://screenrant.com/dodge-offset-bayonetta-nier-metal-gear-rising-platniumgames/),
  [Bayonetta Wiki — Dodge Offset](https://bayonetta.fandom.com/wiki/Dodge_Offset),
  [Bayonetta Wiki — Witch Time](https://bayonetta.fandom.com/wiki/Witch_Time)
- Hades, bendiciones, Dúos y Pacto: [Screen Rant](https://screenrant.com/hades-duo-boons-guide/),
  [Prima Games](https://primagames.com/gaming/hades-guide-legendary-heroic-duo-boons),
  [Tom's Guide (entrevista a Supergiant)](https://www.tomsguide.com/uk/features/hades-exclusive-interview-supergiant),
  [GameSpot](https://gamespot.com/articles/hades-changes-what-it-means-to-be-a-roguelike/1100-6483420/)
- Hades, puertas y salas: [Hades Wiki](https://hades.fandom.com/wiki/Chambers_and_Encounters),
  [Shacknews](https://shacknews.com/article/122186/door-symbol-meanings-hades),
  [Vandal (Hades II)](https://vandal.elespanol.com/en/hades-2/hades-2-door-symbols-explained-meanings-and-rewards.html)
- Hades, diseño de niveles y combate: [Kotaku](https://kotaku.com/hades-level-design-is-less-random-than-it-seems-1845254545),
  [PC Gamer](https://www.pcgamer.com/hades-review)
- Hades II, Omega y Hex: [GameLeap](https://gameleap.com/articles/hades-2-what-are-omega-moves),
  [Mobalytics](https://mobalytics.gg/hades-2/tier-lists/hex)
- Hi-Fi Rush: [Unreal Engine (entrevista)](https://www.unrealengine.com/en-US/developer-interviews/hi-fi-rush-was-inspired-by-shaun-of-the-dead-and-futurama),
  [Rolling Stone](https://www.rollingstone.com/culture/rs-gaming/hifi-rush-video-game-review-1234674732/)
- Ravenswatch, cooperativo: [CGMagazine](https://www.cgmagonline.com/articles/previews/ravenswatch-preview/),
  [Nintendo Everything](https://nintendoeverything.com/ravenswatch-review-for-nintendo-switch/),
  [GameGeeker](https://gamegeeker.com/games/ravenswatch/review?market=DE)

Las búsquedas devolvieron sobre todo guías, wikis y reseñas, no análisis de los propios
desarrolladores. Lo de Ninja Gaiden, Sifu, God of War y Diablo sale del conocimiento general del
género y no está respaldado por una fuente citada aquí.
