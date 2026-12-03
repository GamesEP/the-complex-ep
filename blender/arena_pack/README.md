# Gothic Medieval Arena Modular 3D Pack (`blender/arena_pack/`)

Paquete modular de **46 archivos `.FBX` triangulados** (más sus 5 archivos `.blend` y renders de revisión en Cycles) modelados en Blender 5.3 para **Roblox Studio** (*The Complex / El Complejo*, vista isométrica/cenital, escala R15/R6).

## Convenciones técnicas
- **Escala:** `1` unidad de Blender = `1` Stud de Roblox (`global_scale = 1.0`, eje `+Y` arriba, `-Z` al frente).
- **Pivotes:** Origen en la **base inferior central `(0, 0, 0)`** en todos los assets para encaje directo sobre el suelo (excepción intencional: `Loot_Chest_Lid.fbx` tiene el pivote exactamente en la **bisagra trasera** `(0, +1.05, 1.50)` para abrirla por script rotando en X).
- **Presupuesto poligonal:** Mallas limpias, bordes biselados, UVs proyectadas en caja (`1:1` para texturas PBR / `SurfaceAppearance`) y trianguladas al exportar. Todos los props oscilan entre **188 y 3,632 triángulos** (muy por debajo del tope de 6,000 tris).
- **Materiales separados por zona (10 slots PBR):**
  `Mat_DarkStone`, `Mat_StoneTrim`, `Mat_RustedIron`, `Mat_AgedBronze`, `Mat_WornWood`, `Mat_CrimsonCloth`, `Mat_CandleWax`, `Mat_BoneIvory`, `Mat_TerracottaClay`, `Mat_EmberGlow`.

## Catálogo de `.FBX` (`blender/arena_pack/fbx/`)

### Set 1 — Estructuras Tácticas y Cobertura (`build_set1_structures.py`)
| Archivo `.fbx` | Triángulos | Descripción |
|---|---:|---|
| `Column_Broken_Square.fbx` | 684 | Columna cuadrada acanalada con basa moldurada, fractura diagonal y varillas de hierro expuestas |
| `Column_Broken_Octagonal.fbx` | 792 | Columna octogonal acanalada con rotura diagonal dentada |
| `Column_Fallen_Drums.fbx` | 532 | Sección de columna caída sobre el suelo |
| `Column_Stone_Fragments.fbx` | 220 | 5 fragmentos sueltos de piedra tallada para bases de columnas |
| `Crypt_Platform_Stepped.fbx` | 396 | Plataforma elevada de cripta con 3 peldaños frontales y moldura perimetral |
| `Sarcophagus_Cross_Intact.fbx` | 660 | Sarcófago de piedra con cruz gótica tallada en relieve |
| `Sarcophagus_Cross_Broken.fbx` | 440 | Sarcófago fracturado con tapa desplazada y bloques caídos |
| `Iron_Fence_Straight.fbx` | 836 | Verja recta de hierro forjado con puntas de lanza (algunas dobladas/rotas) y pilares de piedra |
| `Iron_Fence_Corner.fbx` | 684 | Módulo esquinero de verja de hierro forjado a 90° |
| `Iron_Fence_Gate_Arch.fbx` | 860 | Portón doble arqueado de reja con cruz superior y placa de cerradura |
| `Gothic_Pointed_Arch.fbx` | 1,452 | Arco ojival apuntado grueso con contrafuertes para entradas de oleadas y muros |

### Set 2 — Decoración Perimetral y Verticalidad (`build_set2_perimeter.py`)
| Archivo `.fbx` | Triángulos | Descripción |
|---|---:|---|
| `Banner_Gothic_Long.fbx` | 556 | Estandarte carmesí largo desgarrado con barra de hierro, argollas y escudo heráldico en relieve |
| `Banner_Gothic_Medium.fbx` | 556 | Estandarte carmesí mediano desgarrado |
| `Chain_Hanging_Catenary.fbx` | 3,632 | Cadena gruesa en catenaria de muro a muro con placas y argollas de anclaje |
| `Chain_Hanging_Vertical.fbx` | 2,544 | Cadena vertical colgante con argolla superior y grillete inferior |
| `Pedestal_Gothic.fbx` | 572 | Pedestal rectangular con molduras góticas para estatuas |
| `Statue_Gargoyle_Crouched.fbx` | 944 | Estatua de gárgola agazapada con alas plegadas (pivote en las garras) |
| `Statue_Headless_Knight.fbx` | 1,108 | Estatua de armadura de caballero sin cabeza apoyada en mandoble |
| `Wall_Niche_Ossuary.fbx` | 1,940 | Nicho empotrable arqueado con estantes interiores y cráneos apilados |
| `Wall_Gate_Arched_Bars.fbx` | 524 | Marco arqueado de muro con portón/reja de barrotes metálicos |

