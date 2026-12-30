# Arquitectura

[English](../architecture.md) · [Français](../fr/architecture.md) · **Español** · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Cómo funciona ns8-qbittorrent por dentro. Para el uso diario del módulo, consulte la
[guía del administrador](admin-guide.md).

## Red

```mermaid
flowchart LR
    B[Browser]
    S["Your server<br/>rsync"]
    P[Torrent peers]
    subgraph NS8["NS8 node"]
        T["Traefik :443"]
        FW["firewall<br/>service qbittorrentN"]
        subgraph Pod["rootless pod qbittorrent, pasta network"]
            Q["qbittorrent-app<br/>WebUI 127.0.0.1:WEBUI"]
            D["dufs-app<br/>127.0.0.1:FILES"]
            R["rsync-app<br/>sshd :SSH"]
        end
        V[("volume downloads")]
    end
    B -- "https://host/" --> T -- "route qbittorrentN" --> Q
    T -- "route qbittorrentN-files, /files" --> D
    S -- "SSH :SSH" --> FW --> R
    P -- "TCP and UDP :TORRENT" --> FW --> Q
    Q & D & R --- V
```

El núcleo asigna cuatro puertos TCP mediante `TCP_PORTS`, en este orden: interfaz web, página de
archivos, puerto torrent, SSH. La interfaz web y la página de archivos escuchan en `127.0.0.1`,
detrás de Traefik. El puerto torrent, en TCP y UDP, y el puerto SSH están abiertos en el
cortafuegos, en el servicio que lleva el nombre de la instancia.

El módulo nunca guarda estos puertos en su entorno: el núcleo es su dueño y asigna otros nuevos
al restaurar y al clonar. Cada acción separa `TCP_PORTS` con `qm.ports()`. En cada arranque del
pod, `write-ports-env` los escribe en el archivo de ejecución `%t/qbittorrent-ports.env`, que
leen las unidades. El puerto torrent no se puede cambiar: un puerto elegido a mano no quedaría
reservado en el núcleo, que más tarde podría asignarlo a otro módulo.

El pod usa la red por defecto de Podman rootless, pasta. A un smarthost del nodo, como el módulo
de correo local, se llega con el nombre `cluster-localnode`. El núcleo lo resuelve a la IP de
VPN del nodo en `/etc/hosts`, y Podman copia ese archivo en el pod.

## Componentes

| Contenedor | Imagen | Función |
| --- | --- | --- |
| `qbittorrent-app` | `qbittorrentofficial/qbittorrent-nox` | interfaz web y motor torrent, se ejecuta con uid 1000 |
| `dufs-app` | `sigoden/dufs` | página de archivos: listar, descargar, zip, buscar, eliminar |
| `rsync-app` | `qbittorrent-rsync`, construida en este repositorio | OpenSSH y `rrsync -ro` |

### Unidades de systemd

`qbittorrent.service` crea el pod y arranca las tres unidades `*-app.service`. Antes de que
arranque el pod, escribe el archivo de puertos, crea el volumen `downloads` y asigna su carpeta
superior a uid 1000, con una carpeta `temp` dentro. Podman da a un volumen vacío el propietario
del punto de montaje en cada montaje, aquí root, así que la carpeta no debe quedar vacía.

`qbittorrent-app.service` ejecuta `qbittorrent-apply-config` antes de arrancar. qBittorrent
reescribe todo su archivo de configuración al salir, así que el módulo solo escribe sus ajustes
mientras qBittorrent está detenido.

## La cuenta

Una sola cuenta abre la interfaz web y la página de archivos. `configure-module` guarda su
nombre como `ADMIN_USERNAME` y dos hashes de su contraseña en `state/secrets/webui.env`:

- `WEBUI_PASSWORD_PBKDF2`, PBKDF2-HMAC-SHA512, que `qbittorrent-apply-config` escribe en
  `qBittorrent.conf` junto con el nombre de usuario;
- `FILES_PASSWORD_SHA512`, SHA-512 crypt, el único hash que acepta dufs. El Python del núcleo no
  tiene el módulo crypt, así que el módulo llama a libxcrypt del nodo mediante ctypes.

La contraseña en claro nunca se escribe. Un nombre o una contraseña nuevos surten efecto en el
siguiente reinicio, que realiza `configure-module`.

