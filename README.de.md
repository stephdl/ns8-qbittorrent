# ns8-qbittorrent

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · **Deutsch**

Ein [qBittorrent](https://www.qbittorrent.org)-Client für
[NethServer 8](https://github.com/NethServer/ns8-core). Fügen Sie Torrents in der
qBittorrent-Weboberfläche hinzu. Die fertigen Dateien laden Sie dann über eine Webseite
herunter oder holen sie mit rsync von einem anderen Server aus ab. qBittorrent kann nach einem
abgeschlossenen Download eine E-Mail über den Smarthost des Clusters senden.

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

Ein einziges Konto, dessen Benutzername bei der Installation gewählt wird, öffnet die
Weboberfläche und die Dateiseite unter `/files/`. Die Dateiseite fragt es mit HTTP Basic auth
ab, sodass ein direkter Link oder `curl -u` ohne die Weboberfläche funktioniert. Sie listet auf,
lädt herunter, packt als Zip und löscht, kann aber weder hochladen noch umbenennen. Ein
Freigabelink, erzeugt mit `?tokengen`, öffnet eine einzelne Datei drei Tage lang ohne das Konto.
Ein Server holt die Downloads mit rsync über SSH ab, nur lesend, mit einem Schlüssel, der auf
der Seite Rsync eingefügt wurde.

## Dokumentation

- [Administratorhandbuch](docs/de/admin-guide.md): Installation, Einstellungen, rsync, E-Mail,
  Sicherung und Wiederherstellung, Fehlerbehebung.
- [Benutzerhandbuch](docs/de/user-guide.md): für die Person, die herunterlädt. Anmelden, Torrents
  hinzufügen, Dateien abholen.
- [Architektur](docs/de/architecture.md): Container, Ports, Anmeldung an der Dateiseite, rsync,
  Sicherung und Aktionen.

## Schnellstart

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

Die Ausgabe des Befehls liefert den Namen der Instanz, zum Beispiel `qbittorrent1`. Füllen Sie
dann die Seite Einstellungen aus, oder:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

Let's Encrypt benötigt für `host` einen gültigen öffentlichen Domainnamen, der auf den Knoten
zeigt. Setzen Sie `lets_encrypt` nur dann auf `true`, sonst schlägt die Zertifikatsanforderung
fehl.

Öffnen Sie `https://torrent.example.org/` und melden Sie sich mit dem gewählten Benutzernamen
und Passwort an. Leiten Sie den Torrent-Port, der auf der Karte Netzwerk der Seite Status
angezeigt wird, auf Ihrem Router weiter, sonst können Peers Sie nicht erreichen.

Die Downloads sind standardmäßig nicht in der Sicherung des Clusters enthalten. Aktivieren Sie
in den Einstellungen **Heruntergeladene Dateien sichern**, um sie zu behalten. Siehe das
Administratorhandbuch.

## Bekannte Einschränkungen

- Nur ein Konto. Jeder, der das Passwort hat, sieht und löscht jeden Download.
- Die Dateiseite bremst falsche Passwörter nicht. Die Weboberfläche sperrt eine Adresse nach
  wenigen Fehlversuchen, die Dateiseite nicht.
- Auf der Dateiseite lassen sich nicht mehrere Dateien auswählen. Laden Sie einen Ordner als
  Zip herunter oder verwenden Sie rsync.
- Der SSH-Port für rsync ist für das gesamte Internet offen. Nur die aufgelisteten Schlüssel
  erhalten Zugang, aber er erscheint in Portscans.
- Let's Encrypt wird nach einer Wiederherstellung oder einem Klonen deaktiviert. Aktivieren Sie
  es in den Einstellungen wieder.

## Tests

Die Unit-Tests der Python-Bibliothek des Moduls laufen in Containern, nur mit podman:

```sh
tests/unit/run.sh
```

Sie laufen mit Python 3.11 und 3.13, den Versionen des NS8-Cores, und decken die Prüfungen ab,
die den Dateizugriff schützen: SSH-Schlüssel, das Konto der Dateiseite, die Ausschlussliste der
Sicherung und den Benutzernamen. Die CI führt sie vor dem Bauen des Images aus.

Die Robot-Framework-Tests in [tests/](tests/) laufen auf einem NS8-Knoten, eine Datei pro
Thema, in einem von zwei Szenarien:

- `install` installiert das zu testende Image auf einem sauberen Knoten.
- `update` installiert das stabile Release der stephdl-Forge, danach bringt `15_update` es mit
  `update-module` auf das zu testende Image. Es prüft, dass die Einstellungen, das Konto, die
  Downloads, die Torrent-Liste und der SSH-Host-Schlüssel von rsync das Update überstehen.

Danach führen beide Szenarien dieselben Prüfungen aus: die Validierung von Benutzername,
Passwort und Schlüssel (nur bei der Installation), die Firewall, den Eigentümer des
Download-Volumes, die Anmeldung an der Weboberfläche, die Dateiseite mit und ohne Konto,
Freigabelinks, eine Änderung des Benutzernamens bei allen drei Anmeldungen, rsync mit einem
erzeugten Schlüssel und dass ein Schlüssel keine Shell erhält, nicht schreiben kann und die
Downloads nicht verlassen kann.

Die Testsuite für die Sicherung führt zwei Sicherungen in das lokale Repository von Knoten 1
aus und stellt jede an Ort und Stelle wieder her: eine mit den Downloads, eine ohne, was der
Standard ist. Nach jeder Wiederherstellung prüft sie die Einstellungen, das Konto, beide
Routen, die neuen Ports, die Torrent-Liste und den SSH-Host-Schlüssel. Bei der
Sicherung mit Downloads kommen diese ohne die unfertigen Teile aus `temp` zurück. Bei der
Sicherung ohne Downloads fehlen sie weiterhin. Danach wird das Modul entfernt.

Die CI führt `install` und `update` auf Rocky Linux 9 und Debian 13 aus und rotiert dabei die
Kombinationen. Um ein einzelnes Szenario von Hand auszuführen, übergeben Sie Robot
`-v SCENARIO:update`.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest
```

## Übersetzungen

Die Oberfläche ist in `ui/public/i18n/<lang>/translation.json` ins Englische, Französische,
Italienische, Deutsche, Spanische, Portugiesische, brasilianische Portugiesisch und Baskische
übersetzt. Diese README und die Seiten in `docs/` sind in `README.<lang>.md` und
`docs/<lang>/` ins Französische, Spanische, Italienische und Deutsche übersetzt.
