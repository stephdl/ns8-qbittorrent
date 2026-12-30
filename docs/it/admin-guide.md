# Guida per l'amministratore

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · **Italiano** · [Deutsch](../de/admin-guide.md)

Questa guida è per l'amministratore NS8 che gestisce il modulo. Chi scarica ha la propria
[guida utente](user-guide.md). Il funzionamento interno del modulo è descritto in
[architettura](architecture.md).

Gli esempi usano l'istanza `qbittorrent1`.

## Installazione

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

L'output del comando restituisce il nome dell'istanza, per esempio `qbittorrent1`.

Il core assegna all'istanza quattro porte TCP. Su un nodo possono essere in esecuzione più
istanze, ciascuna con il proprio nome host e le proprie porte.

## Pagine del modulo

**Stato** mostra i servizi, le immagini e i volumi. Due schede aprono la WebUI di qBittorrent e
la pagina dei file. La scheda **Rete** mostra le porte da inoltrare sul router.

**Impostazioni** contiene il nome host, Let's Encrypt, l'account, le notifiche email e il backup
dei download.

**Rsync** contiene le chiavi SSH autorizzate a recuperare i download, e il comando da eseguire.

## Impostazioni

Compilare **Impostazioni**, oppure dalla riga di comando inviare almeno `host` e
`admin_username`, e `admin_password` la prima volta:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

### Campi

- `host`: nome host della WebUI, come `torrent.example.org`. Obbligatorio. La pagina dei file si
  trova in `/files/` sullo stesso host.
- `lets_encrypt`: richiede un certificato Let's Encrypt (true/false). L'host deve puntare al
  nodo.
- `admin_username`: nome utente della WebUI, della pagina dei file e di rsync. Obbligatorio. Da
  3 a 32 lettere, cifre, punti, trattini o trattini bassi, iniziando con una lettera o una
  cifra. I nomi dell'immagine rsync, come `root` o `sshd`, sono rifiutati. Può essere cambiato
  in seguito: il riavvio successivo lo applica, e i client rsync devono usare il nuovo nome.
- `admin_password`: password dello stesso account. Obbligatoria la prima volta, vuota mantiene
  quella attuale. Almeno 12 caratteri, con una lettera maiuscola, una minuscola, una cifra e un
  simbolo. Il modulo ne salva solo gli hash: PBKDF2 per qBittorrent, SHA-512 crypt per dufs.
- `ssh_authorized_keys`: chiavi pubbliche SSH autorizzate a usare rsync, una per riga.
  Ometterlo per mantenere le chiavi attuali, inviare `""` per rimuoverle tutte. Le righe che
  iniziano con `#` vengono ignorate. Una chiave con opzioni, come `command=`, è rifiutata.
- `mail_notify`: invia un'email quando un download termina (true/false). Richiede `mail_to`.
- `mail_to`: destinatario dell'email.
- `mail_from`: mittente. Vuoto significa `noreply@<host>`.
- `backup_downloads`: include i download nel backup del cluster (true/false). Disattivato per
  impostazione predefinita.

Rileggere le impostazioni, con le porte:

```sh
api-cli run module/qbittorrent1/get-configuration
```

### Rete

Il core assegna all'istanza le sue porte all'installazione, e non possono essere cambiate.
Leggerle nella scheda **Rete** di Stato oppure in `get-configuration`. Due di esse sono aperte
nel firewall del nodo:

- la porta torrent, in TCP e UDP. Inoltrarla sul router, altrimenti i peer non possono
  raggiungere l'istanza e i download restano lenti;
- la porta SSH, in TCP, per rsync. Inoltrarla solo se un server esterno alla propria rete
  recupera i download.

La WebUI e la pagina dei file passano da Traefik sulla porta 443, sotto il nome host.

## Recuperare i download con rsync

1. Sul server che recupera i file, creare una chiave se non ne ha: `ssh-keygen -t ed25519`.
2. Incollare la sua chiave pubblica, il file `.pub`, nella pagina **Rsync**, e salvare.
3. Eseguire su quel server il comando mostrato nella pagina. Il pulsante di copia lo prende per
   intero:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

