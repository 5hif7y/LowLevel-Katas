# Guía Maestra de Porteo: De OpenBSD / UNIX a Windows Nativo (MSVC + CMake)

Bienvenido a la **Guía Maestra de Porteo de Coreutils**, un compendio técnico, arquitectónico y pedagógico diseñado para correlacionar el desarrollo de software en lenguaje C —desde los fundamentos expuestos por Brian W. Kernighan y Dennis M. Ritchie (*The C Programming Language*, K&R)— hasta la implementación de un sistema de utilidades de usuario (*userland*) de grado de producción proveniente de **OpenBSD**, compilado de forma 100% nativa en **Windows x64** utilizando **MSVC (Visual Studio)**, **CMake** y **VCPKG**.

---

## 🧭 Mapa de Contenidos

Esta guía está estructurada en módulos secuenciales y temáticos:

| Módulo | Documento | Temas Clave |
| :--- | :--- | :--- |
| **01** | [Correlación K&R C y Filosofía UNIX](01-correlacion-kr-c-y-unix.md) | Genealogía K&R, flujo estándar, KNF de BSD, pipes y modularidad. |
| **02** | [Arquitectura POSIX vs Win32](02-diferencias-arquitectonicas-unix-vs-windows.md) | Procesos vs Threads, syscalls vs Win32 API, descriptores vs HANDLEs. |
| **03** | [El Sistema de I/O: Binario vs Texto](03-el-sistema-io-y-modos-binario-texto.md) | CRLF vs LF, `_O_BINARY`, `_setmode`, buffering, inicializadores CRT `.CRT$XCU`. |
| **04** | [Cabeceras y Capa de Compatibilidad](04-cabeceras-y-libreria-de-compatibilidad.md) | `err.h`, `unistd.h`, `sys/cdefs.h`, `strlcpy`, `strtonum`, `getopt`, Forced Include (`/FI`). |
| **05** | [Sistema de Archivos, Rutas y `dirent`](05-sistema-de-archivos-rutas-y-dirent.md) | Separadores `/` y `\`, case sensitivity, `dirent.h`, `struct stat` (`st_atim`, `st_blksize`), timestamps (`utimensat`). |
| **06** | [Seguridad en OpenBSD: `pledge` y `unveil`](06-seguridad-en-openbsd-pledge-y-unveil.md) | Promesas de syscalls, aislamiento de filesystem, stubs en Windows vs AppContainer. |
| **07** | [Redes y Abstracción Multiplataforma](07-redes-y-abstraccion-multiplataforma.md) | `INetworking_Win32.h`, WinSock2, sockets vs FDs, mapeo de errores `errno` vs `WSA`. |
| **08** | [Entorno de Compilación (CMake y MSVC)](08-entorno-de-compilacion-cmake-msvc-vcpkg.md) | `vswhere`/`vcvars64.bat`, CMake C11, MSVC flags (`/utf-8`, `/W3`), OBJECT library, dependencias vendorizadas. |
| **09** | [Estudios de Caso: Utilidad por Utilidad](09-estudios-de-caso-utilidad-por-utilidad.md) | Análisis de código fuente línea a línea de `cat`, `wc`, `head`, `ls`, `tail`, y contraste con BusyBox. |
| **10** | [Estudio de Casos de Depuración](10-estudio-de-casos-de-depuracion.md) | Tres bugs que la suite descubrió: `SIGPIPE` inexistente, memoria solapada en FTS, y el inicializador CRT que la biblioteca estática se comía. |
| **11** | [Procesos, IPC y Transporte](11-procesos-ipc-y-transporte.md) | `fork`/`exec` vs `CreateProcess`, pipes y handles heredados, `socketpair` sobre loopback, pump threads, `WSAPoll`, `waitpid`, transporte SSH. |
| **12** | [Paths, `argv` y Unicode](12-paths-argv-y-unicode.md) | Namespace `/c/...` y `/unc/...`, normalización antes de `host:path`, quoting de `CreateProcess`, `CP_ACP` vs `CP_UTF8`, long paths. |
| **13** | [Matriz de Porteo, Seguridad y Build](13-matriz-de-porteo-seguridad-y-build.md) | Checklist, pruebas de >2 GB/Unicode/UNC/pipes, symlinks y TOCTOU, ACLs, CMake reusable y `vswhere`. |
| **14** | [D-Bus en Windows: Notificaciones sobre Named Pipes](14-dbus-en-windows-notificaciones-sobre-named-pipes.md) | Bus de sesión → pipe por SessionId, `FILE_FLAG_FIRST_PIPE_INSTANCE` como dueño del nombre, overlapped I/O vs deadlock por handle, señales, PID del emisor, daemons encadenados. |
| **15** | [Ventanas sin X11: herbe y Backends Win32](15-ventanas-sin-x11-herbe-y-backends-win32.md) | `override_redirect` → `WS_EX_*` + `MA_NOACTIVATE`, work area, DPI, ventanas layered con cairo premultiplicado, `G_WIN32_MSG_HANDLE`, señales → eventos/`WM_CLOSE`, semáforo → mutex `WAIT_ABANDONED`, subsistema consola. |
| **16** | [Arqueología de un Porteo: tiramisu C → Vala → Odin](16-arqueologia-tiramisu-c-vala-odin.md) | Encontrar el corte en `git log`, tres generaciones de features, interpolación secuencial como inyección, JSON válido, mapeo Vala/GLib → Odin. |
| **17** | [Porteo de un Proyecto GLib: dunst](17-porteo-de-un-proyecto-glib-dunst.md) | Dependencias con vcpkg, headers de compatibilidad (`regex.h` sobre GRegex, `fnmatch`, `wordexp`, `scandir`), shim de GDBus por macros, marshalling al main loop, `fork` → `g_spawn`. |
| **18** | [Pseudoterminales: `forkpty` vs ConPTY](18-pseudoterminales-forkpty-vs-conpty.md) | ConPTY, pump threads, la rama hijo traducida a `CreateProcess`, EOF y `ClosePseudoConsole`, `SIGWINCH` como repintado, `TERM`. |
| **19** | [`select()`, Señales y Bucle de Eventos](19-select-senales-y-bucle-de-eventos.md) | fds virtuales, cortafuegos de `windows.h`, `WaitForMultipleObjects`, cola de consola, termios↔modos de consola, señales emuladas, `pselect`, `waitpid`. |
| **20** | [Demonios, AF_UNIX y Sesiones](20-demonios-sockets-af-unix-y-sesiones.md) | Re-ejecución en vez de doble `fork`, pipe de estado, Jobs, sockets AF_UNIX como reparse points, RST al cerrar, bits del socket en atributos, propiedad por SID. |
| **21** | [Estudio de Caso: dtach, abduco y dvtm](21-estudio-de-caso-multiplexores.md) | Orden de ataque, extensiones GNU vs MSVC, `ptyrun` (terminal guionada), bitácora de bugs, PDCurses, `cdb` y `COMPAT_TRACE`. |
| **22** | [Go → Odin: el mapa del lenguaje](22-go-a-odin-mapa-del-lenguaje.md) | Errores como enum/union, interfaces → vtables, `interface{}` → uniones, closures → proc+`rawptr`, nombres prohibidos, memoria sin GC. |
| **23** | [Concurrencia sin goroutines](23-concurrencia-sin-goroutines.md) | Pool elástico, `select` → mutex+cond, canales sin buffer rotos con varios emisores, `context.Context`, sin `recover`, refcount, bugs de Go hallados. |
| **24** | [Compatibilidad binaria con Go](24-compatibilidad-binaria-con-go.md) | dsd, JSON/CBOR con reglas de Go, meta gencode de 34 bytes, mismo `db.sqlite`, `config.json` byte a byte. |
| **25** | [Notificaciones que no se olvidan](25-notificaciones-persistentes-portmaster-notifyd.md) | Portmaster → notifyd: mapeo, `replace` por cambio de estado, pipe síncrono que bloquea escrituras, carreras del puente, reconexión. |
| **26** | [Etapa 2: HTTP, TLS y firmas sin stdlib](26-etapa-2-http-tls-y-firmas-sin-stdlib.md) | Qué se escribe, qué se delega al SO (WinHTTP) y qué queda afuera; sockets en Windows, jess vs core:crypto, hooks `deps.odin`, bugs de Go. |
| **27** | [Etapa 3: un firewall de Windows probado sin cargar el driver](27-etapa-3-firewall-sin-driver.md) | Protocolo del kext contra archivos Rust/Go, kext falso por named pipe, datos del sistema sin admin, bugs de Go que cambian veredictos, gate local de History/Bandwidth. |
| **28** | [Etapa 4: DNS, TLS propio e historial](28-etapa-4-dns-tls-propio-e-historial.md) | DNS sin tocar el del sistema, TLS sobre SChannel, el hueco SNI/IP de DoH y los tests que deben fallar, nameserver TCP, inyecciones SQL de netquery, bases unix-like por cross-check. |
| **29** | [Etapa 5: SPN, red propia y bugs del compilador](29-etapa-5-spn-red-propia-y-bugs-del-compilador.md) | Red SPN self-hosted (zona de tokens e intel propios), rondas por capas de dependencia, primer binario Linux (objeto cruzado + gcc) en un VPS, un test colgado 6 h que destapó un bug de ABI de Odin en ChaCha20 AVX2, un use-after-free que sólo aparece sin debugger (minidump propio), pblind reconstruido vs fiel, inventario de deudas al cerrar. |
| **30** | [Etapa 6: el programa entero, sin tocar el sistema](30-etapa-6-el-programa-entero-sin-tocar-el-sistema.md) | Cablear 41 módulos y probarlo por reflexión, correr el binario real sin driver/admin/DNS del sistema (y la ACL sólo-admin que deja afuera a un proceso sin elevar), bugs de composición, portar sólo el subconjunto de cobra/text/template/diff que se usa, mTLS en Windows (CAPI vs CNG), programas de Go que no podían funcionar. |
| **31** | [Ronda unix: Linux desde Windows, y root sin riesgo](31-ronda-unix-linux-desde-windows.md) | Correr Linux en WSL desde Windows (espejos por agente y sus trampas), el primer barrido (115/143) y sus tres causas, trampas POSIX que Windows escondía (realpath, el fd 0, close que no despierta accept), root sólo dentro de network namespaces descartables, APIs simplificadas que perdían información de Go, un cliente D-Bus para tres usuarios, lo que salió mal en la coordinación. |
| **32** | [Desacople de Frameworks GUI (Qt6 → Nativo)](32-desacople-de-frameworks-qt-a-nativo.md) | Auditoría de acoplamiento, HAL vs shim (`compat.h`), reemplazo SDL2/OpenGL/FreeType2/AF_UNIX/inotify, build sin `moc`, y las 7 trampas post-mortem del caso `sioyek-qtless`. |
| **33** | [Estudio de Caso: imlib2, Biblioteca Multiformato](33-estudio-de-caso-imlib2-biblioteca-multiformato.md) | Exportar símbolos de una DLL (`C2375`), ruta de plugins relativa a la DLL (`GetModuleHandleEx`), `LOAD_WITH_ALTERED_SEARCH_PATH`, `DuplicateHandle` con LibTIFF, `:` de las letras de unidad, 24 loaders con vcpkg y los huecos SVG/PostScript. |
| **34** | [Estudio de Caso: rsync como Cliente Nativo](34-estudio-de-caso-rsync-cliente-nativo.md) | Port parcial bien delimitado (sólo subida), dos ganchos en upstream, `ssh.exe` detrás de sockets loopback, bugs de `--files-from` y `poll` sobre archivos, modos y dueños sintéticos, UTF-8 por manifiesto, datos personales en un fork público. |
| **35** | [Estudio de Caso: file/libmagic, de Autotools a CMake](35-estudio-de-caso-file-libmagic.md) | Leer `configure.ac` antes del shim, `WIN32` vs `_WIN32`, regex POSIX con PCRE2 (y su semántica distinta), `-z` sin `fork`, un programa que compila sus propios datos (`magic.mgc`), `-text` para datos de test, regresión de upstream, `C2375` y `.def`. |

> Los módulos 22–27 salen de la kata [`N6-portmaster`](../../../N6-portmaster/README.md): port de Portmaster de Go a Odin.

> Los módulos 18–21 salen de la kata [`N5-multiplexers`](../../../N5-multiplexers/README.md): dtach, abduco y dvtm. (14–17 quedan para la kata N4-notifications.)

> Los módulos 14–17 salen de la kata [`N4-notifications`](../../../N4-notifications/README.md): ports de dunst, herbe y tiramisu, y un daemon con historial SQLite.

> Los números 14–31 quedan reservados para las katas N4-notifications (14–17), N5-multiplexers (18–21) y N6-portmaster (22–31).

---

## 🛠️ Tecnologías Empleadas

- **Código Base Upstream**: OpenBSD `src` (`bin/`, `usr.bin/`, `lib/libc/`, `lib/libutil/`) y BusyBox `src` (para análisis comparativo de tamaño vs modularidad).
- **Compilador**: Microsoft Visual C++ (MSVC 19.50 / Visual Studio Developer Prompt vía `devmode.bat`).
- **Sistema de Construcción**: CMake 3.20+ configurado para builds reproducibles en modo `Release` y `Debug`.
- **Gestor de Paquetes**: VCPKG es opcional. Las dependencias header-only (por ejemplo `dirent`) se vendorizan en `compat/include/` para que el build no dependa de una ruta fija.
- **Capa de Compatibilidad**: `bsd_compat`, una **OBJECT library** (no `STATIC`) sin dependencias externas pesadas que proporciona una ABI POSIX/BSD transparente. El motivo está en los módulos 03 y 10.
