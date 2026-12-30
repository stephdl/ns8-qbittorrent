# ns8-qbittorrent

[English](README.md) · [Français](README.fr.md) · **Español** · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un cliente [qBittorrent](https://www.qbittorrent.org) para [NethServer 8](https://github.com/NethServer/ns8-core).
Añada torrents en la interfaz web de qBittorrent y después obtenga los archivos terminados desde
una página web, o descárguelos desde otro servidor con rsync. qBittorrent puede enviar un correo
a través del smarthost del clúster cuando termina una descarga.

```mermaid
flowchart LR
    B[Browser] -- "https://host/<br/>WebUI login" --> T["Traefik :443"]
    S["Your server<br/>rsync"] -- "SSH, key only<br/>port from the core" --> R
    P[Torrent peers] -- "TCP and UDP<br/>torrent port" --> Q
    subgraph NS8["NS8 node"]
        T --> Q["qBittorrent<br/>WebUI"]
        T -- "/files/" --> D["dufs<br/>file page"]
        R["sshd + rrsync<br/>read-only"]
        Q --- V[("downloads")]
        D --- V
        R --- V
    end
```

Una sola cuenta, con un nombre de usuario elegido en la instalación, abre la interfaz web y la
página de archivos en `/files/`. La página de archivos la pide con autenticación HTTP Basic, así
que un enlace directo o `curl -u` funcionan sin la interfaz web. Lista, descarga, comprime en
zip y elimina, pero no permite subir ni renombrar. Un enlace para compartir, creado con
`?tokengen`, abre un archivo sin la cuenta durante tres días.
Un servidor obtiene las descargas con rsync sobre SSH, en solo lectura, con una clave pegada en
la página Rsync.

## Documentación

- [Guía del administrador](docs/es/admin-guide.md): instalación, ajustes, rsync, correo, copia de
  seguridad y restauración, resolución de problemas.
- [Guía del usuario](docs/es/user-guide.md): para la persona que descarga. Iniciar sesión, añadir
  torrents, obtener los archivos.
- [Arquitectura](docs/es/architecture.md): contenedores, puertos, inicio de sesión de la página de
  archivos, rsync, copia de seguridad y acciones.

## Inicio rápido

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

La salida del comando devuelve el nombre de la instancia, por ejemplo `qbittorrent1`. Después,
rellene la página Configuración, o bien:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

Let's Encrypt necesita un nombre de dominio público válido para `host`, que apunte al nodo.
Ponga `lets_encrypt` a `true` solo en ese caso, o la solicitud del certificado fallará.

Abra `https://torrent.example.org/` e inicie sesión con el nombre de usuario y la contraseña que
eligió. Redirija en su router el puerto torrent que muestra la tarjeta Red de Estado, o los
peers no podrán llegar hasta usted.

Por defecto, las descargas quedan fuera de la copia de seguridad del clúster. Active **Incluir
los archivos descargados en la copia** en Configuración para conservarlas. Consulte la guía del
administrador.

## Limitaciones conocidas

- Una sola cuenta. Cualquiera que tenga la contraseña ve y elimina todas las descargas.
- La página de archivos no frena las contraseñas erróneas. La interfaz web bloquea una dirección
  tras unos pocos fallos; la página de archivos, no.
- La página de archivos no permite seleccionar varios archivos. Descargue una carpeta como zip,
  o use rsync.
- El puerto SSH para rsync está abierto a toda Internet. Solo entran las claves listadas, pero
  aparece en los escaneos de puertos.
- Let's Encrypt queda desactivado tras una restauración o una clonación. Actívelo de nuevo en
  Configuración.

## Pruebas

Las pruebas unitarias de la biblioteca Python del módulo se ejecutan en contenedores, solo con
podman:

```sh
tests/unit/run.sh
```

Se ejecutan con Python 3.11 y 3.13, las versiones del núcleo de NS8, y cubren las
comprobaciones que protegen el acceso a los archivos: claves SSH, la cuenta de la página de
archivos, la lista de exclusión de la copia de seguridad y el nombre de usuario. La CI las
ejecuta antes de construir la imagen.

Las pruebas de Robot Framework de [tests/](tests/) se ejecutan en un nodo NS8, un archivo por
tema, en uno de dos escenarios:

- `install` instala la imagen que se prueba en un nodo limpio.
- `update` instala la versión estable del forge de stephdl y después `15_update` la pasa a la
  imagen que se prueba con `update-module`. Comprueba que los ajustes, la cuenta, las descargas,
  la lista de torrents y la clave de host SSH de rsync sobreviven a la actualización.

Después, ambos escenarios ejecutan las mismas comprobaciones: la validación del nombre de
usuario, la contraseña y la clave (solo en instalación), el cortafuegos, el propietario del
volumen de descargas, el inicio de sesión en la interfaz web, la página de archivos con y sin la
cuenta, los enlaces para compartir, un cambio de nombre de usuario en los tres inicios de
sesión, rsync con una clave generada, y que una clave no obtiene shell, no puede escribir y no
puede salir de las descargas.

La suite de copia de seguridad ejecuta dos copias al repositorio local del nodo 1 y restaura
cada una en su sitio: una con las descargas y otra sin ellas, el valor por defecto. Tras cada
restauración comprueba los ajustes, la cuenta, las dos rutas, los nuevos puertos, la lista de
torrents y la clave de host SSH. Con las descargas, estas vuelven sin las piezas sin terminar de
`temp`. Sin ellas, se quedan fuera. Después se elimina el módulo.

La CI ejecuta `install` y `update` en Rocky Linux 9 y Debian 13, alternando las combinaciones. Para
ejecutar un escenario a mano, pase `-v SCENARIO:update` a Robot.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest
```

## Traducciones

La interfaz está traducida al inglés, francés, italiano, alemán, español, portugués, portugués
de Brasil y euskera, en `ui/public/i18n/<lang>/translation.json`. Este README y las páginas de
`docs/` están traducidos al francés, español, italiano y alemán, en `README.<lang>.md` y
`docs/<lang>/`.
