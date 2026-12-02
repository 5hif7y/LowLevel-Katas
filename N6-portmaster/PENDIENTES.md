# Pendientes del port de Portmaster

Auditoría del 2026-11-25, cerrada el mismo día; regenerada el 2026-12-01. Fuentes: todos los pedidos
de la sesión (desde el 2026-11-19), todo lo que quedó sin hacer o sin
verificar en los informes, y el estado real de los tres repos (fork
`port/odin`, este kata, libnativegui `feat/portmaster-ui`).

Lo que el usuario pidió hacer está [hecho](#hecho-2026-11-25). Quedan dos
listas: lo que espera al usuario y lo **demorado a propósito**.

## Esperan al usuario

- [ ] **Protección real: volver a probar en la VM.** La primera corrida
  (2026-11-26) encontró dos bugs, arreglados en el fork (`2b8666cc`) y
  copiados al paquete de `pm-protect`:
  - `install.ps1` fallaba en `sc.exe create` (error 1639: PowerShell 5.1
    rompe las comillas de `binPath=`); ahora usa `New-Service`;
  - `winkext-test` esperaba 50 paquetes y llegaron 6 (con aceptación
    permanente el driver manda uno por conexión); al matarlo a los 90 s
    quedaba cargado el servicio del driver. Ahora espera 5, con tráfico que
    abre una conexión nueva cada vez.

  La segunda corrida (2026-12-01) cortó en `New-PSSession` justo después
  de volver al checkpoint (el invitado todavía se estaba despertando).
  `vm_test.ps1` ahora espera el heartbeat y reintenta 6 minutos,
  reiniciando el invitado una vez a la mitad (`b4c2d599`, copiado a
  `pm-protect`). La tercera (2026-12-02): el heartbeat nunca contestó
  ("No Contact" 3 min, y tampoco después de reiniciar): el invitado no
  arranca Windows o no tiene los servicios de integración. `vm_test.ps1`
  ahora guarda el estado y una captura de la consola de la VM
  (`D:\pm-kit-resultsm-*.png` y `vm-*.txt`, `86aa152b`); con `-DiagOnly`
  sólo hace eso, sin tocar la VM. Con `-DiagOnly` (2026-12-02) la VM
  estaba bien (heartbeat OK, 32 min arriba): el invitado sólo tardó más de
  5 min en contestar. Ahora espera hasta 15 min, reiniciando a los 7,5, y
  la captura ya no rompe (`b870f73c`).

  La VM `pm-kext` sigue en Hyper-V, con el checkpoint `before-protection`;
  `vm_test.ps1` vuelve a él solo antes de cada corrida. PowerShell como admin
  en el host:
  ```
  powershell -ExecutionPolicy Bypass -File C:\Users\Shifty\DEV\pm-protect\vm_test.ps1 -Bundle C:\Users\Shifty\DEV\pm-protect -CredentialFile D:\VMs\pm-kext-unattend\credentials.txt
  ```
  Corre `winkext-test` contra el driver real; después instala y chequea la
  lista blanca, el bloqueo de `example.org` con su prompt (que dice qué
  proceso hizo la conexión) y la desinstalación. El resultado queda en
  `D:\pm-kit-results\protection.log`. (`reattach_vm.ps1` sólo hace falta si
  la VM se saca de Hyper-V.)
- [ ] **Protección real: instalar en la máquina.** Si la VM dio bien,
  PowerShell como admin, **parado en** `C:\Users\Shifty\DEV\pm-protect`
  (`cd` primero: abre en `system32`):
  `powershell -ExecutionPolicy Bypass -File .\install.ps1`. Entra en período
  de prueba de 30 min: sin `confirm.ps1` se desinstala solo. Pasos y
  detalles: `packaging/windows-odin/README.md` del fork.
- [ ] **Auditar la rama de NVOL `fix/odin-core-simd-coexist`** (`4c2c833`,
  `54e90f8`; pusheada, sin mergear a `main`). El port usa una copia de
  `54e90f8` en `odin/lib/nvol`; `feat/oceanography` (otra sesión) ya se
  apoya en esa rama.
- [ ] **Huella SSH del VPS contra la consola del proveedor.** Coincide con
  la que reporta el servidor (`SHA256:YOAIaH…`), pero eso no descarta una
  intercepción desde la primera conexión: sólo la consola del proveedor lo
  hace.

## Auditoría del 2026-12-02 (Android, SPN, NVOL, Termux): sin arreglar

Revisión de `d352a69f..7be9c42d` (tres revisores + verificación propia).
Barridos: Windows 155 (+ `dbustest`, sólo Linux, ya conocido), Linux
156/156, `androidtun_netns.sh` 8/8, `androidtun_spn_netns.sh` 8/8.

Graves (verificados en el código):
- **Fuga de la arena temporal por hilo** (tunstack, androidtun): los hilos se
  crean con `init_context`, y entonces `core:thread` no libera la arena al
  terminar; además los relays nunca llaman `free_all` (una descarga de 1 GB
  crece ~2 GB de arena). Explica los 1,3 GB de malloc del teléfono: con uso
  largo el core se queda sin memoria.
- **Respuestas de dueño sin id** (androidtun ↔ CoreLink): un timeout de 2 s
  deja la respuesta tardía en el socket y desde ahí cada conexión recibe el
  dueño de la anterior (reglas y prompts de la app equivocada).
- **DNS por TCP redirigido sale directo** (tunstack `set_verdict`): el
  firewall pide reroute al nameserver para TCP/53 también, pero sólo se
  aplica a UDP; TCP a 8.8.8.8:53 va al destino real, y TCP a 10.111.0.2:53
  (reintento por respuesta truncada) sale a la red real.
- **La app se cae** al tocar Allow/Ask/Block o un prompt con la API
  desconectada (`ApiClient.update`: `out` null, NPE no atrapada); también
  con un frame de WebSocket cortado o enorme. Se cae la app y con ella la VPN.

Medios:
- Sin tope de flujos/hilos; un UDP bloqueado vuelve a crear flujo, hilo y
  consulta al app por datagrama (fallo de `thread.create` deja flujos
  colgados).
- Carrera de fd en los relays (recv sobre un fd que otro hilo cerró y
  reutilizó) → datos de otra conexión.
- Las conexiones ya aceptadas no se reevalúan (documentado como límite; los
  prompts contestados "block" tampoco cortan las abiertas).
- La app manda la API key admin a lo que escuche en 127.0.0.1:8817, y el
  core manda el DNS de todo el teléfono (con el token EDNS) a lo que escuche
  en 127.0.0.1:15354: otra app puede ocupar esos puertos antes.
- Nadie vigila el core: si muere o no recibe el TUN, todo queda sin red
  (falla cerrado) con la UI diciendo "Running".
- `config.json` se reescribe en el lugar: uno truncado impide arrancar para
  siempre.
- Stop / restart bloquean el hilo principal hasta 10 s; en el restart hay
  una ventana sin TUN.
- Tráfico fuera del TUN no documentado: NAT64 (64:ff9b::/96), Private DNS
  estricto, perfiles de trabajo, todo el LAN.
- "Share log" y `pm-termux.sh --devmode` exponen el log / la API entera a
  cualquier app del teléfono.
- SPN: un par UDP con el escritor bloqueado no se puede cancelar hasta que el
  flujo vence (plausible).

Menores: UDP perdido entre el veredicto y el arranque del relay; polling
cada 200 ms por conexión TCP (batería); reaper con reloj de pared; DNS
reenviado sólo por IPv4 y OPT de 4096 agregado; fd del hello malo no se
cierra y sin CLOEXEC; sin `SO_PEERCRED` en el socket de control; el shim
emula `chown` (182) pero Odin usa `chown32`/`lchown32`; apkserve muere con
SIGPIPE; `ACTION_ANSWER` devuelve START_STICKY con la VPN parada;
`resolv.conf` sólo al arrancar; README de Android nombra el APK 0.6;
`STAGES.md` y `packaging/README.md` no mencionan Android/Termux;
`build_termux.sh` dice "dos bugs" y lista tres parches; los barridos de
Linux copiaban `temp-build/` al espejo (arreglado).

Sanos según la revisión: parsing y checksums del TUN, máquina TCP, orden de
locks y refcounts normales, token EDNS (tiempo constante, no se puede
falsificar), entrega al SPN (falla cerrada siempre), fallback IPv4 (sin
bucle ni fuga IPv6), orden de `--android`, ChaCha20-Poly1305 de NVOL, rutas
IPv4 complementarias, manifest y PendingIntents, emulación SIGSYS (números
ARM EABI, registros, flags).

## Demorados a propósito

No se hacen hasta que el usuario lo pida.

- **Borrar la VM** `pm-kext` y `D:\VMs\pm-kext` (el disco, 28 GB),
  `D:\VMs\pm-kext-unattend`, `D:\pm-kit`, `D:\pm-kit-dl` y
  `D:\pm-kit-results`. Hacen falta para la prueba de la VM de arriba, y
  `build_bundle.sh` toma el driver de `D:\pm-kit`. Después de la prueba:
  `Remove-VM pm-kext` y borrar esas carpetas.
- **Reportes de bugs** a Safing y a Odin, sin enviar. Borradores en
  `informes-locales/` (excluido de git):
  - a Safing: las dos inyecciones SQL de netquery, los bugs de Go de
    [BUGS.md](BUGS.md), y que el observation-hub de Go nunca arranca su SPN;
  - a Odin: `fe_sqrt` de P-384, el ABI de ChaCha20 AVX2 (#7780, arreglado en
    dev-2026-11) y los seis de 32 bits/Android de [BUGS.md](BUGS.md) 1.3
    (sin borrador todavía).
- **Android, mejoras posibles** (pasos 3 y SPN propio hechos, ver Hecho):
  cortar las conexiones abiertas al cambiar una regla, ventana TCP mayor
  (escalado), compilación arm64, bajar el RSS del core (~244 MB en el
  teléfono, probablemente geoip). Rareza a mirar: una conexión TCP a
  graph.facebook.com quedó atribuida a `android.dns-resolver` (UID 1051).
- **Limpieza de Android**: `D:\Android` (SDK, NDK, build-tools: ~3 GB);
  en el teléfono `~/pm`, `~/pmapk` y el servidor local del APK (puerto 8765).
- **macOS**: 14 `PORT-TODO(darwin)`, sólo compilan. Necesita una Mac o un CI
  pago ([MACOS.md](MACOS.md), `odin/tests/macos`).
- **Driver propio** (Rust + WDK): sólo documentado,
  `odin/tests/winvm/OWN-DRIVER.md`.
- **Encontrados por la auditoría del 2026-12-02** (menores, sin documentar
  antes):
  - `service/firewall/interception/iptables.odin`: un iptables anterior a
    1.4.20 (sin `--wait`) se rechaza con error; go-iptables usa ahí el lock de
    xtables y anda. Sólo distros muy viejas.
  - Los tests manuales contra el driver real
    (`interception_manual_test.odin`, `kextinterface/kext_manual_test.odin`,
    `-define:PM_KEXT_MANUAL=true`) no los corre ningún script; la prueba de
    la VM cubre el mismo camino.
  - Unos 10 tests opcionales en vivo (`PM_PATROL_DOMAIN_TOOLS`,
    `PM_BINMETA_DESKTOP`, `PM_UPDATES_SMOKE`, `PM_MDNS_SMOKE`, `NETENV_SMOKE`,
    `NETENV_DBUS_LIVE`, `WNOTIFY_DBUS_LIVE`, `PM_DBUS_LIVE`,
    `PM_KEYRING_LIVE`, `PM_SPN_ACCESS_LIVE`) no están documentados ni los
    corre un script (son los que Go saltea).
- **Limpieza:**
  - branch local `backup/pre-reword-portmaster-ui` en libnativegui (la
    versión con "Co-Authored-By", mismo árbol);
  - `pblind_ref.py` en el scratchpad de la sesión;
  - los 5 `.bak` que un agente borró de `/tmp` el 2026-11-19 (`llog.rs.bak`,
    `pt.bak`…) no se recuperan: regenerarlos si otra sesión los usaba;
  - al mergear este kata con N5 va a haber un conflicto chico en la tabla de
    módulos del README.

## Limitaciones aceptadas (no se hacen salvo pedido)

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
- Sin login de Safing: el usuario no quiere cuenta.
- `ACCEPTED(...)` en el código: 32.
- Avisos de stack-reference de dev-2026-11: los 13 casos `&waker` revisados
  son falsos positivos.

## Hecho (2026-11-25)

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

- **Huella SSH del VPS**: coincide con la del servidor (falta la consola,
  arriba).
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
