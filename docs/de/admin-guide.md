# Administratorhandbuch

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · **Deutsch**

Dieses Handbuch ist für den NS8-Administrator, der das Modul betreibt. Wer herunterlädt, hat
ein eigenes [Benutzerhandbuch](user-guide.md). Wie das Modul intern funktioniert, steht in der
[Architektur](architecture.md).

Die Beispiele verwenden die Instanz `qbittorrent1`.

## Installation

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

Die Ausgabe des Befehls liefert den Namen der Instanz, zum Beispiel `qbittorrent1`.

Der Core gibt der Instanz vier TCP-Ports. Mehrere Instanzen können auf einem Knoten laufen,
jede mit eigenem Hostnamen und eigenen Ports.

## Seiten des Moduls

**Status** zeigt die Dienste, die Images und die Volumes. Zwei Karten öffnen die
qBittorrent-Weboberfläche und die Dateiseite. Die Karte **Netzwerk** zeigt die Ports, die Sie
auf Ihrem Router weiterleiten müssen.

**Einstellungen** enthält den Hostnamen, Let's Encrypt, das Konto, die E-Mail-Benachrichtigungen
und die Sicherung der Downloads.

**Rsync** enthält die SSH-Schlüssel, die die Downloads abholen dürfen, und den auszuführenden
Befehl.

## Einstellungen

Füllen Sie **Einstellungen** aus, oder senden Sie auf der Kommandozeile mindestens `host` und
`admin_username` und beim ersten Mal `admin_password`:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

### Felder

- `host`: Hostname der Weboberfläche, zum Beispiel `torrent.example.org`. Erforderlich. Die
  Dateiseite liegt unter `/files/` desselben Hosts.
- `lets_encrypt`: ein Let's-Encrypt-Zertifikat anfordern (true/false). Der Host muss auf den
  Knoten zeigen.
- `admin_username`: Benutzername für die Weboberfläche, die Dateiseite und rsync. Erforderlich.
  3 bis 32 Buchstaben, Ziffern, Punkte, Bindestriche oder Unterstriche, beginnend mit einem
  Buchstaben oder einer Ziffer. Namen aus dem rsync-Image, wie `root` oder `sshd`, werden
  abgelehnt. Er kann später geändert werden: Der nächste Neustart übernimmt ihn, und
  rsync-Clients müssen den neuen Namen verwenden.
- `admin_password`: Passwort desselben Kontos. Beim ersten Mal erforderlich, leer behält das
  aktuelle. Mindestens 12 Zeichen, mit einem Großbuchstaben, einem Kleinbuchstaben, einer
  Ziffer und einem Sonderzeichen. Das Modul speichert nur seine Hashes: PBKDF2 für
  qBittorrent, SHA-512 crypt für dufs.
- `ssh_authorized_keys`: öffentliche SSH-Schlüssel, die rsync verwenden dürfen, einer pro
  Zeile. Lassen Sie das Feld weg, um die aktuellen Schlüssel zu behalten, senden Sie `""`, um
  alle zu entfernen. Zeilen, die mit `#` beginnen, werden ignoriert. Ein Schlüssel mit
  Optionen, wie `command=`, wird abgelehnt.
- `mail_notify`: eine E-Mail senden, wenn ein Download endet (true/false). Benötigt `mail_to`.
- `mail_to`: Empfänger der E-Mail.
- `mail_from`: Absender. Leer bedeutet `noreply@<host>`.
- `backup_downloads`: die Downloads in die Sicherung des Clusters aufnehmen (true/false).
  Standardmäßig deaktiviert.

Lesen Sie die Einstellungen mit den Ports wieder aus:

```sh
api-cli run module/qbittorrent1/get-configuration
```

### Netzwerk

Der Core gibt der Instanz ihre Ports bei der Installation, und sie können nicht geändert
werden. Lesen Sie sie auf der Karte **Netzwerk** der Seite Status oder in `get-configuration`
ab. Zwei davon sind in der Firewall des Knotens geöffnet:

- der Torrent-Port, in TCP und UDP. Leiten Sie ihn auf Ihrem Router weiter, sonst können Peers
  Sie nicht erreichen und die Downloads bleiben langsam;
- der SSH-Port, in TCP, für rsync. Leiten Sie ihn nur weiter, wenn ein Server außerhalb Ihres
  Netzwerks die Downloads abholt.

Die Weboberfläche und die Dateiseite laufen über Traefik auf Port 443, unter dem Hostnamen.

## Die Downloads mit rsync abholen

1. Erstellen Sie auf dem abholenden Server einen Schlüssel, falls er keinen hat:
   `ssh-keygen -t ed25519`.
2. Fügen Sie seinen öffentlichen Schlüssel, die `.pub`-Datei, auf der Seite **Rsync** ein und
   speichern Sie.
3. Führen Sie auf diesem Server den auf der Seite angezeigten Befehl aus. Die
   Kopierschaltfläche übernimmt ihn vollständig:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

