# Progresión

Status: agreed

## Moneda permanente

La moneda se llama **Cenizas**. Cada run da Cenizas que se conservan entre runs y compran mejoras
permanentes. Se ganan por lo avanzado, se gane o se pierda la run: lo importante es que siempre
haya progresión.

| | |
|---|---|
| Por enemigo derrotado | 1 (`Config.CURRENCY_PER_ENEMY`) |
| Por sala limpiada | 15 (`Config.CURRENCY_PER_ROOM`) |
| Por planta superada | 50 (`Config.CURRENCY_PER_FLOOR`) |
| Por jefe derrotado (Oh, My, Gon, OhMyGon) | 100 (`Config.CURRENCY_PER_BOSS`) |

**Reglas:**

- Avanzar tiene que valer más que quedarse matando: de menor a mayor, enemigo < sala < planta < jefe.
- **Los enemigos invocados no pagan.** Un Nigromante levanta esqueletos sin fin, y pagarlos sería
  una granja.
- **La dificultad multiplica salas, plantas y jefes, no enemigos:** ×0,75 en Fácil, ×1 en Normal,
  ×1,35 en Difícil y ×1,75 en Zona Muerta (`Config.CURRENCY_DIFFICULTY_MULT`). Las dificultades
  altas ya traen más enemigos; multiplicarlos también los contaría dos veces.
- **En grupo cada jugador gana la cantidad completa**, para que jugar acompañado nunca salga peor
  que jugar solo.
- El Rango de Estilo no la multiplica (ver Rango de Estilo en [systems.md](systems.md)).
- Se cobra al limpiar cada sala y al ganar o perder, y nada se paga dos veces. Quien vuelve al Hub
  a mitad cobra lo avanzado hasta ese momento; quien cierra el juego conserva lo cobrado hasta la
  última sala limpiada.

**Lo que suma Cenizas extra.** Los extras se suman entre sí, nunca se multiplican uno por otro:

`total = base × (1 + protocolos + bendición de grupo + impulso personal)`, redondeado hacia abajo.

| Extra | Máximo | De dónde sale |
|---|---|---|
| Protocolos de Contención | +50% | Jugando ([systems.md](systems.md)) |
| Bendición de la Fortuna, para todo el grupo | +50% | Robux |
| Impulso de Cenizas, solo quien lo compra | +100% | Robux |

Con todo a la vez una run paga ×3 como mucho. Las Hazañas y el Reto semanal pagan cantidades fijas
que ningún extra multiplica. Los máximos están en `Config.CURRENCY_EXTRA_MAX`.

Lo que sale de esos números en Normal, calculado con las tablas de salas, sin probar jugando:

| Run | Cenizas |
|---|---|
| Cae en la sala 3 de la planta 1 | unas 70 |
| Cae en la sala 2 de la planta 3 | unas 570 |
| Completa, en solitario | unas 1.560 |
| Completa, en grupo de 4 | unas 2.070 para cada uno |

La primera run ya paga el primer nodo del árbol (60).

## Qué se compra con la moneda

Tres cosas, todas funcionales, en el puesto del árbol del Lobby. El catálogo completo, con precios,
está en [unlocks.md](unlocks.md):

- **Árbol de estadísticas:** 6 ramas de 7 nodos.
- **Habilidades:** 3 libres desde el principio y 15 por desbloquear. Desbloquearlas las añade a las
  que pueden salir en las elecciones de 1 de 3 durante la run.
- **Ventajas de run:** volver a tirar una oferta, revivir más rápido y una cuarta tarjeta.

## Hazañas

12 metas que se cumplen una sola vez y pagan Cenizas, para que siempre
haya un siguiente objetivo. Seis son para hacer con otros. Se ven en una pestaña del puesto del árbol.

| Hazaña | Qué pide | Cenizas |
|---|---|---|
| Primer Descenso | Superar la planta 1 | 50 |
| Caída de Oh | Derrotar a Oh | 75 |
| Caída de My | Derrotar a My | 100 |
| Caída de Gon | Derrotar a Gon | 125 |
| Fortaleza Purgada (insignia) | Derrotar a OhMyGon | 200 |
| Zona Muerta (insignia) | Completar una run en Zona Muerta | 300 |
| Mano Amiga | Revivir a un compañero | 50 |
| Nadie se Queda Atrás | Revivir a 25 compañeros en total | 100 |
| Otra Vez Juntos | Jugar 3 runs seguidas con el mismo grupo | 100 |
| Filo Unido | Vencer a un jefe en grupo sin que nadie caiga | 100 |
| Compañía Completa (insignia) | Completar una run en grupo de 4 | 150 |
| Juramento Inquebrantable (insignia) | Completar una run en grupo sin que nadie caiga | 150 |

Entre las 12 pagan 1.500, menos de una run completa en solitario. Las cuatro marcadas dan además una
insignia de Roblox.

**Decidido (2026-12-25):** la lista, con estas condiciones y pagos (`Config.FEATS`).

**Cómo se cuentan:**

- **En grupo** es con 2 jugadores o más en la run en ese momento.
- Un jefe, una planta o una run cuentan para todos los que están cuando se supera, también para quien está
  abatido. No para quien ya se fue o va de vuelta al Lobby.
- **Filo Unido:** nadie cae desde que empieza la sala del jefe hasta que el jefe muere.
- **Juramento Inquebrantable:** nadie cae en toda la run, sea quien sea, aunque después se vaya.
- **Mano Amiga** y **Nadie se Queda Atrás:** cuentan para quien completa el rescate junto al compañero. Si
  ayudan varios, uno para cada uno. El revivir de grupo pagado no cuenta para nadie.
