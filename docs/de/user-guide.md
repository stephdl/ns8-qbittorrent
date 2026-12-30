# Benutzerhandbuch

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · **Deutsch**

Dieses Handbuch ist für die Person, die mit qBittorrent herunterlädt. Ihr Administrator nennt
Ihnen die Adresse, zum Beispiel `https://torrent.example.org/`, den Benutzernamen und das
Passwort.

## Anmelden

Öffnen Sie die Adresse und melden Sie sich mit Benutzername und Passwort an. Dasselbe Konto
öffnet die Weboberfläche und die Dateiseite.

## Einen Torrent hinzufügen

Klicken Sie in der Weboberfläche auf **Torrent-Link hinzufügen ...**, um einen Magnet-Link oder
einen Link zu einer `.torrent`-Datei einzufügen, oder auf **Torrent-Datei hinzufügen ...**, um
eine Datei hochzuladen. Der Download startet von selbst. Unfertige Dateien bleiben im Ordner
`temp`, bis sie vollständig sind. Lassen Sie diesen Ordner auf der Dateiseite unberührt: Wenn
Sie darin etwas löschen, gehen die laufenden Downloads kaputt.

Wenn Ihr Administrator es aktiviert hat, erhalten Sie eine E-Mail, wenn ein Download endet.

## Die Dateien abholen

Öffnen Sie `https://torrent.example.org/files/` oder klicken Sie auf der Seite Status des
Moduls auf die Schaltfläche **Dateien öffnen**. Der Browser fragt nach Benutzername und Passwort. Sie müssen sich
nicht zuerst an der Weboberfläche anmelden, daher können Sie ein Lesezeichen für die Seite oder
einen Ordner setzen.

Übergeben Sie in einem Terminal das Konto an `curl` oder `wget`:

```sh
curl -u myuser -O https://torrent.example.org/files/movies/film.mkv
```

Die Seite listet die fertigen Dateien und Ordner auf:

- Klicken Sie auf eine Datei, um sie herunterzuladen.
- Laden Sie einen ganzen Ordner über sein Download-Symbol als Zip herunter.
- Löschen Sie eine Datei oder einen Ordner über das Papierkorb-Symbol. Das lässt sich nicht
  rückgängig machen.
- Suchen Sie mit dem Feld oben.
- Melden Sie sich mit der Schaltfläche oben rechts ab.

Um eine Datei mit jemandem zu teilen, der kein Konto hat, öffnen Sie ihre Adresse mit
`?tokengen` am Ende, zum Beispiel
`https://torrent.example.org/files/movies/film.mkv?tokengen`. Die Seite zeigt ein Token an.
Senden Sie die Adresse mit `?token=` und diesem Token am Ende. Der Link öffnet nur diese Datei,
drei Tage lang. Wenn sich der Benutzername oder das Passwort ändert, endet jeder Link.

Sie können von dieser Seite aus keine Dateien hochladen oder umbenennen.

## Die Dateien von einem Server abholen

Ihr Administrator kann einem Server erlauben, die Dateien mit rsync abzuholen. Senden Sie den
öffentlichen SSH-Schlüssel dieses Servers, die `.pub`-Datei, niemals den privaten. Der
Administrator gibt Ihnen den auszuführenden Befehl zurück, zum Beispiel:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

Nur Lesen funktioniert. Löschen Sie die Dateien über die Dateiseite oder die Weboberfläche.

## Abmelden

Die Weboberfläche und die Dateiseite haben jeweils ihre eigene Anmeldung. Melden Sie sich von
der Weboberfläche über ihr Menü ab und von der Dateiseite mit der Schaltfläche oben rechts.
Möglicherweise merkt sich der Browser noch das Passwort der Dateiseite: Schließen Sie den
Browser, damit er es vergisst.
