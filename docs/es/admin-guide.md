# Guía del administrador

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · **Español** · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Esta guía es para el administrador de NS8 que gestiona el módulo. La persona que descarga tiene
su propia [guía del usuario](user-guide.md). El funcionamiento interno del módulo se explica en
[arquitectura](architecture.md).

Los ejemplos usan la instancia `qbittorrent1`.

## Instalación

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

La salida del comando devuelve el nombre de la instancia, por ejemplo `qbittorrent1`.

El núcleo asigna a la instancia cuatro puertos TCP. Varias instancias pueden funcionar en un
mismo nodo, cada una con su propio nombre de host y sus puertos.

## Páginas del módulo

**Estado** muestra los servicios, las imágenes y los volúmenes. Dos tarjetas abren la interfaz
web de qBittorrent y la página de archivos. La tarjeta **Red** muestra los puertos que hay que
redirigir en su router.

**Configuración** contiene el nombre de host, Let's Encrypt, la cuenta, las notificaciones por
correo y la copia de seguridad de las descargas.

**Rsync** contiene las claves SSH autorizadas para obtener las descargas, y el comando que hay
que ejecutar.

## Ajustes

Rellene **Configuración**, o desde la línea de comandos envíe al menos `host` y
`admin_username`, y `admin_password` la primera vez:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

### Campos

- `host`: nombre de host de la interfaz web, por ejemplo `torrent.example.org`. Obligatorio. La
  página de archivos está en `/files/` del mismo host.
- `lets_encrypt`: solicitar un certificado de Let's Encrypt (true/false). El host debe apuntar
  al nodo.
- `admin_username`: nombre de usuario de la interfaz web, la página de archivos y rsync.
  Obligatorio. De 3 a 32 letras, números, puntos, guiones o guiones bajos, empezando por una
  letra o un número. Los nombres de la imagen de rsync, como `root` o `sshd`, se rechazan. Se
  puede cambiar más adelante: el siguiente reinicio lo aplica, y los clientes rsync deben usar
  el nombre nuevo.
- `admin_password`: contraseña de la misma cuenta. Obligatoria la primera vez, vacía conserva la
  actual. Al menos 12 caracteres, con una letra mayúscula, una letra minúscula, un número y un
  símbolo. El módulo solo guarda sus hashes: PBKDF2 para qBittorrent, SHA-512 crypt para dufs.
- `ssh_authorized_keys`: claves SSH públicas autorizadas a usar rsync, una por línea. Omítalo
  para conservar las claves actuales, envíe `""` para eliminarlas todas. Las líneas que empiezan
  por `#` se ignoran. Una clave con opciones, como `command=`, se rechaza.
- `mail_notify`: enviar un correo al terminar una descarga (true/false). Necesita `mail_to`.
- `mail_to`: destinatario del correo.
- `mail_from`: remitente. Vacío significa `noreply@<host>`.
- `backup_downloads`: incluir las descargas en la copia de seguridad del clúster (true/false).
  Desactivado por defecto.

Vuelva a leer los ajustes, con los puertos:

```sh
api-cli run module/qbittorrent1/get-configuration
```

### Red

El núcleo asigna a la instancia sus puertos en la instalación, y no se pueden cambiar. Léalos en
la tarjeta **Red** de Estado o en `get-configuration`. Dos de ellos se abren en el cortafuegos
del nodo:

- el puerto torrent, en TCP y UDP. Rediríjalo en su router, o los peers no podrán llegar hasta
  usted y las descargas seguirán siendo lentas;
- el puerto SSH, en TCP, para rsync. Rediríjalo solo si un servidor de fuera de su red obtiene
  las descargas.

La interfaz web y la página de archivos pasan por Traefik en el puerto 443, bajo el nombre de
host.

## Obtener las descargas con rsync

1. En el servidor que obtiene los archivos, cree una clave si no tiene ninguna:
   `ssh-keygen -t ed25519`.
