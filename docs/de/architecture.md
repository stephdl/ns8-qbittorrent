# Architektur

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · **Deutsch**

Wie ns8-qbittorrent intern funktioniert. Zur täglichen Nutzung des Moduls siehe das
[Administratorhandbuch](admin-guide.md).

## Netzwerk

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

Der Core vergibt vier TCP-Ports über `TCP_PORTS`, in dieser Reihenfolge: Weboberfläche,
Dateiseite, Torrent-Port, SSH. Die Weboberfläche und die Dateiseite lauschen auf `127.0.0.1`,
hinter Traefik. Der Torrent-Port, in TCP und UDP, und der SSH-Port sind in der Firewall
geöffnet, im Dienst, der nach der Instanz benannt ist.

Das Modul speichert diese Ports nie in seiner Umgebung: Sie gehören dem Core, und er vergibt
bei Wiederherstellung und Klonen neue. Jede Aktion teilt `TCP_PORTS` mit `qm.ports()` auf. Bei
jedem Start des Pods schreibt `write-ports-env` sie in die Laufzeitdatei
`%t/qbittorrent-ports.env`, die die Units lesen. Der Torrent-Port kann nicht geändert werden:
Ein von Hand gewählter Port wäre beim Core nicht reserviert, sodass dieser ihn später an ein
anderes Modul vergeben könnte.

Der Pod verwendet das Standardnetzwerk von rootless Podman, pasta. Ein Smarthost auf dem
Knoten, zum Beispiel das lokale Mail-Modul, wird unter dem Namen `cluster-localnode` erreicht.
Der Core löst ihn in `/etc/hosts` in die VPN-IP des Knotens auf, und Podman kopiert diese Datei
in den Pod.

## Komponenten

| Container | Image | Aufgabe |
| --- | --- | --- |
| `qbittorrent-app` | `qbittorrentofficial/qbittorrent-nox` | Weboberfläche und Torrent-Engine, läuft mit uid 1000 |
| `dufs-app` | `sigoden/dufs` | Dateiseite: auflisten, herunterladen, zippen, suchen, löschen |
| `rsync-app` | `qbittorrent-rsync`, in diesem Repository gebaut | OpenSSH und `rrsync -ro` |

### systemd-Units

`qbittorrent.service` erstellt den Pod und startet die drei Units `*-app.service`. Bevor der
Pod startet, schreibt er die Port-Datei, erstellt das Volume `downloads` und übergibt dessen
obersten Ordner an uid 1000, mit einem Ordner `temp` darin. Podman gibt einem leeren Volume bei
jedem Einhängen den Eigentümer des Einhängepunkts, hier root, daher darf der Ordner nicht leer
bleiben.

`qbittorrent-app.service` führt vor dem Start `qbittorrent-apply-config` aus. qBittorrent
überschreibt beim Beenden seine gesamte Konfigurationsdatei, daher schreibt das Modul seine
Einstellungen nur, während qBittorrent angehalten ist.

## Das Konto

Ein Konto öffnet die Weboberfläche und die Dateiseite. `configure-module` speichert seinen
Namen als `ADMIN_USERNAME` und zwei Hashes seines Passworts in `state/secrets/webui.env`:

- `WEBUI_PASSWORD_PBKDF2`, PBKDF2-HMAC-SHA512, den `qbittorrent-apply-config` mit dem
  Benutzernamen in `qBittorrent.conf` schreibt;
- `FILES_PASSWORD_SHA512`, SHA-512 crypt, der einzige Hash, den dufs akzeptiert. Das Python des
  Cores hat kein Modul crypt, daher ruft das Modul die libxcrypt des Knotens über ctypes auf.

Das Passwort im Klartext wird nie geschrieben. Ein neuer Name oder ein neues Passwort wird beim
nächsten Neustart wirksam, den `configure-module` ausführt.

## Die Dateiseite

Bevor dufs startet, schreibt `write-dufs-env` `DUFS_AUTH=<user>:<hash>@/:rw` in die
Laufzeitdatei `%t/dufs-auth.env`, Modus 0600, die die Unit mit `--env-file` übergibt. Ohne Hash
schlägt das fehl, sodass dufs nie für alle offen startet. dufs fragt dann bei jeder Anfrage mit
HTTP Basic auth nach dem Konto. Ein gehashtes Passwort deaktiviert Digest auth.