## La página de archivos

Antes de que arranque dufs, `write-dufs-env` escribe `DUFS_AUTH=<user>:<hash>@/:rw` en el
archivo de ejecución `%t/dufs-auth.env`, con modo 0600, que la unidad pasa con `--env-file`. Sin
hash, falla, así que dufs nunca arranca abierto a todo el mundo. Entonces dufs pide la cuenta
con autenticación HTTP Basic, en cada petición. Una contraseña con hash desactiva la
autenticación Digest.

dufs se ejecuta con `--allow-delete --allow-archive --allow-search`, así que `rw` solo permite
eliminar. La subida, el cambio de nombre y las carpetas nuevas permanecen desactivados.

`?tokengen` sobre un archivo devuelve un token firmado con una clave derivada del usuario y del
hash. `?token=` abre solo ese archivo, únicamente con `GET`, durante tres días. Un nombre de
usuario o una contraseña nuevos cambian la clave y anulan todos los tokens.

## rsync

`rsync-app` ejecuta `sshd` en el puerto SSH, en su propia imagen construida a partir de
[rsync/Containerfile](../../rsync/Containerfile):

- una sola cuenta, uid 1000, sin contraseña, con el nombre de `ADMIN_USERNAME`. La imagen la
  trae como `admin`. El entrypoint la renombra en `/etc/passwd`, `/etc/shadow` y `/etc/group` y
  la escribe en `AllowUsers`, y después comprueba ambas cosas antes de arrancar sshd. El archivo
  de claves autorizadas es global, así que solo `AllowUsers` limita las claves a esta cuenta;
- `PasswordAuthentication no`, `PermitTTY no`, `DisableForwarding yes`;
- `ForceCommand /usr/bin/rrsync -ro /downloads`: cada comando se convierte en un rsync de solo
  lectura con raíz en las descargas, y se rechaza `..`;
- las descargas montadas en solo lectura.

Las claves proceden de `state/ssh_authorized_keys`, escrito por `configure-module` y montado en
solo lectura. `configure-module` solo acepta líneas de clave simples de un tipo conocido cuyo
blob coincide con ese tipo, así que ninguna clave lleva opciones. Las claves de host residen en
el volumen `ssh-hostkeys`.

## Copia de seguridad y restauración

[state-include.conf](../../imageroot/etc/state-include.conf) lista `state/secrets` (los hashes de
la contraseña), `state/ssh_authorized_keys` y los volúmenes `ssh-hostkeys`,
`qbittorrent-config` y `downloads`.

`module-dump-state` se ejecuta antes de cada copia de seguridad. Escribe
`etc/state-exclude.conf`, que deja fuera `volumes/downloads` salvo que `BACKUP_DOWNLOADS` esté
activado. `volumes/downloads/temp` siempre queda fuera.

`restore-module` vuelve a copiar el host, el nombre de usuario y los ajustes de Let's Encrypt,
correo y copia de seguridad, y después ejecuta `configure-module` con `lets_encrypt`
desactivado. La instancia restaurada usa los puertos que le ha asignado el núcleo.
`clone-module` ejecuta `configure-module` del mismo modo.

`configure-module/01validate` compara el host con `TRAEFIK_HOST` antes de consultar a Traefik.
Una restauración o una clonación conserva el host de origen mientras el origen aún tiene su
ruta.

## Acciones

| Acción | Finalidad |
| --- | --- |
| `create-module` | primeros ajustes: correo y copia de seguridad de las descargas desactivados |
| `configure-module` | validar, escribir los ajustes, los hashes de la contraseña y las claves, abrir el cortafuegos, definir las dos rutas de Traefik, reiniciar |
| `get-configuration` | ajustes con los puertos y las claves, nunca la contraseña |
| `restore-module` | volver a copiar los ajustes y después `configure-module` |
| `clone-module` | `configure-module` con los ajustes del origen |
| `destroy-module` | cerrar los puertos en el cortafuegos |

El evento `smarthost-changed` escribe el nuevo smarthost y reinicia `qbittorrent-app`.

Todos los campos de configuración están en
[configure-module/validate-input.json](../../imageroot/actions/configure-module/validate-input.json).
