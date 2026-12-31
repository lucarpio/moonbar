# Moonbar

Addon ligero **solo para Rogue** en **World of Warcraft: Forever** (`Interface: 16001`) que oculta los puntos de combo rojos del `TargetFrame` y dibuja **5 lunas crecientes** plateadas/violetas brillantes (alineadas horizontalmente sobre la barra del enemigo o en el arco clásico alrededor del retrato), además de estilizar la barra de Energía en tono violeta cósmico con brillo y chispa.

## Características

- **Solo Rogue:** En cualquier otra clase no se engancha a ningún frame de Blizzard ni registra eventos de combate/unidad.
- **Dos modos de posición (`MoonbarComboArc`):**
  - **`Above Bar` (por defecto):** Las 5 lunas alineadas **horizontalmente** de izquierda a derecha justo encima de la barra de nombre/vida del enemigo (`TargetFrame`), con sliders de *Vertical Offset*, *Horizontal Offset* y *Moon Spacing*.
  - **`Around Portrait`:** Las 5 lunas en un **arco circular dinámico alrededor del retrato** cuyo radio y ángulo se expanden automáticamente al crecer el tamaño de las lunas para evitar superposiciones. En este modo los sliders *Vertical Offset*, *Horizontal Offset* y *Moon Spacing* quedan desactivados.
- **Lunas suaves a cualquier tamaño y animadas:**
  - Oculta los puntos rojos nativos (`ComboFrame`, `ComboPoint1..5`, `RogueComboPointBarFrame`, `ComboPointPlayerFrame`) usando `SetAlpha(0)` + texturas invisibles con hooks protegidos (cero *taint* en combate).
  - Incluye 3 niveles de textura prefiltrados (**`128x128`**, **`64x64`** y **`32x32`** BGRA `.tga` generados desde el render `1024x1024` de Nano Banana) con filtrado `TRILINEAR` y sin *pixel grid snapping* para evitar pixelación incluso en tamaños pequeños.
  - Al seleccionar un enemigo atacable muestra las 5 lunas oscuras con borde metálico plateado y las enciende de izquierda a derecha con **fade-in suave + pop de escala + destello estelar** (y **fade-out suave** al gastar puntos).
  - Compatible con *Secret Values* del cliente 12.0 / Forever (respaldo leyendo `Highlight:IsShown()`).
- **Barra de Energía violeta cósmica con glow y chispa:**
  - Nebulosa de alto contraste (`Media/EnergyFill.tga`) + capa de brillo aditivo (`Media/EnergyGlow.tga`) sobre fondo obsidiana-violeta.
  - Chispa vertical brillante (`Media/EnergySpark.tga`) sobre el borde derecho de `GetStatusBarTexture()` sin aritmética sobre valores protegidos y sin recorte al 100%.
  - Restaura el aspecto nativo si el recurso deja de ser Energía (p. ej. vehículos) y vuelve a aplicar el tema al regresar.
- **Menú de configuración (`/moonbar` o `/mb`):**
  - Sliders horizontales, checkboxes, selector de posición (`Above Bar` / `Around Portrait`) y botón de cierre **100% propios** (sin depender de plantillas XML ausentes en 12.0 / Forever).
- **Compatible con Skycoat:** No mueve, redimensiona ni reancla `PlayerFrame`, `TargetFrame` ni `ManaBar`.

## Instalación (WoW Forever)

1. Copia (o haz *junction* de) la carpeta `moonbar` dentro de:
   ```text
   World of Warcraft\_forever_\Interface\AddOns\moonbar
   ```
2. Reinicia el juego o ejecuta `/reload`.

## Comandos (`/moonbar` o `/mb`)

- `/moonbar` o `/moonbar config` — Abre/cierra la ventana de configuración.
- `/moonbar layout <bar|portrait>` — Cambia entre fila horizontal sobre la barra o arco alrededor del retrato.
- `/moonbar preview` — Activa/desactiva una vista previa de **4/5 lunas** (funciona incluso sin objetivo seleccionado, fuera de combate).
- `/moonbar scale <0.6-2.0>` — Ajusta el tamaño de las lunas.
- `/moonbar offset <x> <y>` — Ajusta el desplazamiento horizontal y vertical en modo `bar`.
- `/moonbar spacing <14-68>` — Ajusta la separación entre lunas en modo `bar`.
- `/moonbar energy <#RRGGBB>` — Cambia el color de la barra de Energía.
- `/moonbar glow <#RRGGBB>` — Cambia el color del halo de las lunas.
- `/moonbar moon <#RRGGBB>` — Cambia el tinte de las lunas activas.
- `/moonbar spark` — Activa/desactiva la chispa vertical de la barra de Energía.
- `/moonbar pulse` — Activa/desactiva el pulso suave del halo lunar.
- `/moonbar empty` — Muestra/oculta las 5 lunas oscuras al tener un objetivo atacable con 0 puntos.
- `/moonbar reset` — Restaura la configuración por defecto.
- `/moonbar help` — Muestra la lista de comandos.

## Pruebas offline

```bash
luac -p Compat.lua Database.lua EnergyBar.lua ComboMoons.lua Config.lua Core.lua tests/run_tests.lua
lua tests/run_tests.lua
```
