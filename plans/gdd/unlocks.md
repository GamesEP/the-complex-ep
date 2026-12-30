# Desbloqueos permanentes

Status: drafted

Lo que se compra con **Cenizas** (la moneda permanente, ver [progression.md](progression.md)): el
árbol de estadísticas, las habilidades que entran al pool del 1-de-3 y las ventajas de run.

`server/features/progression/`, `shared/features/progression/`, `client/features/progression/`

## Reglas comunes

- Se compra **solo en el Lobby**, en el puesto del árbol. Durante una run no se compra nada.
- **Solo se consigue jugando.** Nada de aquí se compra con Robux, ni directamente ni comprando Cenizas
  ([progression.md](progression.md)).
- Una compra es para siempre y no se devuelve.
- Las mejoras son de cada jugador, no del grupo: cada uno lleva su árbol y su pool de habilidades.
- **Una estadística al máximo nunca supera a una sola tarjeta Común de run.** Es lo que mantiene el
  pilar 1: el árbol ayuda, pero la build la hacen las tarjetas.

## El puesto del árbol

- Es un **puesto como el del mercader**, en la **pared este** del Lobby: la de abajo a la derecha
  tal como la muestra la cámara. El mercader está en la de abajo a la izquierda, así que los dos
  quedan enfrentados en espejo.
- Se usa igual que la tienda: al entrar en su zona se abre la pantalla, al alejarse se cierra, y
  también tiene un aviso para abrirla a mano.
