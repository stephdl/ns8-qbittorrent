# Architecture

[English](../architecture.md) · **Français** · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Le fonctionnement interne de ns8-qbittorrent. Pour l'usage quotidien du module, voir le
[guide de l'administrateur](admin-guide.md).

## Réseau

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

Le core attribue quatre ports TCP via `TCP_PORTS`, dans cet ordre : interface web, page des
fichiers, port torrent, SSH. L'interface web et la page des fichiers écoutent sur `127.0.0.1`,
derrière Traefik. Le port torrent, en TCP et UDP, et le port SSH sont ouverts dans le pare-feu,
dans le service qui porte le nom de l'instance.

Le module ne stocke jamais ces ports dans son environnement : ils appartiennent au core, qui en
attribue de nouveaux à la restauration et au clonage. Chaque action découpe `TCP_PORTS` avec
`qm.ports()`. À chaque démarrage du pod, `write-ports-env` les écrit dans le fichier d'exécution
`%t/qbittorrent-ports.env`, que les unités lisent. Le port torrent ne peut pas être modifié : un
port choisi à la main ne serait pas réservé auprès du core, qui pourrait ensuite l'attribuer à
un autre module.

Le pod utilise le réseau par défaut de Podman rootless, pasta. Un smarthost situé sur le nœud,
comme le module de messagerie local, est joint par le nom `cluster-localnode`. Le core le résout
vers l'adresse IP VPN du nœud dans `/etc/hosts`, et Podman copie ce fichier dans le pod.

## Composants

| Conteneur | Image | Rôle |
| --- | --- | --- |
| `qbittorrent-app` | `qbittorrentofficial/qbittorrent-nox` | interface web et moteur torrent, s'exécute avec l'uid 1000 |
| `dufs-app` | `sigoden/dufs` | page des fichiers : liste, téléchargement, zip, recherche, suppression |
| `rsync-app` | `qbittorrent-rsync`, construite dans ce dépôt | OpenSSH et `rrsync -ro` |

### Unités systemd

`qbittorrent.service` crée le pod et démarre les trois unités `*-app.service`. Avant le démarrage
du pod, il écrit le fichier des ports, crée le volume `downloads` et donne son dossier racine à
l'uid 1000, avec un dossier `temp` à l'intérieur. Podman donne à un volume vide le propriétaire
du point de montage à chaque montage, ici root. Le dossier ne doit donc pas rester vide.

`qbittorrent-app.service` exécute `qbittorrent-apply-config` avant de démarrer. qBittorrent
réécrit tout son fichier de configuration à l'arrêt. Le module écrit donc ses paramètres
uniquement quand qBittorrent est arrêté.

## Le compte

Un seul compte ouvre l'interface web et la page des fichiers. `configure-module` enregistre son
nom dans `ADMIN_USERNAME` et deux empreintes de son mot de passe dans
`state/secrets/webui.env` :

- `WEBUI_PASSWORD_PBKDF2`, PBKDF2-HMAC-SHA512, que `qbittorrent-apply-config` écrit dans
  `qBittorrent.conf` avec le nom d'utilisateur ;
- `FILES_PASSWORD_SHA512`, SHA-512 crypt, la seule empreinte acceptée par dufs. Le Python du
  core n'a pas de module crypt. Le module appelle donc la libxcrypt du nœud via ctypes.

Le mot de passe en clair n'est jamais écrit. Un nouveau nom ou mot de passe prend effet au
redémarrage suivant, que `configure-module` effectue.

## La page des fichiers

Avant le démarrage de dufs, `write-dufs-env` écrit `DUFS_AUTH=<user>:<hash>@/:rw` dans le fichier
d'exécution `%t/dufs-auth.env`, en mode 0600, que l'unité passe avec `--env-file`. Sans
empreinte, il échoue. dufs ne démarre donc jamais ouvert à tous. dufs demande ensuite le compte
par authentification HTTP Basic, à chaque requête. Un mot de passe sous forme d'empreinte
désactive l'authentification Digest.

dufs s'exécute avec `--allow-delete --allow-archive --allow-search`. `rw` donne donc uniquement
la suppression. L'envoi, le renommage et la création de dossiers restent désactivés.

`?tokengen` sur un fichier renvoie un jeton signé avec une clé dérivée du nom d'utilisateur et de
l'empreinte. `?token=` ouvre ce seul fichier, uniquement avec `GET`, pendant trois jours. Un
nouveau nom d'utilisateur ou mot de passe change la clé et met fin à tous les jetons.

## rsync

`rsync-app` exécute `sshd` sur le port SSH, dans sa propre image construite à partir de
[rsync/Containerfile](../../rsync/Containerfile) :

- un seul compte, uid 1000, sans mot de passe, nommé d'après `ADMIN_USERNAME`. L'image le livre
  sous le nom `admin`. Le point d'entrée le renomme dans `/etc/passwd`, `/etc/shadow` et
  `/etc/group`, l'écrit dans `AllowUsers`, puis vérifie les deux avant de démarrer sshd. Le
  fichier des clés autorisées est global. `AllowUsers` suffit donc à limiter les clés à ce
  compte ;
- `PasswordAuthentication no`, `PermitTTY no`, `DisableForwarding yes` ;
- `ForceCommand /usr/bin/rrsync -ro /downloads` : toute commande devient un rsync en lecture
  seule enraciné dans les téléchargements, et `..` est refusé ;
- les téléchargements montés en lecture seule.

Les clés viennent de `state/ssh_authorized_keys`, écrit par `configure-module` et monté en
lecture seule. `configure-module` accepte uniquement des lignes de clé simples, d'un type connu
et dont le contenu correspond à ce type. Aucune clé ne porte donc d'options. Les clés d'hôte sont
dans le volume `ssh-hostkeys`.

## Sauvegarde et restauration

[state-include.conf](../../imageroot/etc/state-include.conf) liste `state/secrets` (les empreintes
des mots de passe), `state/ssh_authorized_keys`, ainsi que les volumes `ssh-hostkeys`,
`qbittorrent-config` et `downloads`.

`module-dump-state` s'exécute avant chaque sauvegarde. Il écrit `etc/state-exclude.conf`, qui
exclut `volumes/downloads` sauf si `BACKUP_DOWNLOADS` est activé. `volumes/downloads/temp` est
toujours exclu.

`restore-module` recopie le nom d'hôte, le nom d'utilisateur, les réglages Let's Encrypt, mail et
sauvegarde, puis exécute `configure-module` avec `lets_encrypt` désactivé. L'instance restaurée
utilise les ports que le core lui a attribués. `clone-module` exécute `configure-module` de la
même façon.

`configure-module/01validate` compare le nom d'hôte avec `TRAEFIK_HOST` avant d'interroger
Traefik. Une restauration ou un clonage conserve le nom d'hôte de la source tant que la source
détient encore sa route.

## Actions

| Action | Rôle |
| --- | --- |
| `create-module` | premiers paramètres : mail et sauvegarde des téléchargements désactivés |
| `configure-module` | valide, écrit les paramètres, les empreintes du mot de passe et les clés, ouvre le pare-feu, définit les deux routes Traefik, redémarre |
| `get-configuration` | paramètres avec les ports et les clés, jamais le mot de passe |
| `restore-module` | recopie les paramètres, puis exécute `configure-module` |
| `clone-module` | `configure-module` avec les paramètres de la source |
| `destroy-module` | ferme les ports dans le pare-feu |

L'événement `smarthost-changed` écrit le nouveau smarthost et redémarre `qbittorrent-app`.

Tous les champs de configuration sont dans
[configure-module/validate-input.json](../../imageroot/actions/configure-module/validate-input.json).
