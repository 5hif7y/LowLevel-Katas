# Módulo 34: Estudio de Caso — rsync como Cliente Nativo de Windows

Los módulos 11, 12 y 13 nacieron de este port: procesos y transporte, paths y `argv`, y la matriz de seguridad. Este módulo los junta en un solo caso, de punta a punta: qué se portó de [rsync](https://github.com/RsyncProject/rsync) (rama `master` de upstream, octubre de 2026), qué se dejó afuera a propósito, qué bugs aparecieron al probarlo, y qué falta.

El objetivo era concreto: **subir carpetas desde Windows a un servidor Linux por SSH**, con el `ssh.exe` que trae Windows, sin Cygwin, MSYS, WSL ni `cygpath`. Ese recorte decide toda la arquitectura.

> **Lección transversal:** un port parcial bien delimitado es más útil que uno completo a medias. rsync nativo sólo sube; todo lo que necesita `fork()` corta con un error claro (código 4) en lugar de fallar en silencio.

---

## 1. Alcance: un *uploader*, no un rsync completo

```text
Archivos en Windows  --ssh.exe-->  rsync normal de UNIX en el servidor
```

| Funciona | No funciona (a propósito) | Por qué |
| :--- | :--- | :--- |
| `rsync -av C:\sitio\ user@host:/var/www/sitio/` | copia local → local | el emisor y el receptor locales se separan con `fork()` |
| `--delete`, `--remove-source-files` | bajar remoto → local | mismo motivo: el receptor local necesita `fork()` |
| `--files-from=C:/lista.txt` | modo daemon (`rsync://`) | otro transporte, sin pedido |
| `-e "ssh -i clave"` | ACLs, xattrs, symlinks, hardlinks | no hay mapeo sin pérdida (ver módulo 13) |
| nombres UTF-8 (`año.txt`) | `--atimes`, `--crtimes` | no se anuncian ni se aceptan |

La idea a reutilizar: **elegir el lado del protocolo que no necesita la primitiva que falta**. El emisor de rsync puede correr en un solo proceso; el receptor no.

---

## 2. Dos ganchos y una capa: tocar upstream lo mínimo

El código de rsync queda intacto salvo dos puntos:

1. `CMakeLists.txt` compila los objetos normales de rsync más `win32/src/*`.
2. `main.c` llama a `win32_normalize_argv_paths()` **antes** de que `check_for_hostspec()` decida qué argumento es remoto.

Todo lo demás entra por `win32/include/compat.h`, forzado con `/FI` (módulo 04), e implementado en `win32/src/compat_win32.c` y `win32/src/pipe_win32.c`. Los headers que upstream genera con `awk` (`proto.h`, `help-rsync.h`, `daemon-parm.h`) se versionan en `win32/generated/` con un script para regenerarlos, así el build con MSVC no necesita herramientas UNIX.

Ventaja práctica: actualizar a una versión nueva de rsync es un `rebase` con dos conflictos posibles, no doscientos.

---

## 3. Transporte: `ssh.exe` detrás de sockets

rsync hace todo su I/O con `poll()` sobre descriptores no bloqueantes. Los pipes anónimos de Windows no son *pollables* con `WSAPoll`. La solución (detallada en el módulo 11):

- `pipe_win32.c` reemplaza `piped_child()`: lanza `ssh.exe` con `CreateProcessW` y pipes normales;
- dos hilos bombean cada pipe hacia un **par de sockets TCP en loopback**;
- rsync sólo ve sockets no bloqueantes, y su `poll()` (traducido a `WSAPoll`) funciona sin cambios.

---

## 4. Bugs que aparecieron al probar (y su forma general)

| Síntoma | Causa | Forma general |
| :--- | :--- | :--- |
| `C:\dir host:/dst` intenta conectarse al host `C` | `check_for_hostspec()` ve `C:` como `host:` | toda sintaxis con `:` choca con las letras de unidad (también en imlib2, módulo 33) |
| `--files-from=C:/lista.txt` también va al host `C` | esa opción se evalúa en `options.c`, antes de la normalización de `argv` | normalizar **cada** lugar donde entra una ruta, no sólo `argv` |
| "building file list" gira para siempre con `--files-from` | `win32_poll()` sólo consideraba sockets y pipes; un archivo común nunca quedaba "legible" | en POSIX un archivo regular siempre está listo para `poll`; el shim debe reproducirlo |
| archivos subidos con permisos `0666` o `0777` | Windows sólo tiene el bit de sólo lectura | sintetizar modos razonables: `0644` (`0444` si es de sólo lectura, `0755` para `.exe/.bat/.cmd`), directorios `0755` |
| dueño desconocido en el servidor | no hay uid/gid locales | usuario y grupo `windows` (1000); `--no-owner --no-group` para no tocarlos |
| `año.txt` llega como bytes ANSI | la página de código del proceso no es UTF-8 | `rsync.manifest` con `activeCodePage=UTF-8` + `setlocale(LC_CTYPE, ".UTF8")` (Windows 10 1903+) |
| `"C:\mi sitio\" host:/dst/` llega como un solo argumento | el CRT lee `\"` como comilla literal | documentarlo: terminar rutas con `/` o `\\` (módulo 12) |

Una regla de host de una sola letra cierra la ambigüedad: `h:/tmp` siempre es la unidad `H:`. Para un servidor de nombre corto se usa un alias de dos o más letras en `~/.ssh/config`.

---

## 5. Probar sin servidor: un `ssh` falso

`win32/test/fake-ssh.ps1` se hace pasar por `ssh`: descarta el argumento de host y ejecuta el rsync remoto dentro de WSL. Con eso la prueba de punta a punta corre en una sola máquina:

1. subida inicial → comparar bytes del destino;
2. segunda corrida → debe transferir sólo la lista de archivos (incremental);
3. variantes con `-n`, barra final con `\`, `--files-from`, `--delete`, `--remove-source-files`.

Lo que esa prueba **no** cubre es el servidor real: distinta versión de rsync, distinto `ssh`, latencia. La prueba contra el servidor de destino sigue pendiente.

---

## 6. Auditoría antes de publicar: datos personales en un fork público

El port se hizo dentro de un fork público. Al auditarlo aparecieron rutas locales, nombres de host y scripts de despliegue personales en commits ya hechos. Lo que se aprende:

- **Auditar antes del primer push.** Un `git push --force` no borra un commit de GitHub: sigue accesible por su hash (y por los PRs que lo referencien). Quitarlo de verdad requiere pedirlo al soporte de GitHub.
- Limpiar en una rama nueva y guardar la versión vieja en una rama de respaldo **local** (`backup/...`) que nunca se sube.
- Ejemplos de uso con valores genéricos (`user@vps`, `C:\Users\me\site`), nunca los reales.
- Revisar también mensajes de commit, `.gitignore`, scripts de prueba y logs, no sólo el código.

---

## 7. Pendientes

- [ ] Probar contra el servidor real con el `ssh.exe` de Windows.
- [ ] `local_child`: correr el receptor en un hilo o relanzando `rsync --server` como proceso, para habilitar copias locales y bajadas.
- [ ] Symlinks y hardlinks (requieren decidir qué hacer sin privilegio de *SeCreateSymbolicLink*).
- [ ] `--atimes`/`--crtimes` (Windows sí tiene fecha de creación: es un caso donde Windows tiene **más** información que POSIX).
- [ ] Archivos dispersos (*sparse*), ACLs y xattrs.
- [ ] Rutas largas (`\\?\`) y pasar las APIs de archivos a `W` en lugar de depender de la página de código UTF-8.
