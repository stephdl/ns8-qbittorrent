# Guía del usuario

[English](../user-guide.md) · [Français](../fr/user-guide.md) · **Español** · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Esta guía es para la persona que descarga con qBittorrent. Su administrador le da la dirección,
por ejemplo `https://torrent.example.org/`, el nombre de usuario y la contraseña.

## Iniciar sesión

Abra la dirección e inicie sesión con el nombre de usuario y la contraseña. La misma cuenta abre
la interfaz web y la página de archivos.

## Añadir un torrent

En la interfaz web, haga clic en **Agregar enlace torrent** para pegar un enlace magnet o un
enlace a un archivo `.torrent`, o en **Agregar archivo torrent** para subir uno. La descarga
empieza sola. Los archivos sin terminar permanecen en la carpeta `temp` hasta que se completan.
No toque esa carpeta en la página de archivos: eliminar algo de ella estropea las descargas en
curso.

Cuando su administrador lo ha activado, recibe un correo al terminar una descarga.

## Obtener los archivos

Abra `https://torrent.example.org/files/`, o use el botón **Abrir los archivos** de la página
Estado del módulo. El navegador pide el nombre de usuario y la contraseña. No necesita iniciar
sesión antes en la interfaz web, así que puede guardar en marcadores la página o una carpeta.

Desde un terminal, pase la cuenta a `curl` o `wget`:

```sh
curl -u myuser -O https://torrent.example.org/files/movies/film.mkv
```

La página lista los archivos y carpetas terminados:

- Haga clic en un archivo para descargarlo.
- Descargue una carpeta entera como zip con su icono de descarga.
- Elimine un archivo o una carpeta con su icono de papelera. Esto no se puede deshacer.
- Busque con el cuadro de la parte superior.
- Cierre la sesión con el botón de arriba a la derecha.

Para compartir un archivo con alguien que no tiene cuenta, abra su dirección con `?tokengen` al
final, por ejemplo `https://torrent.example.org/files/movies/film.mkv?tokengen`. La página
muestra un token. Envíe la dirección con `?token=` y ese token al final. El enlace abre solo ese
archivo, durante tres días. Cambiar el nombre de usuario o la contraseña anula todos los
enlaces.

No puede subir ni renombrar archivos desde esta página.

## Obtener los archivos desde un servidor

Su administrador puede permitir que un servidor obtenga los archivos con rsync. Envíe la clave
SSH pública de ese servidor, el archivo `.pub`, nunca la privada. El administrador le devuelve
el comando que debe ejecutar, por ejemplo:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

Solo funciona la lectura. Elimine los archivos desde la página de archivos o desde la interfaz
web.

## Cerrar sesión

La interfaz web y la página de archivos mantienen cada una su propio inicio de sesión. Cierre la
sesión de la interfaz web con su menú, y la de la página de archivos con el botón de arriba a la
derecha. El navegador puede seguir recordando la contraseña de la página de archivos: cierre el
navegador para que la olvide.