- Tiene cuatro pestañas: **Árbol**, **Habilidades**, **Ventajas** y **Hazañas**. En la última no se
  compra nada: enseña las metas de [progression.md](progression.md#hazañas).
- En `ComplexHub` es el modelo `LobbyTreeZone`, con un `Trigger` dentro, como `LobbyShopZone`. Se
  construye en Studio.
- Es un altar con un **árbol de bronce de seis ramas**, una por cada rama de estadísticas, cada una
  con una brasa encendida en la punta, entre dos pilares bajos con velas. No lo atiende nadie. No
  lleva arco ni gárgolas como el del mercader: vistos desde la cámara del Lobby tapaban el árbol.

## Árbol de estadísticas

Seis ramas de 7 nodos, **42 en total**. Todas tienen la misma forma: dos nodos de tronco, una
bifurcación en dos caminos de dos nodos y una cima.

```
1 ── 2 ─┬─ A1 ── A2 ─┬─ Cima
        └─ B1 ── B2 ─┘
```

La cima se abre al completar **uno** de los dos caminos. El otro se puede comprar después: elegir
camino decide el orden, no cierra nada.

| Nodo | Precio en Cenizas |
|---|---|
| 1 | 60 |
| 2 | 120 |
| A1, B1 | 220 cada uno |
| A2, B2 | 380 cada uno |
| Cima | 750 |

Una rama completa cuesta 2.130; el árbol, 12.780 (`Config.TREE_NODES`).

| | Vitalidad | Ofensiva | Movilidad |
|---|---|---|---|
| **1** | *Sangre Firme*: +5 vida | *Filo Templado*: +3% daño | *Paso Ágil*: +3% velocidad |
| **2** | *Cáliz Recio*: +10% curación recibida | *Golpe Certero*: +3% crítico | *Impulso Largo*: +5% distancia del Dash |
| **A1** | *Piel de Hierro*: +5 vida | *Acero Pesado*: +3% daño | *Zancada Firme*: +3% velocidad |
| **A2** | *Corazón de Piedra*: +5 vida | *Mano Firme*: +4% daño | *Viento de Nave*: +3% velocidad |
| **B1** | *Sed Contenida*: +1 vida al eliminar | *Ojo del Verdugo*: +3% crítico | *Sombra Larga*: +5% distancia del Dash |
| **B2** | *Cáliz Rebosante*: +10% curación recibida | *Quiebre*: +15% daño al blindaje de élites | *Reflejo*: +0,02 s de ventana de esquiva perfecta |
| **Cima** | *Voluntad de Piedra*: +10 vida | *Sentencia*: +8% daño del remate y del pesado | *Paso Fantasmal*: la esquiva perfecta ralentiza 0,5 s más |

| | Maestría | Guardia | Hermandad |
|---|---|---|---|
| **1** | *Pulso Rúnico*: −3% recarga de habilidades | *Guardia Firme*: +2 puntos de bloqueo | *Pan Compartido*: +10% curación que das a aliados |
| **2** | *Temple*: −5% carga del pesado | *Ojo Atento*: +0,02 s de ventana de parry | *Vuelta en Pie*: revives con 5 puntos más de vida |
| **A1** | *Cadencia Arcana*: −4% recarga de habilidades | *Muro*: +3 puntos de bloqueo | *Aliento Hondo*: revives con 5 puntos más de vida |
| **A2** | *Eco Arcano*: las habilidades con duración duran 10% más | *Devolución*: +20% daño de disparos devueltos | *Regreso Seguro*: +0,5 s de inmunidad a quien revives |
| **B1** | *Brazo Templado*: −5% carga del pesado | *Muñeca Rápida*: −10% recarga del bloqueo | *Fortuna*: +2 puntos de probabilidad de drop |
| **B2** | *Resonancia*: +8% puntos de estilo | *Temple del Muro*: +0,02 s de ventana de parry | *Reparto*: los buffs recogidos duran 10% más |
| **Cima** | *Dominio*: −5% recarga de habilidades | *Represalia*: el parry aturde 0,3 s más | *Misericordia*: el Golpe de Gracia cura 8 en vez de 5 |

En Hermandad, *revives con más vida* habla de **quien se levanta**: la vida es suya, lo levante quien lo
levante, y los puntos se suman al 50% de vida con el que se vuelve (con los dos nodos, 60%). *A quien revives* habla de **quien rescata**, igual que la ventaja Aliento del Santuario. Si
rescatan varios, cuenta la mejor de cada una; no se suman.

**Máximos** frente a una tarjeta Común de run:

| Estadística | Árbol completo | Tarjeta Común |
|---|---|---|
| Vida | +25 | +25 |
| Daño | +10% (casi +19% en remate y pesado) | +20% |
| Crítico | +6% | +15% |
| Velocidad | +9% | +12% |
| Distancia del Dash | +10% | +25% |
| Recarga de habilidades | −12% | −15% |
| Carga del pesado | −10% | −20% |
| Vida al eliminar | +1 | +8 |

**Lo que el árbol no toca, a propósito:**

- **La recarga y la invulnerabilidad del Dash.** La recarga es de 0,42 s con un mínimo de 0,28 s
  (`Config.DASH_MIN_COOLDOWN`) que las tarjetas ya alcanzan: un nodo ahí no se notaría. Y 0,26 s de
  invulnerabilidad casi cubren ese mínimo: un poco más haría invulnerable a quien encadene Dash. Por
  eso la recarga de Maestría es solo de habilidades, aunque la tarjeta *Ritmo Arcano* sí baje las dos.
- **La onda del parry.** Es la tarjeta *Represalia Sagrada*. Cualquier bono de contra-parry
  permanente se la regalaría a todos.

**Decidido (2026-12-22):** los 42 nodos, con estos efectos y precios. Los números se ajustan jugando.

## Habilidades

Cada jugador empieza con **3 habilidades libres** y desbloquea el resto. Una habilidad desbloqueada
entra en su pool del 1-de-3; no se equipa antes de la run.

**Libres** (`Config.FREE_ABILITIES`): Torbellino (`spin`), Estocada (`stinger`) y Santuario (`healPulse`). Una de área, una
de un objetivo y movilidad, y una de apoyo, para que con las tres ya se pueda jugar a algo distinto.
También es libre la Sobrecarga (`overcharge`), que antes era una tarjeta pasiva al alcance de todos;
no sale en la elección inicial (ver Sobrecarga en [systems.md](systems.md)). *(2026-12-30.)*

**Desbloqueables que ya existen (9):**

| Habilidad | Precio |
|---|---|
| Rugido (`taunt`) | 100 |
| Repulsión (`shockwave`) | 200 |
| Coraza (`bulwark`) | 300 |
| Vórtice (`execute`) | 400 |
| Lanza de Luz (`lightLance`) | 500 |
| Sello de Escarcha (`frostSeal`) | 500 |
| Barrera (`protectField`) | 600 |
| Guadaña de Peste (`plagueScythe`) | 600 |
| Corte Final (`overdrive`) | 800 |

**Las tres primeras nuevas:**

| Habilidad | Qué hace |
|---|---|
| Lanza de Luz | Atraviesa a todos en una línea de 40 studs. 40 de daño, recarga 5 s |
| Sello de Escarcha | Zona de 12 studs de radio a tus pies que deja a los enemigos al 35% de su velocidad durante 5 s. No hace daño: el nivel la alarga. Recarga 9 s |
| Guadaña de Peste | Corte frontal ancho: 20 de daño y veneno de 8/s durante 4 s. Recarga 6 s |

Un enemigo lleva un solo veneno: el más fuerte manda hasta que se acaba, y lo que mate cuenta para quien
lo puso.

**Por construir (6):**

| Habilidad | Precio | Qué hace |
|---|---|---|
| Cadena del Verdugo (`hookChain`) | 700 | Atrae hasta 4 enemigos de delante y los aturde 0,8 s. Recarga 8 s |
| Paso de Sombra (`shadowStep`) | 800 | Apareces detrás del objetivo y golpeas: 45 de daño. Recarga 6 s |
| Tormenta Encadenada (`chainStorm`) | 900 | Un rayo salta entre 6 enemigos: 18 de daño a cada uno. Recarga 7 s |
| Estandarte (`warBanner`) | 1.000 | Clavas un estandarte 8 s: +20% de daño a los aliados a menos de 14 studs. Recarga 14 s |
| Lluvia de Cenizas (`ashRain`) | 1.100 | 5 impactos sobre el objetivo en 2,5 s: 18 de daño cada uno. Recarga 10 s |
| Juicio (`judgement`) | 1.400 | Una espada cae sobre el objetivo: 90 de daño, el doble contra blindaje. Recarga 14 s |

Las 15 cuestan 9.900: 4.000 las que ya existen y 5.900 las que faltan. `Config.ABILITY_UNLOCKS` lista solo
las construidas, para que nadie compre una habilidad que no existe.

**Consecuencias de empezar con 3:**

- La primera oferta de un jugador nuevo son siempre las mismas tres; elige cuál va primero. Rugido
  cuesta 100 para que esto cambie a las dos o tres primeras runs.
- Con 3 huecos y 3 habilidades, un jugador nuevo acaba la run con las tres. Lo que separa sus
  builds son los niveles, las estadísticas, las pasivas y las infusiones.
- Desbloquear mucho no diluye las ofertas: una sala mete como máximo 3 habilidades nuevas en el
  bote de candidatas, haya 4 o 18 en el pool.

**Decidido (2026-12-23):** la fase 3 construye las tres más baratas (`RP-26`): **Lanza de Luz**,
**Sello de Escarcha** y **Guadaña de Peste**. Las otras seis salen después, de tres en tres, como
novedades.

**Open:** las otras seis (nombres, efectos y números) son una propuesta de Claude. No bloquean la v1.

## Ventajas de run

| Ventaja | Precio | Qué hace |
|---|---|---|
| Mano del Destino I | 400 | Volver a tirar una oferta, 1 vez por run |
| Mano del Destino II (pide la I) | 900 | 2 veces por run |
| Aliento del Santuario | 500 | Revives a un aliado en 3,5 s en vez de 5 |
| Visión Amplia | 1.200 | Las ofertas de sala muestran 4 tarjetas en vez de 3 |

Las cuatro cuestan 3.000 (`Config.RUN_PERKS`). Volver a tirar y la cuarta tarjeta no afectan a la
oferta inicial. Una oferta nueva nunca repite las tarjetas que acaba de quitar.

**Decidido (2026-12-23), los botones:**

| | Teclado | Mando | Táctil |
|---|---|---|---|
| Cuarta tarjeta | `G` | Cruceta abajo, solo cuando hay cuarta tarjeta (`B` sigue cerrando) | Tocar la tarjeta |
| Volver a tirar | `C` | Pulsar el stick derecho | Botón dentro del panel de la oferta |

## Cuánto dura

Todo junto cuesta **25.680 Cenizas**: unas 16 runs completas en solitario y Normal, o unas 45 que
acaben en la planta 3. En la v1, con las tres primeras habilidades nuevas, son **19.780**: unas 13 runs
completas.
