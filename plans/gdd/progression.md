# Progresión

Status: drafted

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

## Robux

Los cosméticos se consiguen **solo con Robux**; la moneda permanente nunca compra cosméticos.

| Producto | Tipo |
|---|---|
| Revivir al grupo entero cuando cae todo | 10 Robux, sin límite y sin subir el precio (ver Muerte y revivir en [systems.md](systems.md)) |
| Cosméticos | <pase o producto por cosmético> |
| Moneda permanente | Producto de desarrollador, en paquetes |
| Duplicador de moneda permanente y otros "buffos" parecidos | <pase de juego permanente, o producto con duración> |

Todos los ids de estos productos van en `Config.ENV_IDS`, nunca escritos en el código: son
distintos en la experiencia de pruebas y en la de producción.

Comprar moneda y el duplicador son ventajas que se pagan. Se aceptan porque el juego es
cooperativo: nadie pierde contra quien pagó, y lo que se compra es velocidad de progresión, no
contenido exclusivo. Lo que no debe pasar es que algo del árbol solo se pueda conseguir pagando.

**Open:** ¿el duplicador es permanente (pase de juego) o dura un tiempo (producto)? ¿Qué otros
"buffos" hay? Bloquea la tabla de productos.

## Persistencia

Se guarda: la moneda permanente, los nodos del árbol comprados, las habilidades desbloqueadas,
las ventajas de run compradas y los cosméticos.

No se guarda: nada de lo conseguido dentro de una run (habilidades elegidas, mejoras de run).
