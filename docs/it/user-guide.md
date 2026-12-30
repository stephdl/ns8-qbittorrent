# Guida utente

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · **Italiano** · [Deutsch](../de/user-guide.md)

Questa guida è per chi scarica con qBittorrent. L'amministratore fornisce l'indirizzo, per
esempio `https://torrent.example.org/`, il nome utente e la password.

## Accedere

Aprire l'indirizzo e accedere con il nome utente e la password. Lo stesso account apre la WebUI
e la pagina dei file.

## Aggiungere un torrent

Nella WebUI, fare clic su **Aggiungi collegamento torrent** per incollare un link magnet o un
link a un file `.torrent`, oppure su **Aggiungi file torrent** per caricarne uno. Il download
parte da solo. I file incompleti restano nella cartella `temp` finché non sono completi. Non
toccare quella cartella nella pagina dei file: eliminare qualcosa al suo interno interrompe i
download in corso.

Se l'amministratore ha attivato l'opzione, arriva un'email alla fine di un download.

## Prendere i file

Aprire `https://torrent.example.org/files/`, oppure il pulsante **Apri i file** nella pagina
Stato del modulo. Il browser chiede il nome utente e la password. Non serve accedere prima alla
WebUI, quindi si può salvare nei segnalibri la pagina o una cartella.

Da un terminale, passare l'account a `curl` o `wget`:

```sh
curl -u myuser -O https://torrent.example.org/files/movies/film.mkv
```

La pagina elenca i file e le cartelle completati:

- Fare clic su un file per scaricarlo.
- Scaricare un'intera cartella come zip con la sua icona di download.
- Eliminare un file o una cartella con la sua icona del cestino. L'operazione non può essere
  annullata.
- Cercare con la casella in alto.
- Disconnettersi con il pulsante in alto a destra.

Per condividere un file con una persona senza account, aprire il suo indirizzo con `?tokengen`
alla fine, come `https://torrent.example.org/files/movies/film.mkv?tokengen`. La pagina mostra
un token. Inviare l'indirizzo con `?token=` e quel token alla fine. Il link apre solo quel file,
per tre giorni. Il cambio del nome utente o della password annulla tutti i link.

Da questa pagina non si possono caricare né rinominare file.

## Recuperare i file da un server

L'amministratore può consentire a un server di recuperare i file con rsync. Inviare la chiave
pubblica SSH di quel server, il file `.pub`, mai quella privata. L'amministratore restituisce il
comando da eseguire, come:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

Funziona solo la lettura. Eliminare i file dalla pagina dei file o dalla WebUI.

## Disconnettersi

La WebUI e la pagina dei file mantengono ciascuna il proprio accesso. Disconnettersi dalla WebUI
con il suo menu, e dalla pagina dei file con il pulsante in alto a destra. Il browser potrebbe
ricordare ancora la password della pagina dei file: chiudere il browser per dimenticarla.
