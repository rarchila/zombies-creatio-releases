# Zombies Creatio para Ubuntu Server

Instala la plataforma desde una cuenta normal con sudo y una sesión de usuario de systemd. Usa Ubuntu Server 24.04 o posterior, incluida la edición Minimal, amd64 o arm64, con CPython 3.12, 3.13 o 3.14 del sistema. Necesitas conexión a Internet, una IPv4 privada, el puerto 8000 libre y al menos 1536 MiB libres para la instalación en `/opt/zombies-creatio`.

```bash
sudo apt-get update -qq && sudo apt-get install -y --no-install-recommends ca-certificates curl openssl && curl -qfsSLo instalar.sh https://raw.githubusercontent.com/rarchila/zombies-creatio-releases/main/instalar.sh && (sudo -n true 2>/dev/null || sudo -v) && bash instalar.sh
```

Para instalaciones nuevas, el script prepara `/opt/zombies-creatio/panel` con acceso exclusivo para la cuenta del servicio. Ahí guarda las versiones, los datos y Chromium Headless Shell. La unidad de systemd y la clave de la bóveda permanecen en `~/.config`. El panel conserva las actualizaciones desde Administración. Las instalaciones anteriores siguen en su ruta original y no se migran al repetir el comando.

Si usas un volumen dedicado, móntalo en `/opt/zombies-creatio` antes de instalar. Se recomiendan 15 GiB o más para conservar historial, evidencias y versiones. La ruta debe permitir ejecución. Tanto `/opt` como la carpeta base deben pertenecer a root y permitir escritura solo al propietario. El script no modifica particiones. Comprueba el espacio disponible con `df -h /opt /var /tmp` y añade la ruta del volumen si ya está montado.

El comando prepara los certificados, curl y OpenSSL con APT antes de descargar el instalador. Este paso puede instalar paquetes incluso si después eliges el diagnóstico. El servidor necesita una cuenta con sudo, una sesión de systemd y acceso a los repositorios Main y Universe de Ubuntu o a un espejo equivalente. El instalador comprueba la disponibilidad de `python3-venv` y `python3-pip-whl` sin cambiar los repositorios. Si falta alguno, solicita a Infraestructura que lo habilite y repite el comando.

El script valida los requisitos antes de instalar. Para ejecutar solo el diagnóstico, añade `--verificar` al final. La cuenta debe conservar el permiso de sudo durante el proceso. Si hay varias interfaces, puedes indicar la IP con `IP_SERVIDOR=192.168.1.20 bash instalar.sh`.

Abre la dirección mostrada al finalizar desde una red de confianza y cambia la contraseña de inmediato. HTTP no cifra la conexión. Restringe el acceso a la red autorizada y configura HTTPS para su uso compartido.

## Licencia sin conexión

Cada servidor necesita su propia licencia para iniciar o programar pruebas, también en simulación. Al terminar, el instalador muestra el código ZC y guarda la solicitud en `/opt/zombies-creatio/panel/<código-ZC>.zreq`. Envía al proveedor solo el código o el archivo de cada VM por el canal acordado. Evita compartir la salida completa porque incluye las credenciales iniciales.

Tras cambiar la contraseña, abre **Administración → Licencia**. Puedes volver a descargar la solicitud desde allí. Para activar el servidor, selecciona el archivo firmado `.zlic` que recibas, pulsa **Revisar licencia**, comprueba el cliente y el vencimiento y confirma la activación. Para renovar, repite el proceso con una fecha posterior.

La validación se hace en el servidor sin Internet. La vigencia termina al finalizar la fecha indicada, hora de Panamá, sin período de gracia. Las pruebas activas pueden finalizar y el historial y las exportaciones siguen disponibles. La instalación inicial y la descarga de actualizaciones sí necesitan acceso a los destinos de distribución.

## Actualizaciones

En **Administración → Actualizaciones** selecciona **Buscar actualizaciones**. Revisa la versión disponible y pulsa **Aplicar y reiniciar** o **Cancelar**. No necesitas Git ni una cuenta de GitHub. Evita actualizar durante pruebas o reservas. Conserva copias de seguridad de los datos y de la clave local de la plataforma.

La instalación y las actualizaciones comprueban la firma Ed25519 del manifiesto y el SHA-256 del paquete. El instalador es el punto inicial de confianza. En entornos restringidos, distribuye una copia aprobada del script a través del canal interno de tu organización.

Los paquetes se publican en [Versiones](https://github.com/rarchila/zombies-creatio-releases/releases). Este repositorio contiene el instalador y los artefactos de distribución.