### Set 3 — Detalles a Nivel del Suelo (`build_set3_ground.py`)
| Archivo `.fbx` | Triángulos | Descripción |
|---|---:|---|
| `Rug_Ritual_Long.fbx` | 560 | Alfombra ritual larga ultra-fina con bordes irregulares, pliegues y flecos rotos |
| `Rug_Ritual_Wide.fbx` | 560 | Alfombra ritual ancha para altar/pasillo con bordes desgastados |
| `Candles_Cluster_Small.fbx` | 1,070 | Clúster de 5 velas derretidas con gotas de cera y mechas |
| `Candles_Cluster_Large.fbx` | 1,498 | Clúster de 7 velas derretidas de distintas alturas |
| `Candelabra_Standing_3Arm.fbx` | 1,716 | Candelabro alto de pie de hierro forjado de 3 brazos con velas |
| `Rubble_Brick_Mound.fbx` | 808 | Montículo 3D de ladrillos partidos y grava |
| `Floor_Cracked_Slab.fbx` | 440 | Placas finas de piedra agrietada en relieve para romper repetición de baldosas |

### Set 4 — Elementos Dinámicos y Destruibles (`build_set4_dynamic.py`)
| Archivo `.fbx` | Triángulos | Descripción |
|---|---:|---|
| `Barrel_Wood_Intact.fbx` | 788 | Barril de madera con 3 aros de hierro remachados |
| `Barrel_Wood_Broken.fbx` | 664 | Variante rota del barril con duelas abiertas y aro doblado |
| `Barrel_Wood_Fragments.fbx` | 188 | 5 piezas sueltas de madera y hierro para explosión al destruir |
| `Crate_Wood_Intact.fbx` | 1,100 | Caja de carga reforzada con travesaños y esquineras metálicas |
| `Crate_Wood_Broken.fbx` | 396 | Caja de carga reventada |
| `Crate_Wood_Fragments.fbx` | 220 | 5 tablones/esquineras sueltas para destrucción |
| `Amphora_Clay_Tall.fbx` | 388 | Ánfora alta de barro con dos asas |
| `Amphora_Clay_Round.fbx` | 236 | Vasija ancha de barro con collar de bronce |
| `Amphora_Clay_Broken.fbx` | 264 | Vasija cerámica quebrada con fragmentos |
| `Amphora_Clay_Fragments.fbx` | 220 | 5 tiestos curvos de barro para rotura |
| `Brazier_Stone_Square.fbx` | 984 | Brasero cuadrado de piedra sobre pedestal con cesta de hierro y brasas |
| `Floor_Grate_Square.fbx` | 676 | Rejilla cuadrada empotrable con marco de piedra y barrotes desgastados |
| `Loot_Chest_Base.fbx` | 888 | Base del cofre de saqueo con bandas metálicas, asas y cerradura |
| `Loot_Chest_Lid.fbx` | 880 | Tapa arqueada separada con pivote en la bisagra trasera |
| `Loot_Chest_Complete.fbx` | 1,768 | Cofre completo con `Loot_Chest_Base` y `Loot_Chest_Lid` como mallas separadas articulables |

### Set 5 — Hitos de la Arena (`build_set5_landmarks.py`)
| Archivo `.fbx` | Triángulos | Descripción |
|---|---:|---|
| `Obelisk_Runic.fbx` | 1,200 | Obelisco Rúnico: fuste ahusado sobre zócalo escalonado. Las runas son una segunda malla, `Obelisk_Runic_Glow`, con el mismo pivote: en Studio ponerle `Material = Neon` y color carmesí |
| `Mourner_Statue.fbx` | 2,560 | La Plañidera: estatua encapuchada con alas plegadas que sostiene un incensario encendido |
| `Confessional_Ruined.fbx` | 1,248 | Confesionario en Ruinas: tres cabinas de madera, puerta colgando de una bisagra, celosías y techo partido |
| `Wave_Elevator.fbx` | 5,864 | Elevador de Oleadas: pórtico de madera con poleas, engranaje de manivela y jaula de hierro encadenada |

Posiciones en la arena: `ARENA_SHARED_PROPS` (Set 5) en `src/server/features/world/ArenaDressing.luau`; sus cascos de
colisión, en `LANDMARK_OBSTACLES` de `src/shared/core/Config/World.luau`. El obelisco va siempre en el centro.

## Regeneración
```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/arena_pack/build_set1_structures.py
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/arena_pack/build_set2_perimeter.py
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/arena_pack/build_set3_ground.py
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/arena_pack/build_set4_dynamic.py
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/arena_pack/build_set5_landmarks.py
```