- **Otra Vez Juntos:** 3 runs terminadas seguidas, ganadas o perdidas, sin salir del servidor y con
  exactamente los mismos jugadores. Si el grupo cambia, la cuenta vuelve a 1. No se guarda: volver al Lobby
  la empieza de nuevo.
- Quien juega sin su progreso cargado no gana ninguna.
- Al cumplir una durante la run, un aviso dice su nombre y las Cenizas que da.

## Reto semanal

Cada semana hay una pareja fija de Protocolos, la misma para todos, que
sale del número de semana en UTC. No hace falta haberlos desbloqueado y cuenta en Normal o más. La
primera vez en la semana que un jugador supera la planta 3 con ella gana **300 Cenizas**, además de lo
que ya pagan esos dos protocolos. Saltarse una semana no quita nada.

**No hay rachas diarias ni premios que se pierdan por no entrar.** Se vuelve por ganas, no por miedo a
perder algo.

## Qué se mide

**Decidido (2026-12-25).** Para saber si lo anterior funciona, el juego responde a tres preguntas:

1. **Dónde acaban las runs.** Cuántos jugadores pasan del Lobby a lanzar una run, en grupo o en solitario, y
   de ahí a empezarla, superar la primera sala, superar cada planta y ganar. De una run perdida: la planta,
   la sala, la dificultad y qué tipo de enemigo hizo caer al último jugador.
2. **Quién juega otra.** Cuántos juegan una segunda run sin salir del juego, y si lo hacen con el mismo grupo.
3. **Qué compran.** Qué productos de Robux, y si fue en el Lobby o en la run. De las Cenizas, cuántas se
   ganan (run, Hazaña, Reto semanal) y en qué se gastan (nodo, habilidad, ventaja).

También se mide qué tarjetas de mejora se eligen y cuáles se dejan pasar.

No se guarda quién es cada jugador: ni nombres ni identificadores. Las runs en las que un administrador usa sus
herramientas no cuentan. Dónde se mira cada respuesta: [docs/analytics.md](../../docs/analytics.md).

## Robux

**Decidido (2026-12-23). Con Robux nunca se compra una habilidad, un nodo del árbol, una ventaja de
run ni Cenizas.** Vender Cenizas sería vender todo eso por otro camino. Solo se venden efectos que se
acaban:

| Producto | Qué hace | Precio inicial |
|---|---|---|
| Revivir al grupo | Levanta a todo el grupo (ver Muerte y revivir en [systems.md](systems.md)) | 10 Robux, sin límite y sin subir |
| Bendición del Filo | +20% de daño a todo el grupo, una run | 15 |
| Bendición del Baluarte | +25 de vida máxima a todo el grupo, una run | 15 |
| Bendición del Viento | +12% de velocidad a todo el grupo, una run | 15 |
| Bendición de la Fortuna | +50% de Cenizas a todo el grupo, una run | 25 |
| Impulso de Cenizas | +100% de Cenizas a quien lo compra, 60 minutos | 49 |

Todos son productos de desarrollador. Sus ids van en
`Config.ENV_IDS`, nunca en el código, porque son distintos en pruebas y en producción. El precio que se
muestra se lee de Roblox, porque puede cambiar según el país.

**Reglas:**

- **La fuerza en combate que se paga siempre es para todo el grupo.** Pagar ayuda a los amigos; nadie
  queda por detrás de quien pagó. Lo personal solo toca las Cenizas.
- Cada bendición de combate vale lo mismo que una sola tarjeta Común.
- No se vende nada al azar.
- Nada se ofrece en mitad del combate, al entrar al juego ni en una ventana que salta sola. La única
  oferta dentro de una run es la de revivir al grupo.

**Bendiciones de grupo:**

- Se guardan como cargas y no caducan. Una carga dura una run.
- El grupo tiene **dos huecos** por run: uno de combate (Filo, Baluarte o Viento) y uno para la
  Fortuna. Cualquiera puede llenar un hueco. Si ya está ocupado, la carga del segundo no se gasta. Si
  dos la prepararon a la vez, cuenta la del líder y, si no, la del miembro más antiguo.
- Quien llega con la run empezada todavía puede llenar un hueco que nadie llenó, hasta que se limpia la
  primera sala.
- Se preparan en el Lobby, o en la pantalla de resultado antes de jugar otra vez.
- La carga se gasta **al limpiar la primera sala**. Un viaje fallido, un corte o una salida antes de
  eso no cuestan nada. Si el dueño se va antes de ese punto, la bendición termina y no se cobra.
- La Fortuna paga desde que se gasta la carga, primera sala incluida. Una run perdida en la primera sala
  no gasta la carga ni paga el extra.
- El HUD y el resultado dicen quién la trajo: *Bendición del Filo, de Ana*.

**Impulso personal:**

- El reloj empieza al comprar y corre también sin estar conectado; la pantalla lo avisa antes de
  pagar. Comprar otro suma 60 minutos.
- La run que empieza con el impulso activo lo conserva hasta el final, dure lo que dure. Uno comprado a
  mitad de una run cuenta desde la siguiente.

**Dónde se compra:** en la pestaña **Bendiciones** del panel de grupo, en el ascensor del Lobby.

Los cosméticos quedan para la fase 4. Cuando existan se conseguirán solo con Robux; las Cenizas nunca
los compran.

## Persistencia

Se guarda: las Cenizas, los nodos del árbol, las habilidades desbloqueadas, las ventajas de run, las
cargas de bendición y cuáles están preparadas, cuándo termina el impulso, los revivir de grupo
guardados, las Hazañas, el último Reto semanal cobrado y las compras ya entregadas.

Si el guardado no se puede leer al entrar, el jugador juega sin sus mejoras, se le avisa de que esa
sesión no se guardará y no se escribe encima de lo que tenía.

No se guarda: nada de lo conseguido dentro de una run (habilidades elegidas, mejoras de run).
