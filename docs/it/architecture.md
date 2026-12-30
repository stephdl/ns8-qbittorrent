# Architettura

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · **Italiano** · [Deutsch](../de/architecture.md)

Come funziona ns8-qbittorrent al suo interno. Per l'uso quotidiano del modulo, vedere la
[guida per l'amministratore](admin-guide.md).

## Rete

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

Il core assegna quattro porte TCP tramite `TCP_PORTS`, in questo ordine: WebUI, pagina dei file,
porta torrent, SSH. La WebUI e la pagina dei file sono in ascolto su `127.0.0.1`, dietro
Traefik. La porta torrent, in TCP e UDP, e la porta SSH sono aperte nel firewall, nel servizio
con il nome dell'istanza.

Il modulo non salva mai queste porte nel proprio ambiente: appartengono al core, che ne assegna
di nuove al ripristino e alla clonazione. Ogni azione suddivide `TCP_PORTS` con `qm.ports()`. A
ogni avvio del pod, `write-ports-env` le scrive nel file di runtime `%t/qbittorrent-ports.env`,
letto dalle unità. La porta torrent non può essere cambiata: una porta scelta a mano non sarebbe
riservata presso il core, che potrebbe poi assegnarla a un altro modulo.

Il pod usa la rete predefinita di Podman rootless, pasta. Uno smarthost sul nodo, come il modulo
di posta locale, viene raggiunto con il nome `cluster-localnode`. Il core lo risolve nell'IP VPN
del nodo in `/etc/hosts`, e Podman copia quel file nel pod.

## Componenti

| Container | Immagine | Ruolo |
| --- | --- | --- |
| `qbittorrent-app` | `qbittorrentofficial/qbittorrent-nox` | WebUI e motore torrent, in esecuzione con uid 1000 |
| `dufs-app` | `sigoden/dufs` | pagina dei file: elenco, download, zip, ricerca, eliminazione |
| `rsync-app` | `qbittorrent-rsync`, costruita in questo repository | OpenSSH e `rrsync -ro` |

### Unità systemd

`qbittorrent.service` crea il pod e avvia le tre unità `*-app.service`. Prima dell'avvio del
pod, scrive il file delle porte, crea il volume `downloads` e assegna la sua cartella principale
a uid 1000, con all'interno una cartella `temp`. Podman assegna a un volume vuoto il
proprietario del punto di montaggio a ogni mount, qui root, quindi la cartella non deve restare
vuota.

`qbittorrent-app.service` esegue `qbittorrent-apply-config` prima di avviarsi. qBittorrent
riscrive l'intero file di configurazione all'uscita, quindi il modulo scrive le proprie
impostazioni solo mentre qBittorrent è fermo.

## L'account

Un solo account apre la WebUI e la pagina dei file. `configure-module` salva il suo nome come
`ADMIN_USERNAME` e due hash della sua password in `state/secrets/webui.env`:

- `WEBUI_PASSWORD_PBKDF2`, PBKDF2-HMAC-SHA512, che `qbittorrent-apply-config` scrive in
  `qBittorrent.conf` insieme al nome utente;
- `FILES_PASSWORD_SHA512`, SHA-512 crypt, l'unico hash accettato da dufs. Il Python del core non
  ha il modulo crypt, quindi il modulo chiama libxcrypt del nodo tramite ctypes.

La password in chiaro non viene mai scritta. Un nuovo nome o una nuova password hanno effetto al
riavvio successivo, eseguito da `configure-module`.

## La pagina dei file

Prima dell'avvio di dufs, `write-dufs-env` scrive `DUFS_AUTH=<user>:<hash>@/:rw` nel file di
runtime `%t/dufs-auth.env`, con permessi 0600, che l'unità passa con `--env-file`. Senza un hash
fallisce, così dufs non si avvia mai aperto a tutti. dufs richiede poi l'account con
l'autenticazione HTTP Basic, a ogni richiesta. Una password con hash disattiva l'autenticazione
Digest.

dufs viene eseguito con `--allow-delete --allow-archive --allow-search`, quindi `rw` concede
solo l'eliminazione. Caricamento, rinomina e nuove cartelle restano disattivati.

`?tokengen` su un file restituisce un token firmato con una chiave derivata dall'utente e
dall'hash. `?token=` apre solo quel file, solo con `GET`, per tre giorni. Un nuovo nome utente o
una nuova password cambia la chiave e annulla tutti i token.

## rsync

`rsync-app` esegue `sshd` sulla porta SSH, in una propria immagine costruita da
[rsync/Containerfile](../../rsync/Containerfile):

- un solo account, uid 1000, senza password, con il nome di `ADMIN_USERNAME`. L'immagine lo
  fornisce come `admin`. L'entrypoint lo rinomina in `/etc/passwd`, `/etc/shadow` e
  `/etc/group` e lo scrive in `AllowUsers`, poi verifica entrambe le cose prima di avviare sshd.
  Il file delle chiavi autorizzate è globale, quindi è solo `AllowUsers` a limitare le chiavi a
  questo account;
- `PasswordAuthentication no`, `PermitTTY no`, `DisableForwarding yes`;
- `ForceCommand /usr/bin/rrsync -ro /downloads`: ogni comando diventa un rsync in sola lettura
  con radice nei download, `..` rifiutato;
- i download montati in sola lettura.

Le chiavi provengono da `state/ssh_authorized_keys`, scritto da `configure-module` e montato in
sola lettura. `configure-module` accetta solo semplici righe di chiave di un tipo noto il cui
blob corrisponde a quel tipo, quindi nessuna chiave porta opzioni. Le chiavi host si trovano nel
volume `ssh-hostkeys`.

## Backup e ripristino

[state-include.conf](../../imageroot/etc/state-include.conf) elenca `state/secrets` (gli hash delle
password), `state/ssh_authorized_keys`, e i volumi `ssh-hostkeys`, `qbittorrent-config` e
`downloads`.

`module-dump-state` viene eseguito prima di ogni backup. Scrive `etc/state-exclude.conf`, che
esclude `volumes/downloads` a meno che `BACKUP_DOWNLOADS` sia attivo. `volumes/downloads/temp` è
sempre escluso.

`restore-module` ricopia le impostazioni di host, nome utente, Let's Encrypt, email e backup,
poi esegue `configure-module` con `lets_encrypt` disattivato. L'istanza ripristinata usa le
porte assegnate dal core. `clone-module` esegue `configure-module` allo stesso modo.

`configure-module/01validate` confronta l'host con `TRAEFIK_HOST` prima di interrogare Traefik.
Un ripristino o una clonazione mantiene l'host dell'origine mentre l'origine detiene ancora la
sua route.

## Azioni

| Azione | Scopo |
| --- | --- |
| `create-module` | prime impostazioni: email e backup dei download disattivati |
| `configure-module` | valida, scrive le impostazioni, gli hash delle password e le chiavi, apre il firewall, imposta le due route Traefik, riavvia |
| `get-configuration` | impostazioni con le porte e le chiavi, mai la password |
| `restore-module` | ricopia le impostazioni, poi `configure-module` |
| `clone-module` | `configure-module` con le impostazioni dell'origine |
| `destroy-module` | chiude le porte nel firewall |

L'evento `smarthost-changed` scrive il nuovo smarthost e riavvia `qbittorrent-app`.

Tutti i campi di configurazione si trovano in
[configure-module/validate-input.json](../../imageroot/actions/configure-module/validate-input.json).