L'utente SSH è il nome utente di Impostazioni. Il percorso parte dal volume dei download: `/` è
tutto, `/movies/` una sola cartella. Una seconda esecuzione copia solo ciò che è cambiato.
Inserire il comando in un cron job o in un timer systemd per recuperare i file a orari
programmati.

Una chiave può solo leggere con rsync. Non ottiene una shell né il port forwarding, e non può
scrivere né eliminare. Per togliere l'accesso a un server, rimuovere la sua chiave e salvare.

Le chiavi host SSH restano le stesse dopo riavvii, aggiornamenti e ripristini, quindi il server
continua a fidarsi dell'istanza.

## Notifiche email

Attivare **Email alla fine di un download** e inserire il destinatario. qBittorrent invia
l'email da sé, tramite lo smarthost del cluster. Configurare prima lo smarthost nelle
impostazioni del cluster.

Quando lo smarthost cambia, il modulo scrive le nuove impostazioni e riavvia qBittorrent. Senza
smarthost, la notifica resta disattivata.

## Backup, ripristino, clonazione e spostamento

Il backup del cluster contiene le impostazioni, l'hash della password, le chiavi SSH e le chiavi
host, e la configurazione di qBittorrent con il suo elenco dei torrent.

Per impostazione predefinita i download sono esclusi, perché possono essere grandi e si possono
scaricare di nuovo. Attivare **Includi i file scaricati nel backup** per conservarli. La
cartella `temp` dei download incompleti non viene mai salvata.

### Ripristino

Un'istanza ripristinata o clonata non ha alcuna route web finché non si salvano le Impostazioni
con il suo nome host. Fino ad allora la pagina Rsync rifiuta di salvare, così l'istanza non può
prendere la route dell'origine.

Il ripristino restituisce le impostazioni, la password e le chiavi SSH. L'istanza riceve nuove
porte dal core: controllarle nella scheda **Rete** di Stato, e aggiornare il router e il comando
rsync dei propri server.

Senza i download nel backup, l'elenco dei torrent torna senza file. Nella WebUI, selezionare i
torrent ed eseguire **Forza ricontrollo**: vengono scaricati di nuovo.

Let's Encrypt è disattivato dopo un ripristino, perché l'host potrebbe non puntare ancora al
nuovo nodo. Puntare il nome DNS al nodo, poi riattivarlo.

### Clonazione e spostamento

Una clonazione copia anche i download. Il clone riceve nuove porte dal core, quindi inoltrare
sul router le nuove porte torrent e SSH. Let's Encrypt è disattivato, come dopo un ripristino.

## Disinstallazione

```sh
remove-module --no-preserve qbittorrent1
```

Il modulo chiude le proprie porte nel firewall.

## Risoluzione dei problemi

**La pagina dei file continua a chiedere la password.** Usa l'account di Impostazioni, lo stesso
della WebUI. Dopo un cambio di nome utente o password, il browser può conservare quelli vecchi:
chiudere la scheda, oppure aprire la pagina in una finestra privata.

**L'accesso fallisce.** Verificare di aprire il nome host impostato in Impostazioni. La WebUI
rifiuta un nome diverso. Quando due istanze condividono un nome host su due nodi, il browser può
raggiungere quella sbagliata.

**I peer non si connettono.** Inoltrare la porta torrent sul router, in TCP e UDP.

**rsync risponde `Permission denied (publickey)`.** La chiave non è nella pagina Rsync, oppure
il server usa un'altra chiave. Passare quella giusta con `ssh -i`.

**rsync risponde `rrsync error`.** Il comando chiede qualcosa di diverso da una lettura con
rsync, come una shell o una scrittura. Funziona solo la lettura.

**Non arriva nessuna email.** Controllare lo smarthost del cluster e il destinatario. I log di
qBittorrent si trovano nel journal del modulo:

```sh
runagent -m qbittorrent1 journalctl --user -u qbittorrent-app.service
```