2. Pegue su clave pública, el archivo `.pub`, en la página **Rsync** y guarde.
3. Ejecute en ese servidor el comando que muestra esa página. El botón de copiar lo toma entero:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

El usuario SSH es el nombre de usuario de Configuración. La ruta empieza en el volumen de
descargas: `/` es todo, `/movies/` una carpeta. Una segunda ejecución solo copia lo que ha
cambiado. Ponga el comando en una tarea cron o en un temporizador de systemd para obtener los
archivos de forma programada.

Una clave solo puede leer con rsync. No obtiene shell ni reenvío de puertos, y no puede escribir
ni eliminar. Para cortar el acceso de un servidor, quite su clave y guarde.

Las claves de host SSH no cambian con los reinicios, las actualizaciones ni las restauraciones,
así que el servidor sigue confiando en la instancia.

## Notificaciones por correo

Active **Correo al terminar una descarga** y rellene el destinatario. El propio qBittorrent
envía el correo, a través del smarthost del clúster. Configure antes el smarthost en los ajustes
del clúster.

Cuando cambia el smarthost, el módulo escribe los nuevos ajustes y reinicia qBittorrent. Sin
smarthost, la notificación permanece desactivada.

## Copia de seguridad, restauración, clonación y traslado

La copia de seguridad del clúster contiene los ajustes, el hash de la contraseña, las claves SSH
y las claves de host, y la configuración de qBittorrent con su lista de torrents.

Las descargas quedan fuera por defecto, porque pueden ser grandes y se pueden volver a
descargar. Active **Incluir los archivos descargados en la copia** para conservarlas. La carpeta
`temp` de las descargas sin terminar nunca se guarda.

### Restauración

Una instancia restaurada o clonada no tiene ruta web hasta que guarda Configuración con su
nombre de host. Hasta entonces, la página Rsync se niega a guardar, así que la instancia no
puede tomar la ruta de la de origen.

La restauración devuelve los ajustes, la contraseña y las claves SSH. La instancia obtiene
puertos nuevos del núcleo: compruébelos en la tarjeta **Red** de Estado, y actualice su router y
el comando rsync de sus servidores.

Si la copia de seguridad no incluye las descargas, la lista de torrents vuelve sin archivos. En
la interfaz web, seleccione los torrents y ejecute **Forzar verificación de archivo**: se
descargan de nuevo.

Let's Encrypt queda desactivado tras una restauración, porque puede que el host todavía no
apunte al nodo nuevo. Apunte el nombre DNS al nodo y después actívelo de nuevo.

### Clonación y traslado

Una clonación copia también las descargas. Obtiene puertos nuevos del núcleo, así que redirija
en su router los nuevos puertos torrent y SSH. Let's Encrypt queda desactivado, igual que tras
una restauración.

## Desinstalación

```sh
remove-module --no-preserve qbittorrent1
```

El módulo cierra sus puertos en el cortafuegos.

## Resolución de problemas

**La página de archivos sigue pidiendo la contraseña.** Usa la cuenta de Configuración, la misma
que la interfaz web. Tras un cambio de nombre de usuario o de contraseña, el navegador puede
conservar los antiguos: cierre la pestaña, o abra la página en una ventana privada.

**El inicio de sesión falla.** Compruebe que abre el nombre de host definido en Configuración.
La interfaz web rechaza otro nombre. Cuando dos instancias comparten un nombre de host en dos
nodos, el navegador puede llegar a la instancia equivocada.

**Los peers no se conectan.** Redirija el puerto torrent en el router, en TCP y UDP.

**rsync dice `Permission denied (publickey)`.** La clave no está en la página Rsync, o el
servidor usa otra clave. Indique la correcta con `ssh -i`.

**rsync dice `rrsync error`.** El comando pide algo distinto de una lectura con rsync, como un
shell o una escritura. Solo funciona la lectura.

**No llega ningún correo.** Compruebe el smarthost del clúster y el destinatario. Los registros
de qBittorrent están en el journal del módulo:

```sh
runagent -m qbittorrent1 journalctl --user -u qbittorrent-app.service
```