Der SSH-Benutzer ist der Benutzername aus den Einstellungen. Der Pfad beginnt beim
Download-Volume: `/` ist alles, `/movies/` ein Ordner. Ein zweiter Lauf kopiert nur, was sich
geändert hat. Setzen Sie den Befehl in einen Cronjob oder einen systemd-Timer, um nach Zeitplan
abzuholen.

Ein Schlüssel kann mit rsync nur lesen. Er erhält keine Shell und keine Portweiterleitung und
kann nicht schreiben oder löschen. Um einem Server den Zugriff zu entziehen, entfernen Sie
seinen Schlüssel und speichern Sie.

Die SSH-Host-Schlüssel bleiben über Neustarts, Updates und Wiederherstellungen hinweg gleich,
sodass der Server der Instanz weiterhin vertraut.

## E-Mail-Benachrichtigungen

Aktivieren Sie **E-Mail am Ende eines Downloads** und geben Sie den Empfänger ein.
qBittorrent versendet die E-Mail selbst, über den Smarthost des Clusters. Richten Sie zuerst
den Smarthost in den Cluster-Einstellungen ein.

Wenn sich der Smarthost ändert, schreibt das Modul die neuen Einstellungen und startet
qBittorrent neu. Ohne Smarthost bleibt die Benachrichtigung deaktiviert.

## Sicherung, Wiederherstellung, Klonen und Verschieben

Die Sicherung des Clusters enthält die Einstellungen, den Passwort-Hash, die SSH-Schlüssel und
Host-Schlüssel und die Konfiguration von qBittorrent mit seiner Torrent-Liste.

Die Downloads sind standardmäßig nicht enthalten, da sie groß sein können und sich erneut
herunterladen lassen. Aktivieren Sie **Heruntergeladene Dateien sichern**, um sie zu behalten.
Der Ordner `temp` mit den unfertigen Downloads wird nie gespeichert.

### Wiederherstellung

Eine wiederhergestellte oder geklonte Instanz hat keine Web-Route, bis Sie die Einstellungen
mit ihrem Hostnamen speichern. Bis dahin verweigert die Seite Rsync das Speichern, sodass die
Instanz die Route der Quelle nicht übernehmen kann.

Die Wiederherstellung bringt die Einstellungen, das Passwort und die SSH-Schlüssel zurück. Die
Instanz erhält neue Ports vom Core: Prüfen Sie diese auf der Karte **Netzwerk** der Seite Status
und passen Sie Ihren Router und den rsync-Befehl Ihrer Server an.

Ohne die Downloads in der Sicherung kommt die Torrent-Liste ohne Dateien zurück. Wählen Sie in
der Weboberfläche die Torrents aus und führen Sie **Erneute Überprüfung erzwingen** aus: Sie
werden erneut heruntergeladen.

Let's Encrypt ist nach einer Wiederherstellung deaktiviert, weil der Host möglicherweise noch
nicht auf den neuen Knoten zeigt. Lassen Sie den DNS-Namen auf den Knoten zeigen und
aktivieren Sie es dann wieder.

### Klonen und Verschieben

Ein Klon kopiert auch die Downloads. Er erhält neue Ports vom Core, leiten Sie also die neuen
Torrent- und SSH-Ports auf Ihrem Router weiter. Let's Encrypt ist deaktiviert, wie nach einer
Wiederherstellung.

## Deinstallation

```sh
remove-module --no-preserve qbittorrent1
```

Das Modul schließt seine Ports in der Firewall.

## Fehlerbehebung

**Die Dateiseite fragt ständig nach dem Passwort.** Sie verwendet das Konto aus den
Einstellungen, dasselbe wie die Weboberfläche. Nach einer Änderung von Benutzername oder
Passwort behält der Browser möglicherweise das alte: Schließen Sie den Tab oder öffnen Sie die
Seite in einem privaten Fenster.

**Die Anmeldung schlägt fehl.** Prüfen Sie, ob Sie den in den Einstellungen festgelegten
Hostnamen öffnen. Die Weboberfläche lehnt einen anderen Namen ab. Wenn sich zwei Instanzen auf
zwei Knoten einen Hostnamen teilen, erreicht der Browser möglicherweise die falsche.

**Peers verbinden sich nicht.** Leiten Sie den Torrent-Port auf dem Router weiter, in TCP und
UDP.

**rsync meldet `Permission denied (publickey)`.** Der Schlüssel steht nicht auf der Seite
Rsync, oder der Server verwendet einen anderen Schlüssel. Übergeben Sie den richtigen mit
`ssh -i`.

**rsync meldet `rrsync error`.** Der Befehl verlangt etwas anderes als ein Lesen mit rsync, zum
Beispiel eine Shell oder ein Schreiben. Nur Lesen funktioniert.

**Es kommt keine E-Mail an.** Prüfen Sie den Smarthost des Clusters und den Empfänger. Die
Protokolle von qBittorrent stehen im Journal des Moduls:

```sh
runagent -m qbittorrent1 journalctl --user -u qbittorrent-app.service
```
