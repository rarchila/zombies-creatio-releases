#!/usr/bin/env bash
# Instalación nueva de Zombies Creatio en Ubuntu Server.
set -Eeuo pipefail
umask 077
exec </dev/null
export PIP_NO_INPUT=1 PIP_DISABLE_PIP_VERSION_CHECK=1
export SYSTEMD_ASK_PASSWORD_AGENT=0

if (( $# > 1 )) || [[ ${1:-} != "" && $1 != --verificar ]]; then
    echo "Uso: bash instalar.sh [--verificar]" >&2
    exit 2
fi
repo=https://github.com/rarchila/zombies-creatio-releases/releases
base=/opt/zombies-creatio
destino="$base/panel"
servicio=zombies-creatio.service
unidad="$HOME/.config/systemd/user/$servicio"
puerto=8000
usuario=$(id -un)
# La unidad y la CLI deben resolver la misma caché tras cerrar SSH.
export PLAYWRIGHT_BROWSERS_PATH="$destino/navegadores"
cache=$PLAYWRIGHT_BROWSERS_PATH
paquetes=(ca-certificates curl openssl iproute2 libatomic1 python3 python3-venv tzdata)
apt_opciones=(-o Acquire::Retries=1 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30)
apt_instalar=(apt-get "${apt_opciones[@]}" -o Dpkg::Options::=--force-confdef
    -o Dpkg::Options::=--force-confold --no-remove -y install)
errores=()
correctos=0
temporal=
base_nueva=false
panel_nuevo=false
limpiar() {
    if [[ -n $temporal ]]; then rm -rf -- "$temporal"; fi
    # Nunca borrar recursivamente un destino ni quitar un montaje del cliente.
    if $panel_nuevo; then sudo -n rmdir -- "$destino" || true; fi
    if $base_nueva; then sudo -n rmdir -- "$base" || true; fi
}
trap limpiar EXIT

estado() {
    local titulo=$1
    shift
    if "$@"; then
        echo "[OK] $titulo"
        ((correctos+=1))
    else
        echo "[FALLO] $titulo"
        errores+=("[FALLO] $titulo")
    fi
}
pendiente() {
    echo "[SIN VERIFICAR] $1"
    errores+=("[SIN VERIFICAR] $1")
}
ubuntu() {
    [[ -r /etc/os-release ]] || return 1
    . /etc/os-release
    [[ ${ID:-} == ubuntu ]] && dpkg --compare-versions "${VERSION_ID:-}" ge 24.04
}
arquitectura() {
    case $(dpkg --print-architecture) in amd64|arm64) return 0 ;; *) return 1 ;; esac
}
ruta_libre() { [[ ! -e $1 && ! -L $1 ]]; }
escribible() {
    local ruta=$1
    while ruta_libre "$ruta"; do ruta=$(dirname "$ruta"); done
    [[ -d $ruta && -w $ruta && -x $ruta ]]
}
directorio_protegido() {
    # Evitar que otra cuenta sustituya la ruta entre las llamadas a sudo.
    [[ -d $1 && ! -L $1 && $(stat -c '%u:%a' -- "$1") =~ ^0:[0-7]?[0-7][0145][0145]$ ]]
}
preparar_destino() {
    local libre
    # La raíz puede ser un volumen dedicado con lost+found. No se cambia
    # su dueño. Solo se entrega al usuario un subdirectorio recién creado.
    directorio_protegido /opt || return 1
    if ruta_libre "$base"; then
        sudo -n mkdir -m 0755 -- "$base" || return 1
        base_nueva=true
    fi
    directorio_protegido "$base" || return 1
    libre=$(df -Pk "$base" | awk 'END {print $4}') || return 1
    if (( libre < 1536 * 1024 )); then
        echo "Hay $((libre / 1024)) MiB libres en $base. Libera espacio o monta un volumen dedicado con al menos 1536 MiB libres." >&2
        return 1
    fi
    if (( libre < 2048 * 1024 )); then
        echo "[AVISO] Espacio limitado en $base. Para historial, evidencias y actualizaciones se recomienda un volumen de 15 GiB o más."
    fi
    sudo -n mkdir -m 0700 -- "$destino" || return 1
    panel_nuevo=true
    sudo -n chown --no-dereference "$(id -u):$(id -g)" "$destino" || return 1
    temporal=$(mktemp -d "$destino/.pre.XXXXXXXX") || return 1
    cp /bin/true "$temporal/prueba" || return 1
    if ! "$temporal/prueba"; then
        echo "[FALLO] No se pueden ejecutar programas en $base. Comprueba si el volumen está montado con noexec." >&2
        return 1
    fi
}
sin_servicio() {
    local estado_unidad
    ruta_libre "$unidad" || return 1
    estado_unidad=$(systemctl --user show "$servicio" -p LoadState --value) &&
        [[ $estado_unidad == not-found ]]
}

