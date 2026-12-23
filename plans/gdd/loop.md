# El loop

Status: agreed

## El momento

Pelear contra una horda en una sala: encadenar el combo del ataque básico, esquivar con el dash y
el salto, y lanzar habilidades cuando salen de recarga. Ver Combate en [systems.md](systems.md).

La alta velocidad la definen **el movimiento del personaje y sus ataques**: correr, saltar,
hacer dash y encadenar golpes tiene que ser rápido y fluido. El dash es un movimiento básico, como
el ataque, no una habilidad: está siempre disponible desde el primer segundo.

## La run

1. Hub: el jugador aparece sin grupo, junto a los demás jugadores del servidor. Desde la lista de jugadores del servidor entra a un
   grupo abierto, invita a otros o acepta una invitación (ver Grupos en
   [systems.md](systems.md)). También puede salir solo.
2. El líder inicia la run. El grupo se cierra y se teletransporta a un servidor privado para la
   run.
3. La run recorre The Complex planta a planta. En cada planta el grupo limpia 5 salas de combate
   (`Config.ROOMS_PER_FLOOR`). Al limpiar una sala, cada jugador elige 1 de 3 mejoras al azar (ver
   Mejoras de run en [systems.md](systems.md)). Todos empiezan la run con el mismo kit: la variedad
   sale de esas elecciones.
   - Al empezar la run, cada jugador elige 1 de 3 habilidades al azar
     (`Config.START_ABILITY_CHOICES`) entre las que tiene desbloqueadas
     ([unlocks.md](unlocks.md)). Es la primera decisión de la run. Un jugador nuevo solo tiene
     tres, así que ve siempre las mismas hasta que desbloquea la cuarta.
   - Una run tiene 5 plantas (`Config.FLOORS_PER_RUN`). Es un valor de prueba, pensado para
     testear la run completa rápido; no es el tamaño definitivo.
   - El juego nunca se pausa para elegir: ni al empezar ni al limpiar una sala. Los enemigos
     siguen activos mientras se elige, para que el ritmo no se corte. Las elecciones que el
     jugador no hace se guardan en cola sin tope dentro de la planta; al pasar de planta, las que
     sigan pendientes se resuelven al azar (ver Mejoras de run en [systems.md](systems.md)).
   - El jefe es OhMyGon: la Planta 1 es sin jefe para calentar; sus tres partes se pelean por
     separado en Planta 2 (Oh), Planta 3 (My) y Planta 4 (Gon), y en la Planta 5 se fusionan en
     una pelea de dos fases (ver [content.md](content.md)).
   - Un jugador que cae puede ser revivido por sus compañeros (ver Muerte y revivir en
     [systems.md](systems.md)).
   - **Duración objetivo de una run completa:** 15–20 minutos (aprox. 3–4 minutos por planta).
4. La run termina con **victoria** al derrotar a OhMyGon en la planta 5, o con **derrota** cuando
   todo el grupo ha caído y nadie paga el revivir del grupo en 20 segundos.
5. Cada jugador cobra sus Cenizas (la moneda permanente) y el grupo elige: **otra vez juntos**, en el
   mismo servidor, o volver al Lobby sin deshacer el grupo (ver Seguir juntos en
   [systems.md](systems.md)).

La moneda permanente se gana por lo avanzado, se gane o se pierda la run. Lo que importa es que
siempre haya progresión: una run fallida nunca es tiempo tirado.

**Qué ve quien intenta unirse a mitad de una run:** nadie se une a una run empezada. Quien quiera
jugar con ese grupo espera en el hub a que vuelva.

**Qué pasa si quedan pocos jugadores:** la run sigue mientras quede al menos un jugador en pie,
aunque sea uno solo. Si un jugador abandona la run (se desconecta), las **salas siguientes**
re-escalan la dificultad cooperativa al número de jugadores activos restantes (`HS-03`).

## La sesión

**Lo primero es que la run sea divertida y que se juegue con amigos.** Lo demás la acompaña: la
progresión hace que cada run deje algo, y los Robux solo la aceleran o ayudan al grupo.

El jugador vuelve a una segunda y quinta run por estos motivos:

- **Probar otra build:** empezar todos iguales y recibir elecciones distintas de 1 de 3 hace que
  cada intento combine habilidades activas y pasivas de movimiento de forma diferente.
- **Progresión garantizada:** incluso una run perdida entrega moneda permanente para avanzar en el
  árbol de estadísticas, desbloquear nuevas habilidades y comprar ventajas de run
  ([progression.md](progression.md)).
- **Superar al jefe en grupo:** aprender los patrones de Oh, My y Gon en cada intento hasta
  derrotar juntos a OhMyGon.
- **El grupo sigue armado:** terminar una run no separa a nadie, y repetir es un botón.
- **Algo nuevo después de ganar:** Hazañas, Protocolos de Contención y el Reto semanal
  ([progression.md](progression.md), [systems.md](systems.md)).
