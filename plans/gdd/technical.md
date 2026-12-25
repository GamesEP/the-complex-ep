# Restricciones técnicas

Status: agreed

| | |
|---|---|
| Jugadores por grupo | 1 a 4 (`Config.PARTY_MAX_PLAYERS`). Se puede jugar solo. |
| Lugares | Un universo con **dos places**: el **Lobby** (el hub; place de inicio) y el **Run** (donde el grupo pelea). Cada place tiene su propio cableado, su propio mundo y sus propios controles sobre un único `src/`. Ver [docs/places.md](../../docs/places.md). |
| Jugadores por servidor | Dos tipos de servidor, uno por place. **Lobby (hub)**: 24 jugadores (`Config.HUB_MAX_PLAYERS`), todos a la vista (`RP-27`). **Run**: un servidor privado reservado por run, con solo ese grupo (1 a 4). |
| Plataformas | PC, móvil y consola. Las tres tienen que poder jugar una run completa. |
| Entrada | Teclado y ratón (dirección de movimiento o apuntado opcional con cursor), solo teclado (`WASD` + `J/K/L` + `U/I/O`), táctil y mando. Ninguna mecánica de juego ni ventaja de alcance puede existir en una sola plataforma; en táctil y mando se usa siempre dirección de movimiento + asistencia en cono de 120°. |
| Cámara | Isométrica, desde arriba, fija en diagonal. Se ve a todo el grupo y a la horda a la vez. |
| Streaming | **Off** (`StreamingEnabled = false`). Las salas son cerradas y acotadas, así que la planta cabe en memoria y se evita que paredes, obstáculos o spawns desaparezcan durante el movimiento rápido. |
| Controles del Lobby | **Sin diseñar todavía.** El Lobby usa los controles de personaje por defecto de Roblox como marcador de posición; los esquemas de control de combate (fila Entrada) solo existen en el Run. |
| Idiomas | **Español** (idioma de origen) e **inglés**, elegido solo por el idioma de la cuenta de Roblox. Ver [Idiomas](#idiomas). |
| Persistencia | Las Cenizas, lo comprado con ellas, lo comprado con Robux que aún no se gastó y las preferencias de control. Nada de lo ganado dentro de una run se guarda. Lista completa en [progression.md](progression.md). El perfil cruza dos places: el Lobby lo guarda y lo suelta antes de que el Run lo cargue. |

## Idiomas

El juego se publica en dos idiomas: **español**, en el que se escribe todo, e **inglés**.

- **Cuál se ve:** si el idioma de la cuenta de Roblox empieza por `es`, español; con cualquier otro,
  inglés. No hay un ajuste de idioma dentro del juego.
- **Qué se traduce:** todo lo que lee el jugador: habilidades, cartas de mejora, salas, enemigos,
  protocolos, bendiciones, Hazañas, nodos del árbol, armas, la prueba semanal y todas las pantallas.
  La moneda es **Cenizas** en español y **Ashes** en inglés.
- **Qué no se traduce:** los nombres propios (**The Complex** y los jefes **Oh**, **My**, **Gon** y
  **OhMyGon**), los nombres de los jugadores y las herramientas de desarrollo.
- **Un grupo puede mezclar idiomas:** cada jugador lee el suyo, también en los avisos sobre lo que
  hizo otro. Por eso el servidor nunca envía una frase hecha: envía qué pasó y con qué datos, y cada
  cliente escribe la frase.
- **Números:** se escriben como en cada idioma: `2.000` y `1,6 s` en español, `2,000` y `1.6 s` en
  inglés. Los valores son los mismos.

Cómo está hecho y cómo se añade un texto: [docs/localization.md](../../docs/localization.md).

## Presupuesto de rendimiento

Como el juego incluye móvil, el presupuesto se mide en el móvil más débil que queramos soportar,
no en PC.

| | |
|---|---|
| Máximo de enemigos activos simultáneos | 32 (`Config.MAX_ACTIVE_ENEMIES`) |
| Objetivo de rendimiento en móvil | 30 FPS estables (mínimo en gama baja) |
| Objetivo de rendimiento en PC | 60 FPS estables |

## Lo que deliberadamente no soportamos

- **Mecánicas o habilidades exclusivas de PC (como lanzar zonas a distancia con el cursor):**
  aunque PC ofrece esquemas opcionales de apuntado con ratón y solo teclado, el combate, los
  alcances (ej. *Santuario* siempre a los pies del jugador) y la elección 1 de 3 siguen siendo igual
  de jugables en móvil, consola y PC.
- **Unión a mitad de una run:** nadie entra a una run empezada; quien quiera sumarse espera en el
  hub.
- **Mundo abierto o streaming dinámico de mapas:** la acción transcurre en salas cerradas.
- **Primera persona o VR:** el juego se diseña exclusivamente para cámara isométrica.
