# Alcance

Status: agreed

## El corte jugable más pequeño

Estado: completado. Se programó, se amplió más allá de lo planeado y se jugó y ajustó en Studio
durante la fase 1 del [roadmap](../roadmap.md) (`VS-04`, `VS-08`). Cómo está hecho:
[docs/combat.md](../../docs/combat.md).

Solo combate. Sirve para responder una pregunta antes de construir nada alrededor: **¿pelear en
The Complex es divertido y se siente rápido?** Si no lo es, ningún hub, árbol ni jefe lo arregla.

Lo que se planeó:

- Un jugador, una sala, con cámara isométrica.
- Movimientos básicos: correr, saltar, dash y ataque básico con combo. Son lo que este corte
  pone a prueba, porque son lo que define la alta velocidad.
- 1 habilidad: el ataque giratorio.
- 3 tipos de enemigo: cuerpo a cuerpo, a distancia y explosivo (hoy Centinela, Cazador y Detonante).
- Vida del jugador y de los enemigos; si el jugador muere, la sala se reinicia.
- Controles de teclado y ratón, táctil y mando desde el principio, porque añadirlos después
  obliga a rehacer los controles.

Lo que se añadió después, durante el desarrollo del corte:

- **Kit del jugador:** ataque cargado de 0,8 s, bloqueo con ventana de parry (aturde a los cuerpo a
  cuerpo y devuelve los disparos), apuntado con "pegado" al objetivo y un pequeño avance al atacar.
- **3 habilidades intercambiables** en lugar de 1: Giro, Stinger y Over Drive (ver
  [systems.md](systems.md)).
- **4 tipos de enemigo** en lugar de 3: se sumó el Coloso (el agarrador), y Centinelas y Cazadores
  tienen variantes por arma con ataques propios (ver [content.md](content.md)). 5 oleadas.
- **Recompensas en la sala:** los enemigos sueltan curación o buffs temporales de daño y velocidad
  (el de velocidad permite el dash doble), y aparece periódicamente un escudo de defensa. No son
  las mejoras de 1 de 3 de la run: duran segundos y no se eligen.
- **Presentación:** la arena industrial, modelos con animaciones, sonidos, música y tonemapping.
- **3 clases de prueba** (Tanque, Daño y Apoyo) elegidas en una pantalla al empezar, cada una con
  sus estadísticas, arma, 3 habilidades y pasiva. Se retiraron en `VS-01` para cumplir el pilar 1
  (todos empiezan iguales): sus habilidades pasaron al pool de mejoras de 1 de 3 y la pantalla de
  elección quedó como pantalla de inicio de run (ver Inicio de run y Dificultad en
  [systems.md](systems.md)).

Sigue fuera de este corte: hub, grupos, plantas, mejoras de 1 de 3, jefes, moneda, Robux y
guardado.

En el corte las tres habilidades están disponibles desde el principio para poder probarlas. En la
run completa no será así: se elige 1 de 3 al empezar y las demás llegan como mejoras al limpiar
salas (Combate y Mejoras de run en [systems.md](systems.md)), que es lo que pide el pilar 1.

**Open:** los números de todo el kit (recargas, radios, daños). No bloquean nada: se ajustan
jugando en Studio.

## v1

Lo que se publica:

- Hub con lista de jugadores, grupos abiertos y privados.
- Run en servidor privado: 5 plantas × 5 salas.
- Combate completo y los seis tipos de enemigo.
- Elección de 1 de 3 al empezar y al limpiar salas, con cola.
- Jefe OhMyGon: Oh, My y Gon por separado, y la fusión de dos fases en la planta 5.
- Revivir entre compañeros y revivir del grupo por 10 Robux.
- Moneda permanente (Cenizas), árbol de estadísticas de 42 nodos, habilidades desbloqueables y
  ventajas de run ([unlocks.md](unlocks.md)).
- Seguir juntos: jugar otra vez con el mismo grupo y volver juntos al Lobby.
- Hazañas, Protocolos de Contención y Reto semanal.
- Robux sencillo: revivir del grupo, bendiciones de grupo para una run e impulso personal de Cenizas
  ([progression.md](progression.md)). Nunca se venden Cenizas ni nada permanente.
- PC, móvil y consola.

## Fuera de la v1, a propósito

Va a la fase 4:

- Cosméticos: se venderán cuando el juego tenga jugadores que los quieran; antes es trabajo de
  arte que no prueba si el juego funciona.
- Las dos tiendas del Lobby, que hasta entonces están cerradas, y los objetos para llevar a la run.
  **Open:** esos objetos chocan con el pilar 1, que descarta depender de equipo traído de fuera. Hay
  que decidirlo antes de diseñarlos.
- Invitar a gente que no está en el mismo servidor del Lobby.
- Las otras seis habilidades nuevas, de tres en tres.

## Hitos

El estado de cada tarea está en el [roadmap](../roadmap.md): `[x]` hecho y verificado, `[~]` hecho
pero sin verificar todavía en Studio, `[ ]` sin hacer.

| | |
|---|---|
| Corte jugable | Un jugador limpia una sala contra 2-3 tipos de enemigo en PC, móvil y mando. *(Completado)* |
| Una planta | 5 salas seguidas en orden fijo con elección de 1 de 3 sin pausa y el jefe Oh en la sala 5 (`RunFlow`, `RunDirector`, `UpgradePool`, `UpgradeService`, `UpgradeChoice`, `RunResult`). *(Hecho en la fase 1 del roadmap y verificado en Studio con teclado y ratón y con móvil emulado, con todo el audio subido (`VS-07`); falta la prueba con un mando físico, `VS-09`)* |
| Run en solitario | 5 plantas × 5 salas aleatorias, 5 arenas `.rbxmx`, los 6 arquetipos de enemigo y los 4 jefes (Oh, My, Gon y OhMyGon de 2 fases). La planta 1 es de calentamiento y no tiene jefe, así que Oh pasa a la sala 5 de la planta 2. *(Completado, con el ritmo y el balance revisados en Studio en `HS-21`)* |
| Grupos | Hub (`ComplexHub`), lista en vivo, grupos abiertos/privados (1–4), dos places (Lobby y Run) con teletransporte a un servidor privado reservado, y Run abierto solo en Studio jugable por sí mismo, Abatido y revivir aliado de 5 s con escalado cooperativo. *(Implementado y con `make check` en verde; falta la prueba con varios clientes en Studio: las filas `[~]` de `HS-22` a `HS-30` y el pase final `HS-32`. El viaje entre places está probado con un jugador en la experiencia de pruebas; falta con dos o más, ver [docs/places.md](../../docs/places.md))* |
| v1 | Progresión permanente y guardado, seguir juntos, motivos para volver y Robux sencillo. *(En marcha: es la fase 3 del roadmap, `RP-01`–`RP-38`. Hechos el diseño, las reglas puras de progresión y el guardado del perfil en los dos places; aún nada da ni gasta Cenizas)* |
