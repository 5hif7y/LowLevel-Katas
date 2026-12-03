# Pendientes del port de Portmaster

Regenerado el 2026-12-03 con toda la sesión (desde el 2026-11-19): los
pedidos, lo que quedó sin hacer o sin probar en los informes, las dos
auditorías (2026-11-25 y 2026-12-02) y el estado real de los repos ese día:
fork `port/odin` en `6c4d1983` (igual a `private`), este kata, libnativegui
`feat/portmaster-ui`, NVOL `fix/odin-core-simd-coexist`, y el paquete
`C:\Users\Shifty\DEV\pm-protect` (igual al fork).

Todo lo que el usuario pidió hacer está [hecho](#hecho). Lo abierto:

1. [Esperan al usuario](#esperan-al-usuario): sólo él puede hacerlo o decidirlo.
2. [Android: tareas y pendientes](#android-tareas-y-pendientes): lo que falta probar en el teléfono y lo conocido.
3. [Conocidos, sin arreglar](#conocidos-sin-arreglar): límites encontrados en el resto del port.
4. [App de escritorio (Windows): lo que falta](#app-de-escritorio-windows-lo-que-falta).
   [SPN: velocidad frente a Go](#spn-velocidad-frente-a-go).
5. [Demorados a propósito](#demorados-a-propósito): no se hacen hasta que lo pida.
6. [Limitaciones aceptadas](#limitaciones-aceptadas).

## Esperan al usuario

- [ ] **Protección real: probar en la VM.** Historia de las corridas:
  - 2026-11-26: dos bugs, arreglados (`2b8666cc`): `install.ps1` fallaba en
    `sc.exe create` (error 1639, comillas de `binPath=` en PowerShell 5.1;
    ahora `New-Service`), y `winkext-test` esperaba 50 paquetes y llegaban 6
    (ahora espera 5, con una conexión nueva cada vez).
  - 2026-12-01: cortó en `New-PSSession` recién vuelto al checkpoint
    (`b4c2d599`: espera el heartbeat y reintenta).
  - 2026-12-02: el heartbeat no contestó; con `-DiagOnly` la VM estaba bien,
    el invitado sólo tardó más de 5 min. Ahora espera hasta 15 min,
    reiniciando a los 7,5, y guarda estado y captura de la consola si falla
    (`86aa152b`, `b870f73c`). Además `vm_refresh_checkpoint.ps1`
    (`bc4f6702`) rehace el checkpoint sin la actualización de Windows que
    se reinstalaba en cada restauración.

  PowerShell como admin en el host (primero, si no se hizo,
  `vm_refresh_checkpoint.ps1` del mismo paquete):
  ```
  powershell -ExecutionPolicy Bypass -File C:\Users\Shifty\DEV\pm-protect\vm_test.ps1 -Bundle C:\Users\Shifty\DEV\pm-protect -CredentialFile D:\VMs\pm-kext-unattend\credentials.txt
  ```
  Corre `winkext-test` contra el driver real, instala, chequea la lista
  blanca, el bloqueo de `example.org` con su prompt (con el proceso que
  conectó) y desinstala. Resultado: `D:\pm-kit-results\protection.log`.
- [ ] **Protección real: instalar en la máquina**, si la VM dio bien.
  PowerShell como admin, después de `cd C:\Users\Shifty\DEV\pm-protect`:
  `powershell -ExecutionPolicy Bypass -File .\install.ps1`. Período de
  prueba de 30 min: sin `confirm.ps1` se desinstala solo.
  (`packaging/windows-odin/README.md` del fork.)
- [ ] **Auditar la rama de NVOL `fix/odin-core-simd-coexist`** (`4c2c833`,
  `54e90f8`; pusheada, sin mergear a `main`, que sigue en `6e60406`). El
  port usa una copia de `54e90f8` en `odin/lib/nvol`; `feat/oceanography`
  (otra sesión) ya se apoya en esa rama.
- [ ] **Huella SSH del VPS contra la consola del proveedor.** Coincide con
  la que reporta el servidor (`SHA256:YOAIaH…`), pero sólo la consola
  descarta una intercepción desde la primera conexión.
- [ ] **libnativegui: ¿borrar `backup/pre-reword-portmaster-ui`?** Branch
  local con la versión que tenía "Co-Authored-By" (mismo árbol que
  `feat/portmaster-ui`).

## Android: tareas y pendientes

Regenerado el 2026-12-03 con la app 0.11.3 (fork `port/odin`,
`packaging/android`). Todo lo de Android está acá; la limpieza de Android
sigue en [Demorados](#demorados-a-propósito).

**Verificado en el teléfono** (LG K50, 0.11.1, 2026-12-03): filtra y los
prompts salen por app; las listas de filtros cargan (501.769 dominios, unos
3,5 min después de Start); `resolv.conf` tiene los DNS del proveedor
(186.130.128.250, 186.130.129.250); el core queda en 161 MB residentes (antes
~245 MB); ningún crash desde la 0.9.2.

**Para probar en el teléfono:**

- [ ] **0.11.3** (en `~/pmapk`): las notificaciones agrupadas por app (un
  grupo por app en la barra, con un resumen silencioso de sus prompts) y un
  recuadro por app en la pantalla; el título de cada prompt es el nombre de
  la app. Lo de la 0.11.2 ya se vio en el teléfono: un prompt suena una vez y
  los reintentos salen en silencio.
- [ ] **Cambio de red**: pasar de Wi-Fi a datos y volver; en el log de la
  app, `resolv.conf: nameserver …` tiene que cambiar con cada red.
- [ ] **"Filter LAN too"**: con la opción prendida el ssh a Termux desde la
  PC deja de andar; al apagarla vuelve.
- [ ] **Arranque al reiniciar** el teléfono (si estaba prendido), y la
  sección "What the firewall sees" (Private DNS, VPN siempre activa y
  "Bloquear conexiones sin VPN").
- [ ] **Cortar una conexión abierta** cuando cambia su veredicto (una regla
  nueva, un prompt contestado): sólo probado por lectura (0.10.1).
- [ ] **El watchdog** reiniciando un core que se muere o que no toma la TUN
  en 2 min (y el corte tras 5 reinicios en 10 min): sólo corrió el reinicio
  por cambio de configuración.

**Sin forma de probarlo acá:**

- Las respuestas AAAA vacías con un hub del SPN elegido sólo por IPv4: tests
  unitarios de la respuesta, pero el camino completo necesita el hub del VPS
  prendido y IPv6 en el teléfono.
- La app en un perfil de trabajo (puertos por usuario): no hay un teléfono
  con perfil de trabajo.
- **arm64-v8a**: está en el APK desde la 0.11 (`ae7681d2`; OpenSSL 3.6.5 y
  SQLite 3.54.1 de Termux para aarch64, con SHA-256 verificado). Compila y
  linkea (AArch64, `/system/bin/linker64`, TLS alineado a 64), pero nunca
  corrió: el LG K50 tiene Android de 32 bits y acá no hay emulador ni qemu.

**Conocidos, sin arreglar:**

- Lo que la app no puede cerrar sola (la pantalla lo muestra): Private DNS
  con un proveedor, la VPN siempre activa con "Bloquear conexiones sin VPN",
  y link-local (fe80::/10), que queda fuera de la VPN.
- Con un hub del SPN sólo IPv4, las AAAA vacías valen para todas las apps,
  también las que no usan el SPN (el DNS lo pide el resolver del sistema), y
  un host sólo IPv6 no se alcanza mientras tanto.
- La primera importación de las listas tarda unos 3,5 min después de Start;
  mientras tanto no se filtra por listas (sí por reglas y prompts).
- Los reintentos se cuentan cuando el core vuelve a guardar el prompt (lo
  hace como mucho cada 10 s), no conexión por conexión.
- Memoria: 161 MB residentes en el teléfono; el heap del core (~108 MB en
  WSL) no está desglosado.

**Mejoras posibles** (no se hacen hasta que lo pidas): SACK en el stack TCP;
desglosar y bajar el heap del core.

## Conocidos, sin arreglar

Del port (de la auditoría del 2026-12-02; Android está [arriba](#android-tareas-y-pendientes)):

- `service/firewall/interception/iptables.odin`: un iptables anterior a
  1.4.20 (sin `--wait`) se rechaza; go-iptables usa el lock de xtables y
  anda. Sólo distros muy viejas.
- Los tests manuales contra el driver real (`interception_manual_test.odin`,
  `kextinterface/kext_manual_test.odin`, `-define:PM_KEXT_MANUAL=true`) no
  los corre ningún script; la prueba de la VM cubre el mismo camino.
- Unos 10 tests opcionales en vivo (`PM_PATROL_DOMAIN_TOOLS`,
  `PM_BINMETA_DESKTOP`, `PM_UPDATES_SMOKE`, `PM_MDNS_SMOKE`, `NETENV_SMOKE`,
  `NETENV_DBUS_LIVE`, `WNOTIFY_DBUS_LIVE`, `PM_DBUS_LIVE`,
  `PM_KEYRING_LIVE`, `PM_SPN_ACCESS_LIVE`) no están documentados ni los
  corre un script (son los que Go saltea).
- El barrido de Windows da 155 y el de Linux 156: `dbustest` es sólo Linux.

## App de escritorio (Windows): lo que falta

La auditoría del 2026-12-03 listó lo que la UI nativa no tenía frente a la
app de Angular + Tauri; se hizo todo el mismo día (ver [Hecho](#hecho)),
salvo lo que necesita cuenta de Safing. Queda:

- [ ] **Probar el instalador en la VM** (`vm_test.ps1`, ver Esperan al
  usuario): la actualización sobre una instalación existente, el acceso del
  menú Inicio, el inicio automático para todos los usuarios y la entrada de
  Aplicaciones (y su desinstalación con pedido de admin). Los scripts sólo se
  chequearon con el parser de PowerShell; el paquete de `pm-protect` ya está
  rearmado con todo.
- [ ] **En la máquina**: los globos de la bandeja como notificaciones del
  sistema, y la UI con varios usuarios.
- Menores, sin hacer: tema del ícono de la bandeja (claro/oscuro), el
  proceso padre y "crear perfil desde la ruta / cmdline" en el detalle de
  una conexión, "copiar ajustes de otro perfil", el bloqueo de ajustes por
  política, el panel de ajustes rápidos.

## SPN: velocidad frente a Go

Medido el 2026-12-03 en WSL con el test de ancho de banda de docks (los dos
en la misma máquina, Odin con `-o:speed`):

| Demora simulada | Odin | Go | Odin/Go |
|---|---|---|---|
| 200 ms | 8,9 Mbit/s | 11,1 | 80 % |
| 50 ms | 32-34 | 44-48 | 70-75 % |
| 10 ms | 44-75 | 202-206 | 25-35 % |

Por qué (perf): 73 % del tiempo en el kernel. Los `cond_signal` /
`cond_broadcast` de Odin hacen un syscall siempre, haya o no quien espere, y
el que despierta pelea por el mutex que el otro todavía tiene (13 % girando
en el slow path del mutex). Arreglado en el fork (`e78cda2e`): el `Event` de
los terminales sobre un futex con contador de durmientes, y la cola de flujo
sólo despierta si hay quien espere. Bajó el CPU (el mutex de 13 % a 7 %),
**no la velocidad**: el límite es otro. Cada mensaje cruza unos 6 hilos del
sistema (en Go son goroutines, cambios baratos), y en el test el reenvío
simulado entrega cada mensaje en 22 µs, sincrónico.

- [ ] **Siguiente paso**: medir el camino real (core + hub, no el test de
  docks) contra Go. La descarga de 1 MB por el SPN en WSL anda a ~320 KB/s
  (2,5 Mbit/s), muy por debajo de los 32 Mbit/s de docks: ahí está la
  pérdida grande, en crew/sluice/el túnel, no en docks.
- [ ] Bajar los saltos entre hilos por mensaje (juntar etapas o mover lotes
  de mensajes por despertar).

## Demorados a propósito

No se hacen hasta que el usuario lo pida.

- **Reportes de bugs** a Safing y a Odin, sin enviar. Borradores en
  `informes-locales/` (excluido de git):
  - a Safing (`safing-netquery-sqli.md`, `safing-other-findings.md`): las
    dos inyecciones SQL de netquery, los bugs de Go de [BUGS.md](BUGS.md), y
    que el observation-hub de Go nunca arranca su SPN;
  - a Odin: `fe_sqrt` de P-384 (`odin-p384-fe-sqrt.md`); el ABI de ChaCha20
    AVX2 (#7780, ya arreglado en dev-2026-11); los seis de 32 bits/Android
    de [BUGS.md](BUGS.md) 1.3, **sin borrador todavía**.
- **macOS**: 14 `PORT-TODO(darwin)`, sólo compilan. Necesita una Mac o un CI
  pago ([MACOS.md](MACOS.md), `odin/tests/macos`).
- **Driver propio** (Rust + WDK): sólo documentado,
  `odin/tests/winvm/OWN-DRIVER.md`.
- **Limpieza, después de las pruebas:**
  - la VM `pm-kext` (`Remove-VM pm-kext`) y `D:\VMs\pm-kext` (28 GB),
    `D:\VMs\pm-kext-unattend`, `D:\pm-kit`, `D:\pm-kit-dl`,
    `D:\pm-kit-results`. Hacen falta para la prueba de la VM, y
    `build_bundle.sh` toma el driver de `D:\pm-kit`;
  - Android: `D:\Android` (SDK, NDK, build-tools: ~3 GB); en el teléfono
    `~/pm`, `~/pmapk` y `apkserve` sirviendo en el puerto 8765;
  - `pblind_ref.py` en el scratchpad de la sesión;
  - los 5 `.bak` que un agente borró de `/tmp` el 2026-11-19 (`llog.rs.bak`,
    `pt.bak`…) no se recuperan: regenerarlos si otra sesión los usaba;
  - al mergear este kata con N5 va a haber un conflicto chico en la tabla de
    módulos del README.

## Limitaciones aceptadas

No se hacen salvo pedido.

- Ed25519 en TLS en Windows (`ACCEPTED(ed25519-windows)`; "ECDSA es
  suficiente").
- Sin `recover`: un worker o handler que entra en pánico tira el proceso.
- DoH sin HTTP/2.
- pprof y stacks devuelven 501.
- El CLI de jess no se porta.
- RSA de más de 4096 bits y algunas combinaciones de hash de RSA: no están.
- pblind sin P-224 ni P-521.
- Diferencias menores en lib/dns y navigator (`Time.String`).
- sluice sin `SetDeadline` (`ACCEPTED(unused-by-portmaster)`), Hub sin
  `get_accessor`.
- Sin login de Safing: el usuario no quiere cuenta. La app de Android no
  trae red SPN: sólo una self-hosted del usuario.
- `ACCEPTED(...)` en el código: 32. `PORT-TODO` fuera de darwin: 0.
- Avisos de stack-reference de dev-2026-11: los 13 casos `&waker` revisados
  son falsos positivos.

## Hecho

- 2026-12-03, fork `26c17321` a `77bf91ba`: **la app de escritorio, todo lo
  que faltaba** (la auditoría de ese día), salvo el driver (se usa el de
  Safing) y lo que necesita cuenta:
  - una sola UI por sesión, arranque en la bandeja (`--background`),
    posición guardada, bandeja como la original (pausar sólo el SPN, SPN
    on/off y estado, apagar el core), "Start the Portmaster service";
  - prompts: siempre encima, flechas entre prompts, agrupados por app con
    permitir/bloquear todo y la acción por defecto de la app;
  - notificaciones que no son prompts, con acciones y Dismiss, y globos de
    la bandeja para avisos y errores (no hace falta el notifyd);
  - herramientas (reiniciar el core, caché DNS, historial, actualizaciones,
    info de depuración, carpetas, versión) y las últimas 24 horas;
  - monitor: agrupar, rango de tiempo, gráfico, detalle de la conexión con
    el motivo y el ajuste que decidió;
  - apps: pestaña Profile (nombre, ícono, huellas, interruptores, país de
    salida del SPN, estadísticas, exportar/importar, unir, borrar);
  - SPN: leyenda y ruta al hub elegido; settings: árbol de listas de
    filtros, ayuda, exportar/importar, "Restart now";
  - introducción del primer arranque y página Help;
  - instalador: actualización sobre una instalación existente, menú Inicio,
    inicio automático para todos los usuarios, entrada en Aplicaciones (con
    desinstalación); la UI se arma como programa de Windows (sin consola).

  Pruebas: `--selftest` 27/27 contra un core de prueba (puerto 818), capturas
  de todas las páginas, y en la máquina: arranque oculto, segunda instancia
  que trae la primera, cerrar a la bandeja con la posición guardada. El
  instalador, sólo con el parser de PowerShell (falta la VM).

- 2026-12-03, fork `41005bb2` y `ce12315a`: **Android 0.11.1 y 0.11.2**,
  después de probar la 0.11 en el teléfono:
  - las listas de filtros **nunca habían cargado en la app** (desde el
    primer build): el SQLite de Termux buscaba su carpeta temporal en la de
    Termux y cada importación fallaba con "disk I/O error (10)"; ahora el
    core tiene la suya (`SQLITE_TMPDIR`, `TMPDIR`). Verificado en el
    teléfono: 501.769 dominios;
  - `resolv.conf` quedaba en 8.8.8.8: Android 10 informa la VPN como red por
    defecto incluso a la app excluida; ahora sigue las redes reales.
    Verificado: los DNS del proveedor;
  - 0.11.3 (`81cc41ca`): prompts agrupados por app, en la barra de
    notificaciones y en la pantalla;
  - 0.11.2: cada prompt alerta una vez; los reintentos de la app, como
    notificación silenciosa y en la pantalla (el core re-guardaba el prompt
    cada vez que la app reintentaba, y la app volvía a alertar).

- 2026-12-03, fork `af5536fc`: **Android 0.11**, todo lo que quedaba de la
  lista de Android:
  - batería: los relays de `tunstack` duermen en ppoll con un eventfd por
    flujo, sin polling; 20 conexiones quietas no agregan despertares (antes
    ~600 en 6 s);
  - `resolv.conf` sigue a la red: la app lo reescribe al cambiar de red y
    netenv lo incluye en su chequeo, así recarga los resolvers;
  - el OPT agregado anuncia el buffer real de la app (512 por UDP) y se saca
    de la respuesta;
  - el shim: `fork`, `dup2`, `poll`, `ppoll` y `eventfd2` **no** los bloquea
    el seccomp de Android 10 (medido en el teléfono con
    `packaging/termux/sysprobe.c`): no hace falta emularlos;
  - tráfico fuera de la VPN: opción para filtrar la LAN, aviso de Private DNS,
    estado de la VPN siempre activa, arranque al reiniciar, puertos por
    usuario para el perfil de trabajo;
  - hub sin IPv6: AAAA vacías mientras el hub se eligió sólo por IPv4, así
    las apps van por IPv4 a través del SPN en vez de chocar con IPv6;
  - graph.facebook.com atribuida a `android.dns-resolver`: el log del
    teléfono (0.9.2) la muestra; era el bug de las respuestas de dueño que se
    corrían a la consulta siguiente, arreglado en 0.10.1 con los ids (el test
    de la respuesta tardía lo cubre);
  - escalado de ventana TCP: 60-98 MB/s de bajada y 45-53 de subida contra
    un servidor local (antes 31-64 y 22-40);
  - arm64: el APK lleva los dos cores (`ae7681d2`; ver Sin probar);
  - memoria: geoip mapeado en vez de leído (dos archivos de 53 MB): 129 MB
    residentes contra 226 MB, en WSL con la intel real.

  Pruebas: tunstack 12/12 (con el ancho de banda local), Android 11/11 (con
  DNS sin EDNS y conexiones quietas), unit tests de androidtun (3), netenv
  (52), mmdb (6) y geoip (6); el core compila para Windows, macOS, Linux,
  arm32 y arm64.

- 2026-12-03, fork `500edacb`, `9d06c350`: **arreglos de la auditoría de
  Android/SPN** (app 0.10.1). Las cuatro graves: la fuga de la arena temporal
  por hilo (los hilos ya no llevan `init_context`), las consultas de dueño con
  id (una respuesta tardía ya no corre a las demás), el DNS por TCP lo
  contesta el core (nunca sale), y la app ya no se cae sin API. Las medias:
  topes de flujos y consultas, lápidas para UDP bloqueado, la carrera de fd,
  cortar flujos cuyo veredicto cambió, la API key sólo tras el anuncio del
  core por el socket de control (Android no puede nombrar al dueño de un
  socket fuera de la VPN: el primer intento, con getConnectionOwnerUid, dejó
  a la app sin API en el teléfono), DNS sólo al nameserver propio, watchdog
  del core, reinicios sin bajar la VPN, `config.json` atómico, NAT64,
  "Share log" sólo para Termux, sin `--devmode`, `chown32` en el shim. Docs:
  README de Android, `STAGES.md`, `packaging/README.md`. Pruebas:
  tunstack 9/9, Android 9/9 (nuevas: DNS por TCP a 8.8.8.8, respuesta de
  dueño tardía), SPN 8/8, unit tests; en el teléfono la API conecta y los
  prompts salen por app.

- 2026-12-02, fork `7be9c42d`: **Android: SPN propio** (app 0.9.2). La app no
  trae red SPN; "Your SPN" importa los archivos de cliente de una red
  self-hosted (`spnclient gen-zone -client-file`, `gen-intel`) y activa el
  SPN con ellos. El core entrega las conexiones al SPN dentro del proceso
  (`sluice.deliver` por un socket pair, sin escuchar en el puerto 717), con
  ruteo "home" para una red de un hub y, si el hub no tiene IPv6 y el
  teléfono sí, elige el hub por IPv4 (desvío de Go; IPv6 queda bloqueado).
  Arreglado en el camino: la pila de hilos y las arenas temporales llenaban
  los 3 GB de 32 bits (2,2 GB → 640 MB). Probado: WSL con un hub local
  (`odin/tests/androidtun_spn_netns.sh`, 8/8: HTTPS, 1 MB, UDP/NTP por el
  hub) y el teléfono contra un hub en el VPS (salidas vistas en el hub;
  puerto abierto sólo durante la prueba, después cerrado y borrado).

- 2026-12-02, fork `f206c4bc`, `d7dd2f72`, `033be2fa`: **Android, paso 3:
  control por app de todas las apps** (app 0.6). Todo el tráfico entra a la
  VPN; el core lo reenvía con `lib/tunstack` (TCP/UDP en espacio de usuario)
  y su firewall decide cada conexión con el PID virtual de la app que Android
  dice que es dueña (`interception/androidtun`). El UID 1051 (DnsResolver) es
  el resolver del sistema, así el dominio llega a la conexión de la app.
  Probado: WSL con TUN real (9/9 del stack, 8/8 con el core: "connection
  org.test.app … to example.org blocked: denied by rule: domain matches
  example.org") y en el teléfono (prompts por app, p. ej.
  `com.google.android.gms` a `mtalk.google.com`). La red local queda fuera de
  la VPN (el ssh a Termux sigue andando). La versión se ve en la app y en el
  nombre del APK (`portmaster-odin-0.6-odin.apk`).

- 2026-12-02, fork `5ddcddcc`: **Android, paso 2: la app** (`packaging/android`,
  `dev.pmodin.app`, Android 10+, armeabi-v7a, sin Gradle). VpnService con
  ruta sólo a su DNS virtual; cada consulta va al core con una opción EDNS
  (token por arranque, UID, paquete); el core (`--android`) la atribuye a un
  proceso y un perfil por app y, con "ask", pregunta en el DNS (Portmaster
  pregunta en la conexión IP, que esta VPN no ve). Prompts por websocket
  (API key) como notificaciones de Android. Probado en el teléfono: VPN
  arriba, consultas respondidas por el core, intel descargada y verificada
  (CA de Android como `SSL_CERT_FILE`), prompts visibles. Límite medido: la
  mayoría de las apps aparece como UID 1051 (ver Demorados).

- 2026-12-02, fork `b4b8af04`: **Android, paso 1 (Termux)**. portmaster-core
  para linux_arm32 corre en el teléfono (LG K50, Android 10, sin root) con
  `--disable-interception --unprivileged`: API (`Pong.`), DNS propio en
  127.0.0.1:15354 respondiendo, descarga y verificación de intel (filtros).
  `packaging/termux/build_termux.sh` (compila acá, linkea en Termux) y
  `pm-termux.sh start|stop|status`. Hizo falta: un shim C para bionic
  (errno, stubs de libbpf, TLS alineado a 32, emulación de `statx` y de las
  syscalls de ruta que el seccomp de Android 10 bloquea), parchear tres bugs
  del core de Odin en 32 bits en una copia de la distribución (no en el Odin
  instalado; [BUGS.md](BUGS.md) 1.3), y en el port: NVOL sólo en amd64/arm64,
  libbpf sin `vsnprintf` fuera de amd64, `resolv.conf` de Termux.
- 2026-12-02, fork `e094cc6e`: las dos carreras de tests. `firewall_test`
  tenía la misma que netquery (con un retardo de 20 ms en el hueco: 4/4
  fallaban, ahora 12/12 pasan); `verify_hub_ip` dejaba `spn/publicHub/ip4` y
  los transportes configurados y `measure_hub` fallaba si corría después
  (orden forzado: 0/5 antes, 5/5 después, en Windows y Linux). Sólo tests:
  en producción Go tiene el mismo orden.
- 2026-12-02: **el hub en Linux detecta su IP**. Con la función que usa el
  hub (`netenv.get_assigned_global_addresses`), en el VPS: `147.93.146.168`
  (la de `eth0`; IPv6 sólo link-local, no pone ninguna); en la laptop Arch
  detrás de NAT ignora la IPv4 privada y toma la IPv6 global, como Go.
- 2026-12-02: **ancho de banda de docks en Windows: a la par de Go**. Medido
  sin carga, `-o:speed`: 28–38 Mbit/s (mejores 33,7 y 37,9) contra 32 de Go
  en Windows y 35–43 de Go en WSL. Los 20–26 eran con carga o de antes de
  `f0c660cb`. No es SIMD: el techo es el control de flujo del protocolo
  (ventana de 1000 mensajes, 50 ms por tramo; Go tiene el mismo TODO).
- 2026-12-02: borrado `/root/spn-test` del VPS. `vm_refresh_checkpoint.ps1`
  (fork `bc4f6702`): el checkpoint de la VM tenía una actualización de
  Windows pendiente que se reinstalaba en cada restauración.

- 2026-12-02, `3339eabf`: jess usa el ChaCha20-Poly1305 de NVOL
  (`odin/lib/nvol`, copiado de NVOL `54e90f8`; `-define:JESS_CHAPO=core`
  vuelve a core:crypto). `odin/tests/nvol_chapo` (contra core:crypto,
  RFC 8439 2.8.2, tags malos) y los tests de jess, captain, terminal, docks
  y crew pasan en `-debug` y `-o:none`; jess compila con `-vet` para Linux y
  macOS. Para que compile hizo falta arreglar NVOL, en su rama
  `fix/odin-core-simd-coexist` (`4c2c833`, `54e90f8`; pusheada, sin
  mergear a su `main` hasta auditarla): tres intrinsics declarados con otros tipos que
  `core:simd` y 35 errores de `-vet`. Su `harness/verify.sh` pasó entero.

- 2026-12-01, `b4ffe15d`: jess vuelve al ChaCha20 por defecto de Odin
  (`.Simd256`); dev-2026-11 arregló #7780. Verificado con
  `odin/tests/chacha20_simd` (ahora chequea Simd256 por defecto) y los tests
  de jess, captain, terminal, docks y crew en `-debug` y `-o:none`; coincide
  con la auditoría de NVOL (`docs/AUDIT_ODIN_CHACHA20.md`).

Commits del fork (`port/odin`, remoto `private`) salvo que diga otra cosa.

**Lo que esperaba una decisión**

- **Go 1.27.4 en WSL** y los vectores contra Go real (`942be2a6`,
  `odin/tests/govectors/`): dsd, hub, terminal, docks, navigator, pblind y
  tokens idénticos. bbolt importa una base escrita por Go. El DOT del
  navigator **no** era idéntico: arreglado al layout de gographviz.
- **Protección real** (`6339efb5`, `31421059`, `packaging/windows-odin/`):
  - bloquear por defecto (prompt de 60 s), con una lista blanca: Anthropic,
    Claude, DeepSeek, GitHub, el VPS, Microsoft, Localhost y LAN (WSL);
  - el prompt muestra la ruta del ejecutable que hizo la conexión;
  - `install.ps1` instala con período de prueba y se desinstala solo; también
    `rollback.ps1`, `confirm.ps1` y `vm_test.ps1`;
  - `winkext-test` habla el protocolo v2 del driver.

  Paquete armado en `C:\Users\Shifty\DEV\pm-protect`. Falta que el usuario
  lo corra (arriba).
- **Diálogos X11 propios en C** (libnativegui `f789c2b`): message box, menú
  emergente, abrir y guardar archivo. Sin código GPL.
- **Odin dev-2026-11 nativo en WSL** (`/root/odin-2026-11/odin`, LLVM 22;
  `f2f36a5e`): `wsl_test.sh` lo usa.

**UI y libnativegui**

- libnativegui (`2ebcc30`, `f789c2b`, `251e64e`, `5668cf8`; sin
  Co-Authored):
  - X11 con varias ventanas;
  - portapapeles con INCR, bandeja XEmbed, menú contextual, XIM;
  - polígonos con antialiasing.
  - `analyse.c` ya no lee variables sin inicializar (los C4700).
  - Tests: `gw_ext_test`, `gw_ui_test`, `gw_dialog_test`.
  - **CMake en Linux**: configura y compila `libnativegui.a` con
    `NATIVEGUI_X11_DIALOGS=ON` (WSL, cmake del sistema).
- UI (`e83a99f8`, `73be0635`):
  - ventana de prompt separada;
  - pestaña **App settings** (opciones `settable-per-app`);
  - API key (`PM_API_KEY` / `--api-key`);
  - contorno de Natural Earth 110m en el mapa;
  - `--list-prompts` / `--answer`;
  - selftest 26/26, con y sin API key.
- **Mapa del SPN con un hub real**: hub self-hosted en el VPS por su IP
  pública (puerto abierto sólo mientras duró la prueba, después cerrado y
  limpio).

**Port**

- **Tests intermitentes** (`f0c660cb`): resolver, netquery, docks
  (capacidad, latencia), mgr, core_e2e, crew y patrol. Bajo carga: resolver
  0/160, mgr 0/48, core_e2e 0/20, patrol 40/40.
  - Dos eran bugs: el servidor TCP de prueba del resolver perdía el framing,
    y `spn/terminal` dejaba registrada una operación detenida (crew: el
    terminal y su crane quedaban vivos 5 min). Leaks en Linux: 0/56.
- **`PermanentAcceptFinal`**: ya estaba desde el 2026-11-24 (`6e5860c1`); la
  auditoría lo listó por error.
- **Credenciales de proxy en httpclient** (`e029c922`): Basic
  `Proxy-Authorization`. Era el último `PORT-TODO` suelto.
- **Nunca ejecutados, ahora probados:**
  - el chequeo de portal atado a la IP local, con un cliente HTTP mínimo
    sobre `tls.dial_plain` (`5bec1713`);
  - `verify_hub_ip`, la respuesta offline del nameserver y los comandos
    nft/ip/iptables de ivpn en Linux con privilegios (`c35fb4ba`);
  - el observation-hub contra un hub vivo (`e029c922`). Se arregló de paso:
    nunca arrancaba el SPN, tampoco en Go;
  - `winkext-test` v2 (`31421059`, corre en la prueba de la VM).
- **Menores** (`e029c922`):
  - el regex de fingerprint ahora recorre como `allMatches` de Go;
  - `WarningLastUpdated` vuelve a ser un tiempo (bytes iguales a Go);
  - lib/dns lee los floats hex y el `0xFF` crudo en base32;
  - netenv libera los datos del evento de portal;
  - el ICO se elige como go-ico.
- **Servidor de cuentas de Safing** (1 min la primera consulta): era el
  antivirus escaneando el exe recién compilado en `%TEMP%`. Los binarios de
  prueba ahora van a `temp-build/` (`132e925e`).

**Antes, en la misma auditoría**

- Barrido de Linux con dev-2026-11: 155/155 (`e2e03c12`). Encontró:
  - el ícono de las notificaciones apuntaba al árbol de fuentes;
  - `lib/tls` en Linux devolvía EOF en vez de Closed después de `close()`;
  - un test de `spn/access` con una fecha fija que ya venció.
- libnativegui: se sacó "Co-Authored-By" de los commits de la branch
  (force-push).
