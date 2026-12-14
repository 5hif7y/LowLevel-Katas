# Módulo 35: Estudio de Caso — file/libmagic, de Autotools a CMake con MSVC

[file](https://github.com/file/file) identifica archivos por su contenido ("magia") y libmagic es la biblioteca que lo hace. El port lleva libmagic 5.47 a un build **CMake** que compila igual con gcc/clang en Linux y con **MSVC x64** nativo en Windows, sin Cygwin ni MSYS.

Resultado medido: la suite de upstream (86 pares `tests/*.testfile` contra `*.result`) corre desde `ctest` y pasa **86/86** con gcc (glibc, estático y compartido), clang, gcc sobre musl y MSVC (estático y DLL).

Respecto de los casos anteriores, cambian dos cosas:

- Upstream **ya trae** mucha portabilidad (reemplazos de funciones y código para MinGW). El trabajo es descubrirla y conectarla, no escribirla.
- El programa necesita **compilar sus propios datos** (`magic.mgc`) con el binario recién construido, y los tests comparan bytes. Eso vuelve visibles problemas que en otros ports pasan desapercibidos, como los finales de línea.

> **Lección transversal:** antes de culpar al port, correr los tests en la plataforma conocida. En este caso 62 de 86 tests fallaban **también en Linux**: el fork partía de un commit de upstream con una regresión.

---

## 1. Leer `configure.ac` antes de escribir un shim

`configure.ac` es la lista exacta de lo que el código supone del sistema:

- `AC_CHECK_HEADERS` / `AC_CHECK_FUNCS` → las macros `HAVE_*` que consulta el código;
- `AC_REPLACE_FUNCS` → funciones con reemplazo propio en `src/` (`getopt_long`, `asprintf`, `strlcpy`, `getline`, `pread`, `*_r`, `fmtcheck`, `dprintf`…);
- `AC_FUNC_FORK` → si hay `fork`.

En CMake eso se traduce a `check_include_file()`, `check_function_exists()` y un `config.h.cmake` con `#cmakedefine`. Para cada función de `AC_REPLACE_FUNCS` que falte se agrega `src/<nombre>.c`. En MSVC faltan las 14; en glibc, sólo `fmtcheck`.

Dos trampas de los checks:

- **`WIN32` no es `_WIN32`.** El código heredado de MinGW (buscar `magic.mgc` junto al `.exe`, `CreateFile` cuando `stat` falla) está bajo `#ifdef WIN32`. MSVC sólo define `_WIN32`, así que sin `-DWIN32` ese código queda afuera **sin ningún aviso**.
- **Un check no ve el shim.** `check_include_file(unistd.h)` da falso en MSVC porque el check no usa el include path de `win32/`. Hay que forzar `HAVE_UNISTD_H=1`, o los `#ifdef HAVE_UNISTD_H` nunca incluyen el shim.

---

## 2. Qué asumía POSIX y cómo se resolvió

| Supuesto POSIX | Solución en MSVC |
| :--- | :--- |
| `<regex.h>` (ERE con `REG_STARTEND`) | `win32/regex.h` → `pcre2posix.h` de vcpkg (sección 3) |
| `<unistd.h>` | `win32/unistd.h` mínimo: `io.h`/`process.h`, `STDIN_FILENO`, `R_OK`, `pipe` → `_pipe` |
| `getopt_long` | el `src/getopt_long.c` de upstream |
| `ssize_t`, `S_IS*`, `strcasecmp`, `setenv` | `win32/compat.h` forzado con `/FI` (módulo 04) |
| `<dirent.h>` | `win32/dirent.h` sobre `FindFirstFileA`; el orden no importa porque libmagic ordena con `qsort` |
| `lstat`/`readlink` | **no** definir `S_IFLNK`: el código ya cae a `stat()` |
| `fork`/`pipe`/`waitpid` | descompresión integrada sin procesos (sección 4) |
| `mmap` | sólo con `-DQUICK`; sin definirlo la base se lee con `read()` |

Un detalle que conviene copiar: **no definir algo es a veces el mejor shim.** Si el código ya tiene un camino para "no hay symlinks" o "no hay mmap", inventar una emulación sólo agrega bugs.

---

## 3. Regex: PCRE2 o un regex POSIX vendorizado

libmagic usa la API POSIX (`regcomp`/`regexec`) con `REG_EXTENDED`, `REG_ICASE`, `REG_NEWLINE`, `REG_NOSUB` y `REG_STARTEND`. Windows no la tiene. Opciones:

| Opción | A favor | En contra |
| :--- | :--- | :--- |
| `pcre2` (vcpkg) con `pcre2posix.h` | mantenida, en vcpkg, misma API por macros (incluso `REG_STARTEND`) | PCRE no es ERE: toma la alternativa más a la izquierda, no la más larga |
| regex de musl (derivado de TRE, MIT) vendorizado | semántica POSIX fiel | más código propio que mantener |

Se eligió PCRE2. Ningún test de upstream nota la diferencia, pero queda documentado: una regla de magia que dependa de *leftmost-longest* podría dar otro resultado en Windows. Es la regla del módulo 13: **un reemplazo con otra semántica se documenta aunque los tests pasen.**

---

## 4. Separar lo que necesita procesos de lo que no

`-z` (mirar dentro de archivos comprimidos) estaba entero bajo `#if HAVE_FORK`. Pero zlib, bzip2, xz y zstd descomprimen **en el mismo proceso**: el `fork` sólo hace falta para descompresores externos (lzip, lrzip, compress…). Sin `fork` se perdía todo `-z`.

El cambio mínimo fue una macro nueva:

- `HAVE_ZMAGIC` se define si hay `fork` **o** si CMake define `FILE_ZMAGIC_NOFORK`;
- `file_zmagic()` compila con `HAVE_ZMAGIC`;
- lo que es sólo de procesos (`sigaction(SIGPIPE)`, `writechild`, la mitad externa de `uncompressbuf`) sigue bajo `HAVE_FORK`;
- sin `fork`, un formato externo devuelve un error claro en lugar de fallar en silencio.

Se probó también en Linux forzando `HAVE_FORK=0`: 86/86. Es el mismo patrón que rsync (módulo 34): **recortar justo lo que necesita la primitiva que falta, no la feature entera.**

---

## 5. Un programa que compila sus propios datos

`magic.mgc` se genera con el `file` recién compilado (`file -C -m magic`), igual que en `magic/Makefile.am`:

```cmake
add_custom_command(
  OUTPUT  ${CMAKE_BINARY_DIR}/magic.mgc
  COMMAND $<TARGET_FILE:file> -C -m magic
  WORKING_DIRECTORY ${CMAKE_BINARY_DIR}
  DEPENDS file ${MAGIC_FRAGMENTS})
```

`file -C` escribe `<dir>.mgc` en el directorio actual, por eso el `WORKING_DIRECTORY`. En Windows además se copia el `.mgc` junto a `file.exe`, que es donde lo busca `magic.c`. Para cross-compilar haría falta un `file` del host (pendiente).

---

## 6. Bugs encontrados

1. **`core.autocrlf=true` rompe la base y los tests.** Git for Windows convirtió `magic/Magdir/*` y `tests/*.result` a CRLF: `file -C` rechazaba cada línea (`offset '' invalid`) y las comparaciones con `.result` fallaban. Solución: `.gitattributes` con `magic/** -text` y `tests/** -text`. **En un port a Windows, todo dato de test o fuente de datos versionado necesita `-text`.** (Este mismo repo guarda sus `.md` con LF y los entrega con CRLF: para documentación no importa, para datos sí.)
2. **Regresión de upstream en la base del fork.** El fork partía de un commit cuyo `memset` en `msetoffset()` borraba el buffer de las continuaciones relativas: fallaban 62 de 86 tests en **todas** las plataformas. Upstream ya lo había corregido; se hizo el *backport*.
3. **`magic.mgc` no es idéntico byte a byte entre glibc y MSVC.** Entradas de igual fuerza se ordenan con `qsort`, que no es estable, y cada CRT las deja en distinto orden. Los resultados son los mismos, pero no sirve comparar hashes de la base entre plataformas.
4. **`C2375` al construir la DLL** (el mismo error del módulo 33). `file_public` (`dllexport`) chocaba con declaraciones sin atributo en `file.h` y `magic.h`. Solución: en Windows se apaga la visibilidad estilo GCC, la API se exporta con un `.def` generado desde `magic.h.in`, y los reemplazos de libc van a una librería estática aparte para que `file.exe` y los tests tengan `getopt_long` aunque la DLL sólo exporte `magic_*`.

Y un detalle de CMake: en `set_tests_properties(... ENVIRONMENT ...)` el `;` separa variables, así que el separador de rutas de Windows dentro de `MAGIC=a;b` hay que escaparlo (`\;`).

---

## 7. Pendientes

- [ ] Descompresores externos con `CreateProcess` + pipes anónimos (módulo 11).
- [ ] Symlinks en Windows (`FILE_ATTRIBUTE_REPARSE_POINT`, `GetFinalPathNameByHandle`).
- [ ] Sincronizar con upstream 5.48.
- [ ] Cross-compilación (`file` del host para generar `magic.mgc`) y MinGW.
- [ ] Evaluar el regex de musl si aparece una regla que dependa de *leftmost-longest*.

## 8. Checklist para portar un proyecto Autotools

- [ ] ¿Leíste `configure.ac` y pasaste cada `AC_*` a un check de CMake?
- [ ] ¿Usaste los reemplazos de `AC_REPLACE_FUNCS` de upstream en vez de escribir los tuyos?
- [ ] ¿El código usa `WIN32` (sin guion bajo)? Definilo.
- [ ] ¿Algún `HAVE_*` depende de un header del shim que el check no ve?
- [ ] ¿Los datos y resultados de test están marcados `-text` en `.gitattributes`?
- [ ] ¿Corriste la suite en Linux con la misma base antes de culpar al port?
- [ ] ¿Separaste lo que de verdad necesita `fork` de lo que sólo estaba bajo el mismo `#if`?
- [ ] ¿El README dice qué no funciona y qué tiene otra semántica?