echo "=== Diagnóstico de Zombies Creatio ==="
if (( EUID == 0 )); then
    echo "[FALLO] Ejecuta bash instalar.sh como usuario normal, sin sudo." >&2
    exit 1
fi
echo "[OK] Usuario sin privilegios de root"
((correctos+=1))
# Las imágenes Minimal varían según el proveedor. Comprobar las capacidades
# reales también cubre imágenes personalizadas sin metapaquetes de Ubuntu.
if [[ -f /etc/cloud/build.info ]] && grep -qi minimal /etc/cloud/build.info ||
    ! dpkg-query -W -f='${Status}' ubuntu-server 2>/dev/null | grep -q 'ok installed'; then
    echo "[INFO] Perfil mínimo o personalizado. Comprobando herramientas de arranque."
fi
if ! command -v sudo >/dev/null; then
    echo "[FALLO] Pide al administrador que instale sudo y autorice tu cuenta para la instalación." >&2
    exit 1
fi
if ! command -v curl >/dev/null || ! command -v openssl >/dev/null ||
    [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
    echo "[FALLO] Faltan herramientas HTTPS o certificados. Ejecuta el comando completo de instalación o prepara estos paquetes:" >&2
    echo "sudo apt-get update && sudo apt-get install -y ca-certificates curl openssl" >&2
    exit 1
fi
estado "Ubuntu Server 24.04 o posterior" ubuntu
estado "Arquitectura amd64 o arm64" arquitectura
estado "Directorio de instalación libre: $destino" ruta_libre "$destino"
estado "Directorio anterior libre en HOME" ruta_libre "$HOME/zombies-creatio"
estado "Escritura de unidades systemd" escribible "$(dirname "$unidad")"
estado "Sesión systemd del usuario (inicia sesión por SSH con tu propia cuenta)" bash -c 'systemctl --user show-environment >/dev/null'
estado "Unidad $servicio disponible para una instalación nueva" sin_servicio
estado "loginctl disponible" test -x /usr/bin/loginctl
estado "Permiso sudo sin preguntas para activar la persistencia" sudo -n -l loginctl enable-linger "$usuario"

# Si no hay Python o iproute2, APT los instalará. hostname y /proc
# permiten también diagnosticar imágenes mínimas antes de instalar.
read -r _ _ servidor_ssh _ <<< "${SSH_CONNECTION:-}"
servidor=
seleccionar_ip() {
    local ip
    local -a ips=()
    for ip in $(hostname -I); do
        if [[ $ip =~ ^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.) ]]; then
            ips+=("$ip")
            if [[ $ip == "${IP_SERVIDOR:-$servidor_ssh}" ]]; then servidor=$ip; fi
        fi
    done
    if [[ -z $servidor && -z ${IP_SERVIDOR:-} && ${#ips[@]} == 1 ]]; then servidor=${ips[0]}; fi
    if [[ -z $servidor ]]; then
        echo "Indica IP_SERVIDOR. IPv4 privadas disponibles: ${ips[*]:-ninguna}"
        return 1
    fi
    echo "IPv4 seleccionada: $servidor"
}
puerto_libre() {
    if command -v python3 >/dev/null; then
        python3 - "$servidor" "$puerto" <<'PY'
import socket, sys
with socket.socket() as sock:
    try:
        sock.bind((sys.argv[1], int(sys.argv[2])))
        sock.listen()
    except OSError as error:
        sys.exit(str(error))
PY
    else
        awk '$2 ~ /:1F40$/ {busy=1} END {exit busy}' /proc/net/tcp /proc/net/tcp6
    fi
}
estado "IPv4 privada asignada al servidor" seleccionar_ip
if [[ -n $servidor ]]; then
    estado "Puerto TCP $puerto disponible en $servidor" puerto_libre
else
    pendiente "Puerto TCP $puerto sin IPv4 seleccionada"
fi

if (( ${#errores[@]} )); then
    echo "Instalación cancelada. Corrige los requisitos indicados antes de preparar $base." >&2
    exit 1
fi
if ! preparar_destino; then
    echo "[FALLO] Revisa el espacio, permisos sudo y ejecución en $base. /opt y $base deben pertenecer a root, sin enlaces ni escritura para grupo u otros." >&2
    exit 1
fi
echo "[OK] Espacio, escritura y ejecución en $destino."
((correctos+=1))

# APT sólo actualiza índices y descarga archivos durante el diagnóstico.
# sudo -l comprueba la política, sudo -n impide pedir contraseña.
apt_listo=false
actualizar_indices() {
    sudo -n apt-get "${apt_opciones[@]}" --error-on=any update -qq &&
        apt_listo=true
}
estado "Acceso no interactivo a los índices APT de Ubuntu" actualizar_indices
# Comprobar candidatos, no nombres de archivos de configuración. Un espejo
# interno puede ofrecer los paquetes de Universe con otro nombre.
comprobar_repositorios() {
    local candidatos paquete
    candidatos=$(LC_ALL=C apt-cache policy python3-venv python3-pip-whl) || return 1
    for paquete in python3-venv python3-pip-whl; do
        if ! awk -v nombre="$paquete:" '
            /^[^ ]/ { actual=$1 }
            actual==nombre && $1=="Candidate:" && $2!="(none)" && NF==2 { disponible=1 }
            END { exit !disponible }
        ' <<< "$candidatos"; then
            echo "[FALLO] APT no ofrece $paquete. Habilita Universe para tu versión de Ubuntu o pide el paquete en el espejo interno y vuelve a ejecutar el comando." >&2
            return 1
        fi
    done
}
if $apt_listo; then
    if ! comprobar_repositorios; then exit 1; fi
    echo "[OK] APT ofrece python3-venv y python3-pip-whl."
    ((correctos+=1))
fi
# En imágenes mínimas, extraer temporalmente el intérprete de Ubuntu
# para resolver las ruedas antes de instalar python3 y python3-venv.
python_pre=python3
preparar_python() {
    if ! command -v python3 >/dev/null; then
        local version
        [[ -n $temporal ]] || return 1
        version=$(LC_ALL=C apt-cache depends python3-minimal | sed -nE 's/.* (python3[.][0-9]+)-minimal$/\1/p') || return 1
        [[ $version =~ ^python3[.][0-9]+$ ]] || return 1
        (
            cd "$temporal" || exit 1
            apt-get "${apt_opciones[@]}" download "$version-minimal" "lib$version-minimal" "lib$version-stdlib" || exit 1
            for deb in *.deb; do dpkg-deb -x "$deb" interprete || exit 1; done
        ) || return 1
        python_pre="$temporal/interprete/usr/bin/$version"
    fi
    "$python_pre" -c 'import sys, ssl, zipfile; sys.exit(sys.version_info[:2] not in ((3,12), (3,13), (3,14)))'
}
estado "CPython 3.12, 3.13 o 3.14 con TLS y ZIP" preparar_python

# Solo se interpreta el manifiesto tras verificar su firma con la clave del editor.
revision=
descargar() {
    curl -qfsSL --proto '=https' --proto-redir '=https' --retry 2 --max-time 180 "$1" -o "$2"
}
obtener_paquete() {
    local manifiesto="$temporal/version.json" archivo="$temporal/panel.tar.gz" digest
    [[ -n $temporal ]] || return 1
    cat > "$temporal/public.pem" <<'KEY'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAtXOF24yR1qfZS+RJk70Ou/5MGEmg+/pgz3acys80kxQ=
-----END PUBLIC KEY-----
KEY
    descargar "$repo/latest/download/version.json" "$manifiesto" &&
        descargar "$repo/latest/download/version.sig" "$temporal/version.sig" &&
        openssl pkeyutl -verify -pubin -inkey "$temporal/public.pem" -rawin -in "$manifiesto" \
            -sigfile "$temporal/version.sig" || return 1
    read -r revision digest < <("$python_pre" -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["version"],m["sha256"])' "$manifiesto") || return 1
    [[ $revision =~ ^[0-9a-f]{40}$ && $digest =~ ^[0-9a-f]{64}$ ]] || return 1
    descargar "$repo/download/v$revision/panel.tar.gz" "$archivo" &&
        echo "$digest  $archivo" | sha256sum --check --status || return 1
    mkdir "$temporal/proyecto" &&
        tar -xzf "$archivo" --no-same-owner -C "$temporal/proyecto" &&
        cp "$manifiesto" "$temporal/proyecto/" &&
        cp "$temporal/proyecto/requirements.txt" "$temporal/requirements.txt" || return 1
    "$python_pre" - "$temporal/proyecto" <<'PY'
import pathlib,sys,sysconfig
if not (pathlib.Path(sys.argv[1]) / ("app" + sysconfig.get_config_var("EXT_SUFFIX"))).is_file():
    sys.exit("El paquete requiere CPython 3.12, 3.13 o 3.14 para Linux amd64 o arm64.")
PY
}
estado "GitHub por HTTPS, firma del editor y paquete compatible" obtener_paquete

# Usar pip desde una rueda temporal, sin instalar módulos en el sistema.
rueda_pip() {
    local rueda
    for rueda in /usr/share/python-wheels/pip-*.whl; do
        if [[ -f $rueda ]]; then pip_path=$rueda; return 0; fi
    done
    (cd "$temporal" && apt-get "${apt_opciones[@]}" download python3-pip-whl &&
        dpkg-deb -x python3-pip-whl*.deb pip) || return 1
    for rueda in "$temporal"/pip/usr/share/python-wheels/pip-*.whl; do
        if [[ -f $rueda ]]; then pip_path=$rueda; return 0; fi
    done
    return 1
}
descargar_ruedas() {
    rueda_pip && PYTHONPATH="$pip_path" "$python_pre" -m pip download -q --no-cache-dir --only-binary=:all: \
        -d "$temporal/ruedas" --require-hashes -r "$temporal/requirements.txt"
}
# El controlador incluido en la rueda conoce los destinos y las bibliotecas
# de la versión concreta de Chromium, también con un espejo corporativo.
preparar_controlador() {
    local lib
    "$python_pre" -m zipfile -e "$temporal"/ruedas/playwright-*.whl "$temporal/pw" || return 1
    chmod u+x "$driver/node" || return 1
    # En Ubuntu mínimo, Node puede necesitar libatomic antes de la fase APT.
    if ! dpkg-query -s libatomic1 2>/dev/null | grep -q '^Status: .* ok installed$'; then
        (cd "$temporal" && apt-get "${apt_opciones[@]}" download libatomic1 &&
            dpkg-deb -x libatomic1_*.deb atomic) || return 1
        lib=$(find "$temporal/atomic" -name libatomic.so.1 -print -quit)
        [[ -n $lib ]] || return 1
        controlador=(env LD_LIBRARY_PATH="${lib%/*}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "${controlador[@]}")
    fi
    "${controlador[@]}" --version
}
bibliotecas() {
    local salida
    if salida=$(LC_ALL=C "${controlador[@]}" install-deps --dry-run chromium 2>&1); then
        return 0
    fi
    if [[ $salida =~ Missing\ system\ dependencies\ \(([0-9]+)\) ]]; then
        local cantidad=${BASH_REMATCH[1]}
        local -a faltantes
        mapfile -t faltantes < <(sed -nE 's/^  ([a-z0-9][a-z0-9.+-]*)$/\1/p' <<< "$salida")
        if (( ${#faltantes[@]} == cantidad && cantidad > 0 )); then
            paquetes+=("${faltantes[@]}")
            return 0
        fi
    fi
    echo "$salida" >&2
    return 1
}
driver="$temporal/pw/playwright/driver"
controlador=("$driver/node" "$driver/package/cli.js")
if [[ -n $temporal && -s $temporal/requirements.txt ]] && command -v "$python_pre" >/dev/null; then
    echo "Comprobando paquetes de Python y Playwright…"
    estado "Descarga verificada de dependencias Python directas y transitivas" descargar_ruedas
else
    pendiente "Dependencias Python (se requieren Python y requirements.txt)"
fi
if [[ -n $temporal ]] && compgen -G "$temporal/ruedas/playwright-*.whl" >/dev/null; then
    estado "Ejecución del controlador de Playwright" preparar_controlador
else
    pendiente "Controlador de Playwright (rueda no disponible)"
fi
if [[ -n $temporal && -x $driver/node ]]; then
    estado "Resolución de bibliotecas de Chromium en Ubuntu" bibliotecas
    estado "Descarga de Chromium Headless Shell y FFmpeg" env PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=1 PLAYWRIGHT_BROWSERS_PATH="$temporal/navegadores" \
        "${controlador[@]}" install chromium --only-shell
else
    pendiente "Bibliotecas y descargas de Chromium (se requiere Playwright)"
fi
instalacion=(env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l "${apt_instalar[@]}" "${paquetes[@]}")
estado "Permiso para instalar los paquetes sin interacción" sudo -n -l "${instalacion[@]}"
if $apt_listo; then
    estado "Resolución y descarga de paquetes APT sin instalarlos" sudo -n "${apt_instalar[@]}" --download-only "${paquetes[@]}"
else
    pendiente "Descarga de paquetes sin índices APT actualizados"
fi
echo "=== $correctos comprobaciones correctas, ${#errores[@]} pendientes o fallidas ==="
if (( ${#errores[@]} )); then
    printf '  %s\n' "${errores[@]}" >&2
    echo "Instalación cancelada. Corrige los requisitos indicados y vuelve a ejecutar el script." >&2
    exit 1
fi
if [[ ${1:-} == --verificar ]]; then echo "Verificación completada sin instalar."; exit 0; fi

etapa="instalar los paquetes de Ubuntu"
trap 'echo "Error al $etapa (línea $LINENO)." >&2' ERR
echo "=== Instalando Zombies Creatio ==="
sudo -n "${instalacion[@]}"
url="http://$servidor:$puerto"
etapa="preparar la versión firmada"
guardar_incompleto() {
    local respaldo="$base/panel-incompleto-${temporal##*.}"
    rm -rf -- "$temporal"
    cd /
    sudo -n mv -Tn -- "$destino" "$respaldo" &&
        echo "Instalación incompleta en $respaldo. Puedes volver a ejecutar el script." >&2
}
trap guardar_incompleto EXIT
mkdir "$destino/versions"
mv -T "$temporal/proyecto" "$destino/versions/$revision"
ln -s "versions/$revision" "$destino/current"
cd "$destino/versions/$revision"

etapa="instalar las dependencias de Python"
python3 -m venv .venv
.venv/bin/python -m pip install --no-index --find-links "$temporal/ruedas" --require-hashes -r requirements.txt
.venv/bin/python -m pip check

etapa="instalar y probar Chromium"
mkdir -p "$cache"
for navegador in "$temporal"/navegadores/*; do
    mv -nT "$navegador" "$cache/${navegador##*/}"
done
.venv/bin/python -m playwright install chromium --only-shell
.venv/bin/python - <<'PY'
from playwright.sync_api import sync_playwright

with sync_playwright() as playwright:
    browser = playwright.chromium.launch()
    browser.close()
PY

etapa="configurar el servicio"
sudo -n loginctl enable-linger "$(id -un)"
trap 'rm -rf -- "$temporal"' EXIT
mkdir -p "$(dirname "$unidad")"
set -o noclobber
cat > "$unidad" <<UNIT
[Unit]
Description=Zombies Creatio

[Service]
WorkingDirectory=$destino
Environment=PANEL_HOSTS=$servidor
Environment=ZOMBIES_DATA=$destino/data
Environment=PLAYWRIGHT_BROWSERS_PATH=$cache
Environment=PIP_NO_CACHE_DIR=1
ExecStart=$destino/current/.venv/bin/python -m uvicorn app.main:app --app-dir $destino/current --host $servidor --port $puerto --workers 1 --no-proxy-headers
Restart=on-failure
RestartSec=5
UMask=0077

[Install]
WantedBy=default.target
UNIT
set +o noclobber
systemctl --user daemon-reload
systemctl --user enable --now "$servicio"

etapa="verificar el arranque"
.venv/bin/python - "$url" <<'PY'
import json
import sys
import time
from urllib.request import ProxyHandler, build_opener

http = build_opener(ProxyHandler({}))
for _ in range(30):
    try:
        with http.open(sys.argv[1] + "/health", timeout=1) as response:
            if json.load(response) == {"status": "ok"}:
                break
    except (OSError, ValueError):
        pass
    time.sleep(1)
else:
    sys.exit("El panel no responde. Consulta journalctl --user -u zombies-creatio.service -n 50")
PY
systemctl --user is-enabled --quiet "$servicio"
systemctl --user is-active --quiet "$servicio"
echo "[OK] Servicio habilitado, activo y /health verificado."

cat <<FIN

Para hacer uso de la plataforma ingresa a:

$url

Usuario: admin
Contraseña: admin

Al ingresar se te pedirá cambiar la contraseña.
Hazlo de inmediato desde cualquier equipo de la red privada.
Usa una red de confianza. HTTP no cifra las credenciales.

=== Solicitud de licencia de esta VM ===
FIN

# El paquete firmado calcula el mismo identificador que Administración → Licencia.
# Un problema al exportar la solicitud no invalida un servicio ya instalado.
if codigo=$(.venv/bin/python -c 'from app.licensing import server_id; print(server_id() or "")') &&
    [[ $codigo =~ ^ZC(-[A-F0-9]{4}){6}$ ]]; then
    solicitud="$destino/$codigo.zreq"
    echo "Código del servidor: $codigo"
    if (set -C; printf '%s\n' "$codigo" > "$solicitud"); then
        echo "Archivo de solicitud: $solicitud"
        echo "Envía al proveedor solo el código ZC o el archivo .zreq de esta VM."
    else
        echo "[AVISO] No se pudo guardar la solicitud. Envía al proveedor solo el código ZC."
    fi
else
    echo "[AVISO] No se pudo obtener el código ZC. Revisa /etc/machine-id y consulta Administración → Licencia."
fi
cat <<FIN

También puedes obtener el archivo en Administración → Licencia → Descargar solicitud.
Cuando recibas el .zlic de esta VM, selecciónalo en Administración → Licencia,
pulsa Revisar licencia y confirma la activación. No necesitas Internet para activarla.
FIN
