# ns8-qbittorrent

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · **Italiano** · [Deutsch](README.de.md)

Un client [qBittorrent](https://www.qbittorrent.org) per
[NethServer 8](https://github.com/NethServer/ns8-core). Si aggiungono i torrent nella WebUI di
qBittorrent, poi si prendono i file completati da una pagina web oppure si scaricano da un altro
server con rsync. qBittorrent può inviare un'email tramite lo smarthost del cluster quando un
download termina.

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

Un solo account, con un nome utente scelto all'installazione, apre la WebUI e la pagina dei file
in `/files/`. La pagina dei file lo richiede con l'autenticazione HTTP Basic, quindi un link
diretto o `curl -u` funziona senza la WebUI. Elenca, scarica, comprime in zip ed elimina, ma non
può caricare né rinominare. Un link di condivisione, creato con `?tokengen`, apre un file senza
l'account per tre giorni. Un server recupera i download con rsync su SSH, in sola lettura, con
una chiave incollata nella pagina Rsync.

## Documentazione

- [Guida per l'amministratore](docs/it/admin-guide.md): installazione, impostazioni, rsync, email,
  backup e ripristino, risoluzione dei problemi.
- [Guida utente](docs/it/user-guide.md): per chi scarica. Accedere, aggiungere torrent, prendere i
  file.
- [Architettura](docs/it/architecture.md): container, porte, accesso alla pagina dei file, rsync,
  backup e azioni.

## Avvio rapido

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

L'output del comando restituisce il nome dell'istanza, per esempio `qbittorrent1`. Compilare poi
la pagina Impostazioni, oppure:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

Let's Encrypt richiede per `host` un nome di dominio pubblico valido, che punti al nodo.
Impostare `lets_encrypt` a `true` solo in questo caso, altrimenti la richiesta del certificato
fallisce.

Aprire `https://torrent.example.org/` e accedere con il nome utente e la password scelti.
Inoltrare sul router la porta torrent mostrata nella scheda Rete di Stato, altrimenti i peer non
possono raggiungere l'istanza.

Per impostazione predefinita i download sono esclusi dal backup del cluster. Attivare **Includi
i file scaricati nel backup** in Impostazioni per conservarli. Vedere la guida per
l'amministratore.

## Limiti noti

- Un solo account. Chiunque abbia la password vede ed elimina ogni download.
- La pagina dei file non rallenta i tentativi con password errate. La WebUI blocca un indirizzo
  dopo alcuni errori, la pagina dei file no.
- La pagina dei file non permette di selezionare più file. Scaricare una cartella come zip,
  oppure usare rsync.
- La porta SSH per rsync è aperta a tutta Internet. Entrano solo le chiavi elencate, ma la porta
  compare nelle scansioni.
- Let's Encrypt viene disattivato dopo un ripristino o una clonazione. Riattivarlo in
  Impostazioni.

## Test

I test unitari della libreria Python del modulo vengono eseguiti in container, con il solo
podman:

```sh
tests/unit/run.sh
```

Vengono eseguiti su Python 3.11 e 3.13, le versioni del core NS8, e coprono i controlli che
proteggono l'accesso ai file: chiavi SSH, account della pagina dei file, elenco di esclusione
del backup e nome utente. La CI li esegue prima della build dell'immagine.

I test Robot Framework in [tests/](tests/) vengono eseguiti su un nodo NS8, un file per
argomento, in uno di due scenari:

- `install` installa l'immagine da testare su un nodo pulito.
- `update` installa la release stabile del forge stephdl, poi `15_update` la porta all'immagine
  da testare con `update-module`. Verifica che le impostazioni, l'account, i download, l'elenco
  dei torrent e la chiave host SSH di rsync sopravvivano all'aggiornamento.

Poi entrambi gli scenari eseguono gli stessi controlli: la validazione di nome utente, password
e chiave (solo install), il firewall, il proprietario del volume dei download, l'accesso alla
WebUI, la pagina dei file con e senza account, i link di condivisione, un cambio di nome utente
sui tre accessi, rsync con una chiave generata, e che una chiave non ottenga una shell, non
possa scrivere e non possa uscire dai download.

La suite di backup esegue due backup sul repository locale del nodo 1 e ripristina ciascuno sul
posto: uno con i download, uno senza, che è il comportamento predefinito. Dopo ogni ripristino
verifica le impostazioni, l'account, entrambe le route, le nuove porte, l'elenco dei torrent e
la chiave host SSH. Nel backup con i download, i file tornano senza le parti incomplete di
`temp`. In quello senza, i download restano esclusi. Poi il modulo viene rimosso.

La CI esegue `install` e `update` su Rocky Linux 9 e Debian 13, alternando gli abbinamenti. Per
eseguire un solo scenario a mano, passare `-v SCENARIO:update` a Robot.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest
```

## Traduzioni

L'interfaccia è tradotta in inglese, francese, italiano, tedesco, spagnolo, portoghese,
portoghese brasiliano e basco, in `ui/public/i18n/<lang>/translation.json`. Questo README e le
pagine di `docs/` sono tradotti in francese, spagnolo, italiano e tedesco, in `README.<lang>.md`
e `docs/<lang>/`.
