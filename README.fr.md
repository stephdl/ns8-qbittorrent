# ns8-qbittorrent

[English](README.md) · **Français** · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un client [qBittorrent](https://www.qbittorrent.org) pour [NethServer 8](https://github.com/NethServer/ns8-core).
Ajoutez des torrents dans l'interface web de qBittorrent, puis récupérez les fichiers terminés
depuis une page web ou depuis un autre serveur avec rsync. qBittorrent peut envoyer un mail par
le smarthost du cluster à la fin d'un téléchargement.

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

Un seul compte, avec un nom d'utilisateur choisi à l'installation, ouvre l'interface web et la
page des fichiers sous `/files/`. La page des fichiers le demande par authentification HTTP
Basic. Un lien direct ou `curl -u` fonctionne donc sans l'interface web. Elle permet de lister,
de télécharger, de compresser en zip et de supprimer, mais pas d'envoyer ni de renommer des
fichiers. Un lien de partage, créé avec `?tokengen`, ouvre un seul fichier sans le compte
pendant trois jours. Un serveur récupère les téléchargements avec rsync sur SSH, en lecture
seule, avec une clé collée dans la page Rsync.

## Documentation

- [Guide de l'administrateur](docs/fr/admin-guide.md) : installation, paramètres, rsync, mail,
  sauvegarde et restauration, dépannage.
- [Guide de l'utilisateur](docs/fr/user-guide.md) : pour la personne qui télécharge. Se connecter,
  ajouter des torrents, récupérer les fichiers.
- [Architecture](docs/fr/architecture.md) : conteneurs, ports, connexion à la page des fichiers,
  rsync, sauvegarde et actions.

## Démarrage rapide

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

La sortie de la commande renvoie le nom de l'instance, par exemple `qbittorrent1`. Remplissez
ensuite la page Paramètres, ou exécutez :

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

Let's Encrypt exige pour `host` un nom de domaine public valide, qui pointe vers le nœud. Ne
mettez `lets_encrypt` à `true` que dans ce cas, sinon la demande de certificat échoue.

Ouvrez `https://torrent.example.org/` et connectez-vous avec le nom d'utilisateur et le mot de
passe que vous avez choisis. Redirigez sur votre routeur le port torrent affiché sur la carte
Réseau de la page État, sinon les pairs ne peuvent pas vous joindre.

Par défaut, les téléchargements sont exclus de la sauvegarde du cluster. Activez **Sauvegarder
les fichiers téléchargés** dans les paramètres pour les conserver. Voir le guide de
l'administrateur.

## Limites connues

- Un seul compte. Toute personne qui a le mot de passe voit et supprime tous les
  téléchargements.
- La page des fichiers ne ralentit pas les essais de mots de passe erronés. L'interface web
  bannit une adresse après quelques échecs, pas la page des fichiers.
- La page des fichiers ne permet pas de sélectionner plusieurs fichiers. Téléchargez un dossier
  en zip, ou utilisez rsync.
- Le port SSH pour rsync est ouvert à tout Internet. Seules les clés listées permettent
  d'entrer, mais le port apparaît dans les balayages de ports.
- Let's Encrypt est désactivé après une restauration ou un clonage. Activez-le à nouveau dans
  les paramètres.

## Tests

Les tests unitaires de la bibliothèque Python du module s'exécutent dans des conteneurs, avec
seulement podman :

```sh
tests/unit/run.sh
```

Ils s'exécutent sur Python 3.11 et 3.13, les versions du core NS8, et couvrent les contrôles qui
protègent l'accès aux fichiers : les clés SSH, le compte de la page des fichiers, la liste
d'exclusion de la sauvegarde et le nom d'utilisateur. La CI les exécute avant la construction de
l'image.

Les tests Robot Framework dans [tests/](tests/) s'exécutent sur un nœud NS8, un fichier par
sujet, dans l'un de ces deux scénarios :

- `install` installe l'image à tester sur un nœud vierge.
- `update` installe la version stable de la forge stephdl, puis `15_update` la fait passer à
  l'image à tester avec `update-module`. Il vérifie que les paramètres, le compte, les
  téléchargements, la liste des torrents et la clé d'hôte SSH de rsync survivent à la mise à
  jour.

Ensuite, les deux scénarios exécutent les mêmes vérifications : la validation du nom
d'utilisateur, du mot de passe et des clés (installation uniquement), le pare-feu, le
propriétaire du volume des téléchargements, la connexion à l'interface web, la page des fichiers
avec et sans le compte, les liens de partage, un changement de nom d'utilisateur sur les trois
connexions, rsync avec une clé générée, et le fait qu'une clé n'obtient aucun shell, ne peut pas
écrire et ne peut pas sortir des téléchargements.

La suite de sauvegarde exécute deux sauvegardes vers le dépôt local du nœud 1 et restaure chacune
sur place : une avec les téléchargements, une sans, le cas par défaut. Après chaque restauration,
elle vérifie les paramètres, le compte, les deux routes, les nouveaux ports, la liste des
torrents et la clé d'hôte SSH. Avec les téléchargements, ceux-ci reviennent sans les fichiers
inachevés de `temp`. Sans eux, ils restent absents. Le module est ensuite supprimé.

La CI exécute `install` et `update` sur Rocky Linux 9 et Debian 13, en alternant les paires. Pour
exécuter un scénario à la main, passez `-v SCENARIO:update` à Robot.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest
```

## Traductions

L'interface est traduite en anglais, français, italien, allemand, espagnol, portugais, portugais
du Brésil et basque, dans `ui/public/i18n/<lang>/translation.json`. Ce README et les pages de
`docs/` sont traduits en français, espagnol, italien et allemand, dans `README.<lang>.md` et
`docs/<lang>/`.
