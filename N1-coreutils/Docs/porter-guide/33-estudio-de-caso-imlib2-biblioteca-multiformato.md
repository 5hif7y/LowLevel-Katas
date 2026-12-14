# Módulo 33: Estudio de Caso — imlib2, una Biblioteca de Imágenes Multiformato con Plugins

Los módulos 01 a 13 portan programas: un `main`, un binario, una salida. Este módulo porta una **biblioteca**: [imlib2](https://git.enlightenment.org/old/legacy-imlib2) 1.12.7, la librería de carga, escalado y renderizado de imágenes del mundo Enlightenment/X11. Cambian tres cosas respecto de los coreutils:

1. El resultado es una **DLL** que otros programas enlazan, así que aparece el problema de exportar símbolos.
2. Cada formato vive en un **plugin** que se descubre y se carga en tiempo de ejecución (`dlopen`), así que aparece el problema de *dónde* buscar los plugins y *cómo* Windows resuelve sus dependencias.
3. Las dependencias son decenas de librerías de terceros (libpng, libjpeg-turbo, libtiff, libavif, libheif, libjxl…), así que el gestor de paquetes pasa de opcional a imprescindible.

El port completo vive en un repo propio (rama `win32-port` sobre el tag `v1.12.7`). Este módulo extrae lo que se aprende de él.

> **Lección transversal:** en una biblioteca con plugins, "compila" y "carga" son dos pruebas distintas. Un loader puede enlazar perfecto y aun así no aparecer nunca, porque la DLL que *él* necesita (por ejemplo `libpng16.dll`) no está en ninguna ruta que el cargador de Windows consulte.

---

## 1. Inventario: qué asume imlib2 de UNIX

Antes de escribir un shim conviene listar las suposiciones, igual que en el módulo 04:

| Suposición POSIX | Dónde aparece | Equivalente Win32 elegido |
| :--- | :--- | :--- |
| `dlopen`/`dlsym`/`dlclose`/`dlerror` | `modules.c` (carga de loaders y filtros) | `LoadLibraryExA` + `GetProcAddress` + `FreeLibrary` + `FormatMessageA` |
| `opendir`/`readdir` | enumerar la carpeta de loaders | `FindFirstFileA`/`FindNextFileA` |
| `mmap`/`munmap` | loaders "crudos" (farbfeld, ARGB, PNM…) | `CreateFileMappingA` + `MapViewOfFile` |
| `mkstemp` | `decompress_load.c` (`.gz`/`.bz2`/`.xz`) y `loader_id3.c` | `GetTempPathA` + `GetTempFileNameA` + `_sopen_s(... _O_BINARY ...)` |
| `sigsetjmp`/`siglongjmp` | recuperación de errores en libjpeg/libpng | `setjmp`/`longjmp` (no hay máscara de señales que guardar) |
| `__builtin_bswap*`, `__builtin_unreachable` | lectores de cabeceras binarias | `_byteswap_*`, `__assume(0)` |
| `__attribute__((packed))` | cabeceras BMP/ANI | `#pragma pack(push, 1)` |
| `ntohl`/`htonl` | formatos big-endian | `<winsock2.h>` + `ws2_32.lib` |
| macros variádicas GNU `fmt...` | `DP(fmt...)` en todos los módulos | C99 `__VA_ARGS__` |
| `/usr/lib/imlib2/loaders` | ruta de plugins fija en tiempo de compilación | ruta relativa a la propia DLL (sección 3) |

Todo el shim cabe en `win32/` (`win32_compat.h`, `dlfcn.{h,c}`, `dirent.{h,c}`, `arpa/inet.h`) y se fuerza con `/FI`, la misma técnica del módulo 04.

---

## 2. Exportar símbolos: el error `C2375`

En ELF todo símbolo no `static` se exporta. En PE nada se exporta salvo que se pida. La primera compilación de `imlib2.dll` produce una DLL que no exporta nada, y los ejecutables (`imlib2_conv`, `imlib2_load`) no enlazan.

La solución clásica es una macro:

```c
#if defined(_WIN32)
# if defined(BUILDING_DLL)
#  define __EXPORT__ __declspec(dllexport)
# else
#  define __EXPORT__ __declspec(dllimport)
# endif
#endif
```

La trampa: imlib2 declara **funciones internas** en headers privados (`image.h`, `debug.h`) que los *loaders* también llaman. Si la declaración lleva `__EXPORT__` y la definición no (o al revés), MSVC corta con `C2375: redefinition; different linkage`. Hay que anotar **declaración y definición** de cada función que un plugin consume, no sólo la API pública de `Imlib2.h`.

> Regla práctica: una función que cruza la frontera DLL ↔ plugin es API pública aunque viva en un header privado.

---

## 3. Dónde están los plugins: rutas relativas a la DLL

En Linux la ruta de loaders se fija al compilar (`/usr/lib/imlib2/loaders`). En Windows no hay prefijo de instalación estable, así que la única referencia fiable es **la propia DLL en memoria**:

```c
HMODULE hMod = NULL;
GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                   GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                   (LPCSTR)&imlib_load_image, &hMod);
GetModuleFileNameA(hMod, dll_path, sizeof(dll_path));
/* → <dir de imlib2.dll>\loaders\ y <dir>\imlib2\loaders\ */
```

Por qué no `GetModuleFileName(NULL, ...)`: eso devuelve el **ejecutable**, no la biblioteca. Un programa instalado en otro directorio que enlace `imlib2.dll` buscaría los loaders en el lugar equivocado. Usar la dirección de una función propia (`&imlib_load_image`) ancla la búsqueda a la DLL. La variable `IMLIB2_LOADER_PATH` sigue sirviendo para sobrescribirla.

Con esto la carpeta de binarios queda **autocontenida y portable**: se puede copiar a otra máquina sin instalador.

---

## 4. Cargar un plugin que tiene sus propias dependencias

`png.dll` (el loader) depende de `libpng16.dll`, que depende de `zlib1.dll`. Con `LoadLibraryA(ruta)` a secas, Windows busca esas dependencias en el directorio **del ejecutable**, no en el del plugin. Resultado: el loader "no existe" para imlib2 aunque el archivo esté ahí.

```c
void *dlopen(const char *path, int flags)
{
    (void)flags;
    return LoadLibraryExA(path, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
}
```

`LOAD_WITH_ALTERED_SEARCH_PATH` hace que la búsqueda de dependencias empiece en el directorio del módulo que se carga. Alternativa más moderna y restrictiva: `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_DEFAULT_DIRS)` + `AddDllDirectory()`.

En el despliegue elegido, los loaders van en `loaders\` y las DLL de vcpkg junto a `imlib2.dll`; ambas búsquedas las encuentran.

> Diagnóstico: cuando un plugin "no carga", `dlerror()` debe devolver el texto de `GetLastError()` (`FormatMessageA`). El error 126 (*The specified module could not be found*) casi siempre es una dependencia **del plugin**, no el plugin.

---

## 5. Un handle, dos dueños: LibTIFF y `DuplicateHandle`

imlib2 abre el archivo con `fopen` y le pasa el descriptor a LibTIFF con `TIFFFdOpen`. En Windows, `tif_win32.c` espera un `HANDLE` del sistema (no un fd del CRT) y **lo cierra** en `TIFFClose()`. Pasarle `_get_osfhandle(fileno(fp))` directamente produce un doble cierre: LibTIFF cierra el handle y luego `fclose(fp)` cierra un handle ya muerto (o, peor, uno reutilizado por otro archivo).

```c
HANDLE h = (HANDLE)_get_osfhandle(fileno(fp)), dup;
DuplicateHandle(GetCurrentProcess(), h, GetCurrentProcess(), &dup,
                0, FALSE, DUPLICATE_SAME_ACCESS);
tif = TIFFFdOpen((int)(intptr_t)dup, name, "r");
/* TIFFClose() cierra sólo el duplicado; fp sigue siendo de imlib2 */
```

Es la misma familia de bugs que el módulo 11 describe para pipes heredados: en Windows hay que saber **quién es dueño de cada `HANDLE`** y cuántas veces se va a cerrar.

---

## 6. El `:` de las letras de unidad

imlib2 acepta "subclaves" con dos puntos: `album.gif:3` carga el cuadro 3. En Windows, `C:\fotos\album.gif` tiene un `:` en la posición 1 y el parser lo tomaba como separador, buscando el archivo `C` con la clave `\fotos\album.gif`.

```c
#if defined(_WIN32) || defined(__CYGWIN__)
    if (p == file + 1 && isalpha((unsigned char)file[0])) {
        p++;            /* "C:" es una unidad, no una subclave */
        continue;
    }
#endif
```

También la extensión: `__imlib_FileExtension` sólo cortaba en `/`, así que `C:\a.b\foto` devolvía `b\foto`. Se agrega `\\` como separador.

Es el mismo error que rsync tenía con `C:\dir` leído como host `C` (módulo 12): **cualquier sintaxis que use `:` como separador choca con las letras de unidad**.

---

## 7. Dependencias con vcpkg

Para "todos los formatos" la lista de paquetes es larga y algunos arrastran códecs pesados:

```bat
vcpkg install --triplet x64-windows ^
    zlib bzip2 liblzma libpng libjpeg-turbo tiff libwebp giflib openjpeg ^
    libavif[aom] libheif libjxl libraw libid3tag libyuv freetype getopt-win32
```

Lecciones:

- Usar el **toolchain file** (`-DCMAKE_TOOLCHAIN_FILE=.../vcpkg.cmake`) y `find_package`/`pkg_check_modules` en el `CMakeLists.txt`, nunca rutas absolutas a `installed/`.
- Cada loader es un `add_library(... MODULE ...)` opcional: si su dependencia no está, se omite y el resto sigue. Así un `vcpkg` incompleto no rompe el build entero.
- El triplete `x64-windows` (DLL) obliga a desplegar las DLL de vcpkg junto a `imlib2.dll`; `x64-windows-static` evitaría eso pero cada loader llevaría su copia de zlib.

### Lo que quedó afuera

| Formato | Motivo | Camino posible |
| :--- | :--- | :--- |
| SVG | `librsvg` en vcpkg arrastra GLib, Cairo y Pango | compilarlo igual, o un loader propio sobre `nanosvg` |
| PostScript | `libspectre` necesita Ghostscript | Ghostscript por proceso externo (`gswin64c`) en lugar de enlazado |

> Regla del módulo 13 aplicada: el README del port dice qué formatos **no** funcionan. Un port que calla sus huecos parece completo hasta que alguien abre un `.svg`.

---

## 8. Verificación

El port agrega `imlib2_test_smoke.c`, que dibuja un lienzo con alfa, lo guarda en PNG, JPEG, BMP, TGA, WebP y TIFF, y lo vuelve a cargar comprobando dimensiones y píxeles. Además se decodificó el banco de imágenes de prueba de upstream (`test/images`) con `imlib2_load`, incluidos AVIF, Y4M, JPEG 2000, JXL, HEIF, contenedores `.gz/.bz2/.xz` y la carátula de un MP3 (ID3).

Lo que esa verificación **no** cubre y conviene agregar:

- rutas Unicode: el port usa APIs `A` (`LoadLibraryExA`, `FindFirstFileA`, `CreateFileMappingA`), así que un nombre fuera de la página ANSI falla. No se probó; la salida barata es la del módulo 34 (manifiesto con página de código UTF-8), la completa es pasar a APIs `W`;
- archivos >2 GB en el `mmap` emulado (`CreateFileMappingA` con tamaño de 64 bits);
- carga concurrente de loaders desde varios hilos.

---

## 9. Checklist para portar una biblioteca con plugins

- [ ] ¿Cada función que usan los plugins está exportada en declaración **y** definición?
- [ ] ¿La ruta de plugins se calcula desde la DLL (`GetModuleHandleEx` + dirección propia), no desde el `.exe`?
- [ ] ¿`dlopen` usa `LOAD_WITH_ALTERED_SEARCH_PATH` o `AddDllDirectory`?
- [ ] ¿`dlerror` devuelve el texto real de `GetLastError()`?
- [ ] ¿Algún `HANDLE`/fd pasa a una librería que lo cierra? (`DuplicateHandle`)
- [ ] ¿Algún parser usa `:` como separador? (letras de unidad)
- [ ] ¿Cada plugin es opcional en CMake según su dependencia?
- [ ] ¿El README lista los formatos que no se soportan?