dufs läuft mit `--allow-delete --allow-archive --allow-search`, sodass `rw` nur das Löschen
erlaubt. Hochladen, Umbenennen und neue Ordner bleiben deaktiviert.

`?tokengen` an einer Datei liefert ein Token, das mit einem aus Benutzer und Hash abgeleiteten
Schlüssel signiert ist. `?token=` öffnet nur diese Datei, nur mit `GET`, drei Tage lang. Ein
neuer Benutzername oder ein neues Passwort ändert den Schlüssel und beendet jedes Token.

## rsync

`rsync-app` führt `sshd` auf dem SSH-Port aus, in seinem eigenen Image, gebaut aus
[rsync/Containerfile](../../rsync/Containerfile):

- ein Konto, uid 1000, ohne Passwort, benannt nach `ADMIN_USERNAME`. Das Image liefert es als
  `admin` aus. Der Entrypoint benennt es in `/etc/passwd`, `/etc/shadow` und `/etc/group` um und
  schreibt es in `AllowUsers`, dann prüft er beides, bevor er sshd startet. Die Datei der
  autorisierten Schlüssel ist global, daher beschränkt allein `AllowUsers` die Schlüssel auf
  dieses Konto;
- `PasswordAuthentication no`, `PermitTTY no`, `DisableForwarding yes`;
- `ForceCommand /usr/bin/rrsync -ro /downloads`: Jeder Befehl wird zu einem nur lesenden rsync
  mit den Downloads als Wurzel, `..` wird abgelehnt;
- die Downloads sind schreibgeschützt eingebunden.

Die Schlüssel kommen aus `state/ssh_authorized_keys`, das von `configure-module` geschrieben und
schreibgeschützt eingebunden wird. `configure-module` akzeptiert nur reine Schlüsselzeilen
eines bekannten Typs, deren Blob zu diesem Typ passt, sodass kein Schlüssel Optionen mitbringt.
Die Host-Schlüssel liegen im Volume `ssh-hostkeys`.

## Sicherung und Wiederherstellung

[state-include.conf](../../imageroot/etc/state-include.conf) listet `state/secrets` (die
Passwort-Hashes), `state/ssh_authorized_keys` und die Volumes `ssh-hostkeys`,
`qbittorrent-config` und `downloads` auf.

`module-dump-state` läuft vor jeder Sicherung. Es schreibt `etc/state-exclude.conf`, das
`volumes/downloads` auslässt, außer wenn `BACKUP_DOWNLOADS` aktiviert ist.
`volumes/downloads/temp` wird immer ausgelassen.

`restore-module` kopiert den Host, den Benutzernamen und die Einstellungen zu Let's Encrypt,
E-Mail und Sicherung zurück und führt dann `configure-module` mit deaktiviertem `lets_encrypt`
aus. Die wiederhergestellte Instanz verwendet die Ports, die der Core ihr gegeben hat.
`clone-module` führt `configure-module` auf dieselbe Weise aus.

`configure-module/01validate` vergleicht den Host mit `TRAEFIK_HOST`, bevor es Traefik prüft.
Eine Wiederherstellung oder ein Klonen behält den Host der Quelle, solange die Quelle ihre
Route noch hält.

## Aktionen

| Aktion | Zweck |
| --- | --- |
| `create-module` | erste Einstellungen: E-Mail und Sicherung der Downloads deaktiviert |
| `configure-module` | validieren, die Einstellungen, die Passwort-Hashes und die Schlüssel schreiben, die Firewall öffnen, die zwei Traefik-Routen setzen, neu starten |
| `get-configuration` | Einstellungen mit den Ports und den Schlüsseln, niemals das Passwort |
| `restore-module` | die Einstellungen zurückkopieren, dann `configure-module` |
| `clone-module` | `configure-module` mit den Einstellungen der Quelle |
| `destroy-module` | die Ports in der Firewall schließen |

Das Ereignis `smarthost-changed` schreibt den neuen Smarthost und startet `qbittorrent-app`
neu.

Alle Konfigurationsfelder stehen in
[configure-module/validate-input.json](../../imageroot/actions/configure-module/validate-input.json).
