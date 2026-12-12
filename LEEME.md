# Reelbit

**Español** · [English](README.md)

Guarda los últimos segundos de una partida con **F8**, recorta la jugada y exporta una copia para compartirla. Reelbit funciona en el escritorio de Linux y guarda los archivos en tu equipo.

Mientras la captura está activa, GPU Screen Recorder mantiene una repetición en RAM. Cuando se llena el búfer, el vídeo nuevo sustituye al más antiguo. Si has elegido un minuto y pulsas F8 a los 20 segundos de empezar, obtendrás esos 20 segundos. Puedes cerrar la galería y seguir grabando.

[Instalación](#instalación) · [Primer clip](#primer-clip) · [Audio](#audio) · [Editor](#editor) · [Temas e idioma](#temas-e-idioma) · [Ayuda](#ayuda)

## Instalación

Reelbit está pensado para **CachyOS con Hyprland en Wayland, PipeWire y una GPU NVIDIA**. La captura usa H.264 por hardware a través del portal del escritorio. Comprueba que tu controlador permite grabar con la GPU. La compatibilidad con otras configuraciones está por verificar.

### Dependencias

Si ya tienes Hyprland y PipeWire funcionando, comprueba los paquetes de la tabla antes de compilar. Los nombres corresponden a CachyOS.

| Uso | Paquetes y herramientas |
| --- | --- |
| Compilación | Rust con soporte para la edición 2024, Cargo, compilador C++ y `pkgconf` |
| Interfaz y vídeo | `qt6-base`, `qt6-declarative`, `qt6-svg`, `qt6-multimedia`, `qt6-multimedia-ffmpeg`, `ffmpeg` y `ttf-fira-sans` |
| Pantalla y audio | `xdg-desktop-portal-hyprland`, `pipewire`, `pipewire-audio`, `pipewire-pulse`, `wireplumber` y `libpulse` |
| Integración con el escritorio | `xdg-user-dirs`, `grim`, `wl-clipboard`, `glib2`, `libnotify` y `sound-theme-freedesktop` |
| Instalador | `bash`, `pacman`, `curl`, `libarchive`, `coreutils`, `desktop-file-utils` y systemd de usuario |

Usa Qt 6.6 o posterior. El paquete opcional `noise-suppression-for-voice` añade el filtro de ruido del micrófono.

### Compilar y abrir

Descomprime el proyecto y abre una terminal en la carpeta que contiene [Cargo.toml](Cargo.toml). Ejecuta el instalador con tu usuario, sin `sudo`.

```bash
bash ./install.sh
~/.local/bin/reelbit
```

El [instalador](install.sh) compila la aplicación, consulta a pacman la ubicación del paquete `gpu-screen-recorder`, comprueba su SHA-256 y extrae el grabador en tu directorio personal. También instala el acceso al lanzador y las unidades de systemd. Necesitas conexión para descargar las dependencias que falten. La instalación deja la captura apagada y respeta tu configuración de Hyprland.

### Activar F8 y F9 en Hyprland

1. Abre Reelbit una vez para generar `~/.config/reelbit/hyprland.lua`.
2. Añade el contenido de [reelbit.lua](reelbit.lua) **una sola vez** a un archivo Lua que cargue Hyprland. En ML4W puede ser `~/.config/hypr/custom.lua`. El fragmento carga los atajos y centra la ventana en modo flotante.
3. Si actualizas desde una versión con un enlace directo de F8 a `reelbit --save`, retira ese enlace antiguo para evitar duplicados. Ejecuta `hyprctl reload`.

En **Ajustes → Atajos** puedes cambiar las teclas, usar combinaciones con modificadores o asignar botones laterales del ratón. Pulsa **Esc** para cancelar. Reelbit regenera el archivo de atajos y recarga Hyprland cuando cambian. Haz los cambios permanentes desde la aplicación.

## Primer clip

1. Abre **Reelbit** desde el lanzador. Pulsa **Ctrl+,** para abrir **Ajustes → Captura**. Los valores iniciales son 30 segundos, 1080p y 60 FPS.
2. En **Audio**, comprueba qué se va a grabar. De entrada se escucha la salida predeterminada del PC y el micrófono está apagado.
3. Pulsa **Activar captura** y elige un monitor en el selector de Hyprland. Marca **Remember this choice** si quieres reutilizarlo y el portal ofrece esa opción.
4. Espera a que aparezca **Grabando**. Tras la jugada, pulsa **F8** o usa **Guardar clip**. Abre **Clips** para reproducir el resultado.
5. Pulsa **F9** para guardar una imagen PNG del monitor que tiene el foco y copiarla al portapapeles. La encontrarás en **Capturas**. F9 funciona incluso con la grabación de vídeo apagada.

El botón de carpeta abre la biblioteca. Por defecto está en la subcarpeta `Reelbit` del directorio de vídeos XDG. Puedes consultar la ruta con `xdg-user-dir VIDEOS`.

> [!IMPORTANT]
> La captura puede incluir otras ventanas visibles y el audio de las salidas elegidas. Para terminarla pulsa **Detener**. Guarda antes cualquier jugada pendiente, porque detener o reiniciar el grabador vacía el búfer.

## Calidad y espacio

![Ajustes de captura con 30 segundos a 1080p, 60 FPS y una estimación de 45 MB](docs/images/capture-es.png)

Elige **15, 30, 60, 120 o 300 segundos** de repetición. La resolución es un máximo. Si el monitor es más pequeño, Reelbit conserva su tamaño.

| Resolución máxima | Auto a 30 FPS | Auto a 60 FPS | Vídeo de 1 minuto a 60 FPS |
| --- | ---: | ---: | ---: |
| 720p | 3 Mbps | 6 Mbps | ≈ 45 MB |
| 1080p | 6 Mbps | 12 Mbps | ≈ 90 MB |
| 1440p | 11 Mbps | 22 Mbps | ≈ 165 MB |

En **Tasa de vídeo**, mueve el deslizador para fijar entre **1 y 100 Mbps**. El valor manual se mantiene aunque cambies los FPS o la resolución. Para estimar el tamaño del vídeo en MB, multiplica los Mbps por los segundos y divide entre ocho. El audio, el contenedor y el codificador influyen en el tamaño final.

El icono de disco abre **Ajustes → Biblioteca**. Verás el espacio libre de la unidad donde guardas los clips, el tamaño de la biblioteca y la caché por separado. La lectura se actualiza al cambiar la biblioteca y cada 15 segundos con la ventana activa. El espacio disponible excluye las reservas del sistema.

> [!WARNING]
> **Sin límite** es la opción inicial. Si eliges 25, 50, 100, 200 o 500 GB, al guardar un clip o una captura Reelbit elimina los archivos más antiguos **sin pasar por la papelera**. Protege los favoritos y el archivo recién guardado, aunque juntos superen el límite. La caché queda fuera de este cálculo. Si falla la lectura del índice de favoritos, se omite la limpieza.

## Audio

En **Ajustes → Audio** elige por separado **Sonido del PC** y **Micrófonos**.

| Quiero grabar | Sonido del PC | Micrófonos |
| --- | --- | --- |
| Lo que suena en la salida habitual | Predeterminado | Nada |
| Todas las salidas y mi voz | Todo | Predeterminado |
| Solo mi voz | Nada | Elegir → marca tu micrófono |
| Una salida concreta y una interfaz de audio | Elegir → marca la salida | Elegir → marca la entrada |
| Vídeo en silencio | Nada | Nada |

**Todo** incluye las salidas que conectes durante la partida. Para editar el juego y el chat por separado, dirige cada aplicación a una salida distinta, marca ambas con **Elegir** y activa **Pistas separadas**. Si ambas aplicaciones ya suenan por la misma salida, se grabarán juntas.

- Las ruedas ajustan el nivel grabado entre 0 y 150 %. Haz doble clic para volver al 100 %. El volumen que oyes en el escritorio se mantiene.
- **Reducir ruido** aplica RNNoise al micrófono elegido. Si se corta el principio de las frases, prueba una intensidad menor.
- **Buscar dispositivos** actualiza la lista. Si cambias de salida predeterminada mientras hay una mezcla activa, puede que tengas que reiniciar la captura.
- Si el botón dice **Aplicar y reiniciar**, guarda antes con F8. Esto puede pasar al cambiar las fuentes, activar el filtro o ajustar por primera vez el volumen de una fuente que se grababa directamente.

## Galería

Arrastra un vídeo o una imagen a la ventana o pulsa **Ctrl+O** para importar una copia. Pasa el ratón por una miniatura para ver una vista previa sin sonido. **Ctrl+F** busca por hora, juego o nombre de archivo.

Al guardar con un atajo, Reelbit consulta la ventana activa de Hyprland para identificar el juego. Reconoce ventanas de Steam, gamescope y aplicaciones a pantalla completa. Las carátulas proceden de la caché local de Steam. Si guardas desde la propia ventana de Reelbit, el clip puede quedar sin juego asociado.

Con **Ctrl+clic** puedes seleccionar varios archivos. **Ctrl+A** selecciona los visibles, **Esc** cancela la selección y **Supr** pide confirmación para enviarlos a la papelera del escritorio. Haz clic derecho para renombrar, copiar o marcar favoritos. En **Ajustes → Biblioteca** puedes desactivar el sonido y las notificaciones de guardado.

## Editor

Abre un clip, sitúa el cabezal donde empieza la jugada y pulsa **I**. Busca el final y pulsa **O**. También puedes arrastrar los extremos de la selección. **Guardar recorte** genera una copia MP4 en H.264 y deja el original intacto.

| Tecla | Acción |
| --- | --- |
| **Espacio** | Reproducir o pausar |
| **←** / **→** | Retroceder o avanzar 0,1 segundos |
| **I** / **O** | Marcar el inicio o el final |
| **Ctrl+S** | Guardar el recorte |
| **Ctrl+Mayús+S** | Abrir Compartir |
| **F2** | Renombrar el clip |
| **Esc** | Cerrar Compartir o volver a la galería |

Con varias pistas, pulsa el altavoz de cada una para escucharla y ajusta su volumen entre 0 y 200 %. **Guardar recorte** y **Original** sin límite de tamaño conservan las pistas separadas. Un MP4 vertical o con límite de tamaño las mezcla en una sola.

En **Compartir**, elige **Original**, **Vertical 9:16** o **GIF**. Para vídeo vertical, arrastra el marco al área que quieras conservar. Los GIF se exportan sin audio a 15 FPS y duran como máximo 20 segundos. En MP4 puedes limitar el archivo a 10, 50 o 500 MB. Si no cabe, acorta la selección o aumenta el límite.

**Copiar al terminar** deja el archivo en el portapapeles para pegarlo donde quieras. Reelbit no sube tus clips a ningún servicio.

## Temas e idioma

![Editor de temas con Océano seleccionado, muestras de color y botones de importación y exportación CSS](docs/images/themes-es.png)

En **Ajustes → Idioma** puedes elegir Español, English, Français o Deutsch. Los diálogos nativos pueden seguir el idioma del sistema. Los cambios de idioma y tema se aplican sin reiniciar la captura.

En **Ajustes → Temas**, elige Original, Claro, Océano o Ciruela. Pulsa un color o ajusta las esquinas para crear una copia en **Personal**. **Guardar** conserva el cambio y **Descartar** o **Esc** recuperan el aspecto anterior. Si pierdes el contraste, pulsa **Ctrl+Mayús+R** dentro de Ajustes para volver a Original.

**Exportar CSS** guarda la paleta en un archivo nuevo. Expórtala antes de reemplazar tu diseño personal. Con **Importar CSS** puedes abrir [Bosque.css](themes/Bosque.css) o cambiar solo algunas variables del tema actual.

```css
:root {
  --marker: #78d5bf;
  --radius: 6px;
}
```

Reelbit admite archivos CSS locales de hasta 64 KiB con un bloque `:root`, comentarios y colores `#RRGGBB`. Solo interpreta las variables de la tabla. Si editas el archivo, vuelve a importarlo.

| Variables | Elementos |
| --- | --- |
| `--bg`, `--raised`, `--sunk` | Fondo, paneles y campos |
| `--hover`, `--lift`, `--line` | Paso del ratón, selección y bordes |
| `--text`, `--muted`, `--faint` | Texto principal, secundario y atenuado |
| `--paper`, `--ink` | Fondo y texto del botón principal |
| `--marker`, `--tally` | Acento y estado de grabación |
| `--radius` | Radio de las esquinas, de `0px` a `16px` |

## Segundo plano y barra

Activa **Ajustes → Captura → Empezar al iniciar sesión** para futuras sesiones. [reelbit.timer](reelbit.timer) inicia [reelbit.service](reelbit.service) unos ocho segundos después de activarse `hyprland-session.target`. La galería permanece cerrada. La primera vez puede aparecer el selector de pantalla.

Para desactivar el inicio automático y detener también la captura actual, guarda antes cualquier clip pendiente y ejecuta lo siguiente.

```bash
systemctl --user disable --now reelbit.timer
systemctl --user stop reelbit.service
```

**Integración opcional con Minimal Bar.** [bar.py](integration/bar.py) está pensado para una configuración concreta de Quickshell. Si coincide con la tuya, haz una copia de `shell.qml` antes de ejecutar `python3 integration/bar.py /ruta/a/shell.qml`. El icono abre o enfoca Reelbit. El punto rojo indica que hay vídeo activo, el amarillo que el grabador espera señal y el gris que está detenido.

## Ayuda

| Problema | Qué comprobar |
| --- | --- |
| F8 no guarda | Confirma que aparece **Grabando**. Prueba `~/.local/bin/reelbit --save`. Si funciona, revisa la carga de [reelbit.lua](reelbit.lua) y los atajos duplicados. |
| Se graba otro monitor | Detén la captura, pulsa **Ajustes → Captura → Monitor → Elegir otro** y vuelve a activarla. |
| El clip no tiene voz | Comprueba la entrada en **Audio**. Si hay pistas separadas, escucha cada una en el editor. Algunos reproductores solo reproducen la primera. |
| La captura no arranca | Comprueba el portal de Hyprland, PipeWire y el controlador gráfico. Consulta el registro con los comandos siguientes. |
| Falló tras actualizar FFmpeg | Con el sistema actualizado, vuelve a ejecutar `bash ./install.sh` para renovar el grabador local. |

```bash
systemctl --user status reelbit.service reelbit.timer
journalctl --user -u reelbit.service -b -n 80 --no-pager
```

### Archivos locales

| Ruta | Contenido |
| --- | --- |
| `~/.config/reelbit/capture.json` | Captura, audio, atajos, límites, idioma y tema |
| `~/.config/reelbit/library.json` | Favoritos, juegos y nombres de pistas |
| `~/.config/reelbit/hyprland.lua` | Atajos generados |
| `~/.config/reelbit/screen.token` | Permiso del portal para recordar la pantalla. Mantenlo privado. |
| `~/.cache/reelbit/` | Miniaturas, metadatos y líneas de tiempo |
| `~/.local/share/reelbit/` | Interfaz, grabador y licencias instaladas |

## Desarrollo

El núcleo está escrito en Rust. Qt Quick dibuja la interfaz, Qt Multimedia reproduce los clips y FFmpeg genera las miniaturas y exportaciones. El exportador intenta usar NVENC y puede recurrir a libx264.

- [main.rs](src/main.rs) coordina la ventana, el servicio y la petición de guardado. [keys.rs](src/keys.rs) genera los atajos.
- [audio.rs](src/audio.rs) prepara las mezclas de PipeWire. [library.rs](src/library.rs) gestiona la biblioteca y [media.rs](src/media.rs) procesa los archivos.
- [Main.qml](ui/Main.qml) contiene la galería y [Editor.qml](ui/Editor.qml) el recortador. [SettingsSheet.qml](ui/SettingsSheet.qml) gestiona la vista previa de ajustes.
- [Theme.qml](ui/Theme.qml), [ThemePanel.qml](ui/ThemePanel.qml) y [appearance.rs](src/appearance.rs) definen los temas y el formato CSS.
- En [translations.json](src/translations.json) cada clave en español tiene tres traducciones en orden inglés, francés y alemán. Conserva los marcadores `%1` y `%2`. La tabla se incluye al compilar y se comparte con [I18n.qml](ui/I18n.qml).

Desde la raíz del proyecto puedes ejecutar las pruebas y abrir la interfaz local.

```bash
QMAKE=qmake6 cargo test --release --locked
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests
QMAKE=qmake6 cargo run --release --locked -- --dev
```

`--dev` carga los QML del proyecto y sigue usando tus preferencias. Para probar con otra biblioteca, define `REELBIT_LIBRARY` en el proceso correspondiente. La captura real necesita una sesión gráfica y permiso del portal. La prueba de mezcla en vivo requiere dispositivos de prueba aislados y se omite por defecto.
