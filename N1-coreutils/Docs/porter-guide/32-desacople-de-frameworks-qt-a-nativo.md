# Módulo 32: Desacople de Frameworks GUI Pesados (Qt6 → Nativo / SDL2 + OpenGL + FreeType2)

Los módulos 01 a 13 cubren el porteo entre sistemas operativos (OpenBSD/UNIX → Windows). Este módulo documenta un problema distinto pero gobernado por las mismas leyes de bajo nivel: **arrancar un framework GUI monolítico (Qt6) de una aplicación C++ existente** y sustituirlo por primitivas nativas/POSIX, OpenGL directo y FreeType2.

Todo lo que sigue nace de dos casos reales: [`sioyek-qtless`](https://github.com/5hif7y/sioyek-qtless) (desacople de Qt6 en Sioyek, ~12k líneas en `main_widget.cpp`) y el antecedente `sxiv-sin-xftlib` (eliminación de `libXft` en `sxiv` usando FreeType2 directo).

> **La lección transversal (continuación del Módulo 10):** lograr que un proyecto compile con `ldd | grep -i qt` vacío demuestra que eliminaste la dependencia de enlazado, **no** que la aplicación siga funcionando. Un shim de compatibilidad con stubs silenciosos puede hacer pasar el build mientras deja inertes los timers, los diálogos, el guardado de config y todo el dibujado de overlays.

---

## 1. Fase de Auditoría: Taxonomía del Acoplamiento

Antes de tocar una sola línea de código ni borrar `find_package(Qt6)`, hay que censar **dónde y para qué** se usa el framework. En aplicaciones C++ maduras, casi siempre aparece la misma distribución: el núcleo de negocio es agnóstico, y el framework solo está pegado en los bordes y en tipos de conveniencia (`QString`, `QVector`).

### 1.1. Censo mecánico de dependencias

```bash
# 1. Qué módulos del framework pide el build system
grep -rn "find_package\|Qt6::\|Qt5::\|AUTOMOC\|AUTORCC\|AUTOUIC" CMakeLists.txt

# 2. Qué cabeceras incluye cada unidad de compilación
grep -rn "#include <Q\|#include <q" src/ pdf_viewer/

# 3. Dependencias reales del binario actual (línea base)
ldd /usr/bin/sioyek | grep -i qt | wc -l
readelf -d /usr/bin/sioyek | grep NEEDED
```

### 1.2. Clasificación en 5 capas (orden de ataque)

Dividir el código en estas cinco categorías define el orden de migración de menor a mayor riesgo:

| Capa | Qué incluye | Estrategia | Prioridad |
| :--- | :--- | :--- | :---: |
| **1. Subsistemas desechables** | QML / `QQuickWidget`, módulos móviles (`touchui`), TTS opcional | Aislar y sacar del árbol de compilación de escritorio | 1º |
| **2. Utilidades, I/O y OS** | Paths, hashing, JSON, UUID, IPC, procesos, timers | Reemplazo directo por C++20 STL, POSIX y librerías ya enlazadas | 2º |
| **3. Ventana, GPU y eventos** | `QMainWindow`, `QOpenGLWidget`, `QKeyEvent`, event loop | Capa HAL (`PlatformWindow` sobre SDL2 o X11/GLX/EGL + `libepoxy`) | 3º |
| **4. Texto y barra de estado** | `QPainter`, `QFont`, `QLabel`, `QHBoxLayout` | FreeType2 + atlas de glifos + quad shader GLSL (modelo `sxiv`) | 4º |
| **5. Widgets complejos / modelos** | `QLineEdit`, `QAbstractItemView`, `QSortFilterProxyModel` | Vector plano + motor fuzzy en C (`fzf`/`rapidfuzz`) dibujado en GL | 5º |

**Regla clave:** empezá siempre por la capa 1 y 2. Si `database.cpp`, `path.cpp`, `checksum.cpp` y `RunGuard.cpp` compilan sin cabeceras de Qt, ya verificaste que el corazón de datos es independiente antes de abrir la cirugía de ventana.

---

## 2. Decisión Arquitectónica: HAL Limpio vs. Shim de API (`compat.h`)

Al desacoplar un framework aparecen dos caminos opuestos. Elegir mal (o mezclarlos sin disciplina) define si el porteo es mantenible o una bomba de tiempo.

### 2.1. Camino A — HAL limpio (reescritura en los puntos de llamada)

Se definen interfaces agnósticas pequeñas (`PlatformWindow`, `KeyEvent`, `TextRenderer`, `StatusBar`) y se migran los `.cpp` para llamarlas directamente.

- **Cuándo conviene:** bases de código compactas o bien separadas (ej. `sxiv`), o subsistemas aislados (`path.cpp`, `checksum.cpp`, `RunGuard.cpp`).
- **Ventaja:** el compilador te obliga a implementar cada pieza; no existe código "muerto" que compile por accidente.
- **Coste:** alto en archivos monolíticos con miles de llamadas a `QString`, `QVector`, `QRect` y `connect()`.

### 2.2. Camino B — Shim de compatibilidad (`compat.h`)

En `sioyek-qtless`, `main_widget.cpp` tenía ~12.000 líneas y cientos de usos de `QString`, `QVector`, `QObject`, `signals/slots/emit`. En vez de reescribir 12.000 líneas de golpe, se construyó un shim (`pdf_viewer/compat.h`, ~2.700 líneas) que emula la superficie de API de Qt sobre STL + SDL2, manteniendo el macro selector (`-DSIOYEK_QT6`) para compilar las ramas existentes contra el shim.

- **Ventaja:** desbloquea la compilación y el renderizado en días en lugar de meses, y mantiene bajo el diff contra upstream.
- **Riesgo fatal:** es facilísimo rellenar métodos faltantes con `{}` o `return true;` "para que compile ahora y después lo arreglo". En `sioyek-qtless`, el post-mortem reveló **más de 350 métodos triviales/vacíos** en `compat.h`.

> **Regla de ingeniería para shims:** usá el shim **como puente temporal**, nunca como basurero silencioso. Todo método no implementado en un shim debe **gritar en compilación o en runtime** (ver §5.2), jamás devolver `true` fingiendo éxito.

---

## 3. Matriz de Sustitución: Qt6 → Primitivas Nativas y C++20

Tabla destilada de la migración de `sioyek-qtless` (de 15 librerías Qt enlazadas a **0**):

| Subsistema Qt | Reemplazo nativo / bajo nivel | Notas técnicas |
| :--- | :--- | :--- |
| `QMainWindow` + `QOpenGLWidget` | **SDL2** (`SDL_CreateWindow`, `SDL_GL_CreateContext`) o **X11 + GLX/EGL** | SDL2 da Wayland + X11 + input portátil en ~150 líneas (`sdl_window.cpp`). |
| `QOpenGLExtraFunctions` | **`libepoxy`** o **`glad`** | Sin acoplamiento a headers de Qt; soporta OpenGL 3.3 Core directo. |
| `QPainter::drawText` / `QFont` | **FreeType2** (`FT_New_Face`, `FT_Load_Char`) + atlas de textura + shader GLSL | Si ya enlazás MuPDF, `freetype2` ya está en el sistema; usar `fontconfig` como fallback Unicode (patrón `sxiv-sin-xftlib`). |
| `QLabel` / `QHBoxLayout` (status bar) | Barra bipartita dibujada directo en OpenGL (`izq` + `der`) | Mismo modelo que `win_draw_bar()` de `sxiv`: 0 árbol de widgets, latencia mínima. |
| `QStandardItemModel` + `QSortFilterProxyModel` | `std::vector<MenuItem>` + índices ordenados + `fzf`/`rapidfuzz` | Para árboles (TOC), guardar `indent_level` entero en cada ítem plano en vez de `QTreeView`. |
| `QSharedMemory` + `QLocalServer`/`QLocalSocket` | **Sockets de dominio UNIX (`AF_UNIX`)** en `$XDG_RUNTIME_DIR/app.sock` | Más robusto que `QSharedMemory` (que deja segmentos huérfanos tras `SIGKILL`); integrable en `poll(2)`. |
| `QTimer` / `QTime` / `QDateTime` | `std::chrono::steady_clock` (monotónico) + `system_clock` (wall-clock) | Nunca usar reloj de pared para física de scroll o intervalos; siempre monotónico. |
| `QFileSystemWatcher` | **`inotify(7)`** (`inotify_init1(IN_NONBLOCK \| IN_CLOEXEC)`) | El descriptor de `inotify` entra directo al mismo `poll(2)`/`epoll(7)` del event loop. |
| `QCryptographicHash` | Reutilizar primitivas ya enlazadas (ej. **`fz_md5`** de MuPDF) o OpenSSL/BLAKE3 | Evitá sumar una dependencia criptográfica nueva si una librería del proyecto ya trae MD5/SHA. |
| `QFile` / `QDir` / `QStandardPaths` | **`std::filesystem`** (C++20) + variables XDG (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`) | Recordar fallback a `$HOME/.config` y `$HOME/.local/share` cuando las variables XDG están vacías. |
| `QJsonDocument` / `QUuid` | Parser ligero autocontenido (`simple_json.h` / `nlohmann/json`) + `libuuid` / `/proc/sys/kernel/random/uuid` | Si el esquema JSON es acotado, un header pequeño evita dependencias pesadas. |
| `QClipboard` | `SDL_GetClipboardText` / `SDL_SetClipboardText` (texto); X11/Wayland (imágenes) | SDL2 solo cubre texto; copiar imágenes requiere backend de display server o `xclip`/`wl-copy`. |
| `QProcess` / `QDesktopServices` | `posix_spawn` / `fork`+`execvp` + `xdg-open` | Cuidado con `SIGCHLD` (evitar procesos zombie) y quoting de argumentos (nunca concatenar al shell sin escapar). |
| `QString` / `QVector` / `QMap` | `std::string` / `std::wstring` (UTF-8 claro), `std::vector`, `std::map` | Definir una única codificación interna (UTF-8) y convertir solo en los bordes de API externa. |

---

## 4. Build System y Empaquetado sin Qt

Migrar el código no sirve si el sistema de compilación sigue exigiendo Qt o si el build solo funciona por accidentes de la máquina local.

### 4.1. Limpieza de `CMakeLists.txt`

1. Eliminar completamente `CMAKE_AUTOMOC`, `CMAKE_AUTORCC`, `CMAKE_AUTOUIC`, `find_package(Qt6 ...)` y `qt_standard_project_setup()`.
2. Cambiar `qt_add_executable(...)` por `add_executable(...)` listando **exactamente** las unidades que pertenecen al porte (sin `touchui/*.cpp` ni `resources.qrc`).
3. Descubrir dependencias de sistema vía `pkg_check_modules` (`sdl2`, `epoxy`, `freetype2`, `sqlite3`, `mupdf`) y `find_package(ZLIB/Threads)`.
4. **No pedir `--static` sin necesidad:** en Linux, si `libmupdf.so` ya declara sus dependencias de terceros en `DT_NEEDED` (`gumbo`, `openjp2`, `jbig2dec`, `harfbuzz`, `jpeg`...), pedir `pkg-config --libs --static mupdf` solo inyecta dependencias directas espurias al binario y te rompe el paquete ante cada bump menor de una sub-librería. Verificar siempre con `readelf -d binario | grep NEEDED` (no solo `ldd`, que muestra transitivas).

### 4.2. Rastreo de dependencias de cabeceras en `Makefile` (`-MMD -MP`)

En `sioyek-qtless`, un `Makefile` artesanal sin `-MMD -MP` ocultó **21 errores de compilación**: se editó `compat.h` (incluido por todas las unidades), `make` vio que los `.cpp` eran más viejos que sus `.o`, no recompiló nada, enlazó objetos obsoletos y produjo un binario que aparentaba estar al día.

```makefile
CXXFLAGS ?= -std=c++20 -O2 -MMD -MP
OBJS = $(CPP_SRCS:.cpp=.o) $(C_SRCS:.c=.o)

-include $(OBJS:.o=.d)
```

Sin `-MMD -MP` (y `-include`), cualquier Makefile en un proyecto con un `compat.h` central **te va a mentir en silencio**.

### 4.3. Macros de plataforma heredados y código muerto silencioso

Al sacar Qt desaparecen los macros que definía `<QtGlobal>`: `Q_OS_LINUX`, `Q_OS_WIN`, `Q_OS_MAC`, `QT_VERSION`.

En `sioyek-qtless`, `main.cpp` seleccionaba las rutas estándar de Linux bajo `#ifdef Q_OS_LINUX`. Como el shim no lo definía, toda esa rama quedó muerta: el binario instalado en `/usr/bin/sioyek` buscaba los shaders en `/usr/bin/` en vez de `/usr/share/sioyek/` y abría una ventana en blanco.

**Checklist obligatorio:**
```bash
grep -rn "Q_OS_\|QT_VERSION\|Q_WS_\|Q_CC_" src/ pdf_viewer/
```
Cada macro de plataforma hallado debe mapearse explícitamente en `compat.h` (o sustituirse por `__linux__` / `_WIN32` / `__APPLE__`).

### 4.4. Restricciones reales de compilación y empaquetado (Arch `PKGBUILD`)

- **Memoria RAM en TUs gigantes:** archivos de >10k líneas con C++20 y templates pesados (`main_widget.cpp`) pueden consumir varios GB por unidad de compilación. En máquinas sin swap o con ≤4 GB de RAM, compilar en paralelo dispara el OOM killer → fijar `cmake --build build -j1` o `NINJA_JOBS=1` en el `PKGBUILD`.
- **Fuentes versionadas, no tarballs manuales:** en un `PKGBUILD` `-git`, apuntar `source=("repo::git+...")` con función `pkgver()` en vez de un `.tar.gz` regenerado a mano que inevitablemente queda desincronizado del árbol de trabajo.

---

## 5. Post-Mortem: Las 7 Trampas Mortales del Patrón Shim (`compat.h`)

Igual que en el Módulo 10, ninguno de estos bugs rompe la compilación. Todos fueron descubiertos al auditar e instrumentar `sioyek-qtless` después de tener un binario que ya compilaba con 0 librerías Qt.

### Trampa 1 — Señales declaradas como `void*` pierden la resolución de sobrecargas en `connect()`

Para emular `QObject::connect(sender, &QTimer::timeout, receiver, lambda)` sin `moc`, un shim suele declarar señales como miembros estáticos dummy (`static inline void* timeout = nullptr;`) y ofrecer una sobrecarga específica para `QTimer` junto a un fallback genérico template:

```cpp
// Fallback genérico (no-op para que compilen señales aún no portadas)
template <typename T, typename R, typename Func>
int connect(T*, void*, R*, Func) { return 1; }

// Sobrecarga específica que SÍ registra el callback del timer
template <typename R>
int connect(QTimer* t, void*, R*, std::function<void()> cb) {
    t->callback = std::move(cb);
    return 1;
}
```

**Qué pasa al compilar `connect(timer, &QTimer::timeout, this, [&]{ ... })`:**

| Candidato | 4º parámetro | Conversión necesaria | Resultado |
| :--- | :--- | :--- | :--- |
| Genérico `Func` | Tipo exacto del lambda | **Ninguna (match exacto)** | **GANA (no-op)** |
| Específico `std::function<void()>` | `std::function<void()>` | Conversión definida por el usuario | Descartado |

El compilador elige en silencio el fallback genérico. El bucle SDL bombea `QTimer::process_all_timers()` cada frame, pero **ningún timer tiene callback registrado**.

**Cómo arreglarlo:**
1. No usar `void*` para señales: usar tipos tag distintos (`struct TimeoutSignal {};`) o punteros a miembro tipados.
2. En la sobrecarga específica, aceptar `template <typename R, typename Func>` (match exacto, no `std::function`) y restringir con `requires` / `std::invocable` (C++20).
3. En cualquier fallback genérico, **loggear en runtime** (o emitir `[[deprecated]]` / `static_assert`) para que ninguna señal no soportada muera en silencio.

### Trampa 2 — Stubs mentirosos que devuelven `true` o `*this`

Casos reales verificados en `sioyek-qtless`:
- `QString::arg(T&&...) const { return *this; }` → guarda `main_window_size %1 %2` literal en `auto.config`; al reiniciar, el parser numérico falla y la ventana cae a tamaño 0.
- `QProcess::startDetached(...) { return true; }` → el usuario hace inverse search y la app cree que abrió el editor.
- `QFile::open(WriteOnly) { return true; }` → las escrituras posteriores fallan sin error.
- `RawPixmap::save(...) { return true; }` → las capturas informan éxito sin crear ningún archivo.

**Regla de oro:** un stub no implementado **jamás** devuelve `true` ni devuelve el objeto sin transformar. Debe devolver `false` y escribir un aviso en `stderr` (`fprintf(stderr, "[shim UNIMPLEMENTED] %s\n", __func__)`) — o fallar en compilación si la ruta es crítica.

### Trampa 3 — Reemplazo limpio pero "código muerto" (sin cablear)

Es muy común implementar un reemplazo nativo excelente (`StatusBar` + `TextRenderer` en FreeType2) y celebrar que "compila sin Qt", mientras la clase principal (`main_widget.cpp`) sigue llamando a `status_label->setText(...)` sobre el `QLabel` vacío del shim.

**Verificación obligatoria:** buscá referencias reales de instanciación (`grep -rn "StatusBar\|TextRenderer" src/`) y comprobá con `nm` si los símbolos realmente terminaron referenciados en el binario final.

### Trampa 4 — `QObject::deleteLater()` implementado como `delete this`

En Qt, `deleteLater()` **difiere** la destrucción al siguiente giro del event loop, permitiendo que el llamador siga ejecutando código (o limpiando pilas de widgets como `current_widget_stack`) sin invalidar punteros. Implementarlo en un shim como:

```cpp
virtual void deleteLater() { delete this; } // PELIGRO: use-after-free inmediato
```

introduce *use-after-free* garantizado. La implementación mínima correcta encola el puntero en una `std::vector<QObject*> deferred_deletes` que se drena al final de cada iteración del event loop (y se deduplica para evitar *double free*).

### Trampa 5 — `QMetaObject::invokeMethod()` como no-op → deadlock

Cuando código multihilo encola trabajo en el hilo principal con `invokeMethod(...)` y luego espera una bandera (`while (!is_done) sleep(...)`), un stub que devuelve `true` sin invocar convierte esa espera en un **bucle infinito**. En un shim de hilo único o con cola explícita, `invokeMethod` debe encolar el functor en una cola thread-safe drenada por el event loop (y despertar el `poll()` con un `eventfd` o `SDL_PushEvent`).

### Trampa 6 — Parsers de CLI improvisados (`QCommandLineParser`)

Un parser ingenuo que asume "si el siguiente argumento no empieza por `-`, es el valor de la opción anterior" rompe comandos con flags booleanos:
`sioyek --new-window paper.pdf` termina asignando `paper.pdf` como valor de `--new-window` y dejando vacía la lista de archivos posicionales. Cada opción debe declarar explícitamente su aridad (`bool takes_value`) antes de parsear `argv`.

### Trampa 7 — Contenedores y modelos vacíos que ocultan UI entera

Si `QAbstractItemModel::rowCount()` devuelve `0` y `QDir::entryInfoList()` devuelve `{}` para que el shim compile, toda la UI de búsqueda, TOC, bookmarks e indexación abre ventanas vacías sin ningún crash.

---

## 6. Matriz de Verificación para un Desacople de Framework GUI

No cierres una fase solo porque el binario enlaza. Verificá los cuatro niveles:

| Nivel | Qué comprobar | Comando / Sonda |
| :--- | :--- | :--- |
| **1. Enlazado limpio** | 0 librerías del framework antiguo y sin dependencias directas espurias | `readelf -d ./app \| grep NEEDED` y `ldd ./app \| grep -i qt` |
| **2. Build reproducible** | Compila desde cero tras `make clean` y vía CMake; editar `compat.h` dispara recompilación | `touch compat.h && make -n` (debe mostrar compilación, no "nothing to be done") |
| **3. Sondas del shim** | Cada sobrecarga crítica (`connect`, `arg`, `deleteLater`, CLI parser) probada en un binario de prueba aislado de 20 líneas | Compilar micro-repros como los de `tests/probes/` (Módulo 10) |
| **4. Ejecución en sesión real** | Ventana real (no solo `Xvfb`), renderizado, barra de estado, teclado/ratón, persistencia de config al cerrar y reabrir, procesos externos, portapapeles | Comparar `auto.config` generado, abrir/cerrar 2 veces, probar 1 comando de cada subsistema |

### Checklist rápido de auditoría de un `compat.h`

```bash
# Detectar stubs sospechosos (cuerpos vacíos o retornos dummy)
grep -nE "\{\s*\}|return \{\};|return true;|return QString\(\);" compat.h

# Detectar señales dummy tipo void*
grep -nE "static.*void\*" compat.h

# Verificar que no haya código muerto "portado" pero nunca instanciado
nm -C build/app | grep -E "StatusBar|TextRenderer"
```

---

## 7. Referencias Cruzadas

- **Repositorio del caso de estudio:** [`5hif7y/sioyek-qtless`](https://github.com/5hif7y/sioyek-qtless) — ver `docs/01..07` (auditoría y planes por subsistema), `docs/08_RIESGOS_Y_LIMITACIONES_DEL_PORTE.md` (post-mortem verificado) y `docs/09_CHECKLIST_DE_PRUEBAS.md`.
- **Módulos relacionados de esta guía:**
  - [Módulo 04 — Cabeceras y Capa de Compatibilidad](04-cabeceras-y-libreria-de-compatibilidad.md)
  - [Módulo 10 — Estudio de Casos de Depuración](10-estudio-de-casos-de-depuracion.md)
  - [Módulo 11 — Procesos, IPC y Transporte](11-procesos-ipc-y-transporte.md)
  - [Módulo 13 — Matriz de Porteo, Seguridad y Build](13-matriz-de-porteo-seguridad-y-build.md)
