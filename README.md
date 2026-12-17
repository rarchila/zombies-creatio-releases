# Zombies Creatio para Ubuntu Server

Instala la plataforma desde una cuenta normal con sudo y una sesión de usuario de systemd. Usa Ubuntu Server 24.04 o posterior, amd64 o arm64, con CPython 3.12, 3.13 o 3.14 del sistema. Necesitas curl, OpenSSL, certificados de confianza, conexión a Internet, una IPv4 privada, el puerto 8000 libre y al menos 2 GiB disponibles en tu directorio personal.

```bash
curl -fsSLo instalar.sh https://raw.githubusercontent.com/rarchila/zombies-creatio-releases/main/instalar.sh && (sudo -n true 2>/dev/null || sudo -v) && bash instalar.sh
```

El script valida los requisitos antes de instalar. Para ejecutar solo el diagnóstico, añade `--verificar` al final. La cuenta debe conservar el permiso de sudo durante el proceso. Si hay varias interfaces, puedes indicar la IP con `IP_SERVIDOR=192.168.1.20 bash instalar.sh`.

Abre la dirección mostrada al finalizar desde una red de confianza y cambia la contraseña de inmediato. HTTP no cifra la conexión. Restringe el acceso a la red autorizada y configura HTTPS para su uso compartido.

## Actualizaciones

En **Administración → Actualizaciones** selecciona **Buscar actualizaciones**. Revisa la versión disponible y pulsa **Aplicar y reiniciar** o **Cancelar**. No necesitas Git ni una cuenta de GitHub. Evita actualizar durante pruebas o reservas. Conserva copias de seguridad de los datos y de la clave local de la plataforma.

La instalación y las actualizaciones comprueban la firma Ed25519 del manifiesto y el SHA-256 del paquete. El instalador es el punto inicial de confianza. En entornos restringidos, distribuye una copia aprobada del script a través del canal interno de tu organización.

Los paquetes se publican en [Versiones](https://github.com/rarchila/zombies-creatio-releases/releases). Este repositorio contiene el instalador y los artefactos de distribución.
