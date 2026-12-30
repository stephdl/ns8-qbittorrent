# Guide de l'administrateur

[English](../admin-guide.md) · **Français** · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Ce guide s'adresse à l'administrateur NS8 qui exploite le module. La personne qui télécharge a
son propre [guide de l'utilisateur](user-guide.md). Le fonctionnement interne du module est
décrit dans [architecture](architecture.md).

Les exemples utilisent l'instance `qbittorrent1`.

## Installation

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

La sortie de la commande renvoie le nom de l'instance, par exemple `qbittorrent1`.

Le core attribue à l'instance quatre ports TCP. Plusieurs instances peuvent fonctionner sur un
même nœud, chacune avec son propre nom d'hôte et ses propres ports.

## Pages du module

**État** affiche les services, les images et les volumes. Deux cartes ouvrent l'interface web de
qBittorrent et la page des fichiers. La carte **Réseau** affiche les ports à rediriger sur votre
routeur.

**Paramètres** contient le nom d'hôte, Let's Encrypt, le compte, les notifications par mail et la
sauvegarde des téléchargements.

**Rsync** contient les clés SSH autorisées à récupérer les téléchargements, et la commande à
exécuter.

## Paramètres

Remplissez la page **Paramètres**, ou, en ligne de commande, envoyez au minimum `host` et
`admin_username`, ainsi que `admin_password` la première fois :

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

### Champs

- `host` : nom d'hôte de l'interface web, comme `torrent.example.org`. Obligatoire. La page des
  fichiers se trouve sous `/files/` du même hôte.
- `lets_encrypt` : demander un certificat Let's Encrypt (true/false). Le nom d'hôte doit pointer
  vers le nœud.
- `admin_username` : nom d'utilisateur de l'interface web, de la page des fichiers et de rsync.
  Obligatoire. De 3 à 32 lettres, chiffres, points, tirets ou tirets bas, en commençant par une
  lettre ou un chiffre. Les noms utilisés par l'image rsync, comme `root` ou `sshd`, sont
  refusés. Il peut être changé plus tard : le prochain redémarrage l'applique, et les clients
  rsync doivent utiliser le nouveau nom.
- `admin_password` : mot de passe du même compte. Obligatoire la première fois. Une valeur vide
  conserve le mot de passe actuel. Au moins 12 caractères, avec une lettre majuscule, une lettre minuscule,
  un chiffre et un symbole. Le module ne stocke que ses empreintes : PBKDF2 pour qBittorrent,
  SHA-512 crypt pour dufs.
- `ssh_authorized_keys` : clés publiques SSH autorisées à utiliser rsync, une par ligne.
  Omettez ce champ pour conserver les clés actuelles. Envoyez `""` pour les supprimer toutes.
  Les lignes qui commencent par `#` sont ignorées. Une clé avec des options, comme `command=`,
  est refusée.
- `mail_notify` : envoyer un mail à la fin d'un téléchargement (true/false). Nécessite
  `mail_to`.
- `mail_to` : destinataire du mail.
- `mail_from` : expéditeur. Vide signifie `noreply@<host>`.
- `backup_downloads` : inclure les téléchargements dans la sauvegarde du cluster (true/false).
  Désactivé par défaut.

Relisez les paramètres, avec les ports :

```sh
api-cli run module/qbittorrent1/get-configuration
```

### Réseau

Le core attribue ses ports à l'instance à l'installation, et ils ne peuvent pas être modifiés.
Consultez-les dans la carte **Réseau** de la page État ou avec `get-configuration`. Deux d'entre
eux sont ouverts dans le pare-feu du nœud :

- le port torrent, en TCP et UDP. Redirigez-le sur votre routeur, sinon les pairs ne peuvent pas
  vous joindre et les téléchargements restent lents ;
- le port SSH, en TCP, pour rsync. Redirigez-le uniquement si un serveur situé hors de votre
  réseau récupère les téléchargements.

L'interface web et la page des fichiers passent par Traefik sur le port 443, sous le nom d'hôte.

## Récupérer les téléchargements avec rsync

1. Sur le serveur qui récupère les fichiers, créez une clé s'il n'en a pas :
   `ssh-keygen -t ed25519`.
2. Collez sa clé publique, le fichier `.pub`, dans la page **Rsync**, puis enregistrez.
3. Exécutez sur ce serveur la commande affichée sur cette page. Le bouton de copie la reprend en
   entier :

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

L'utilisateur SSH est le nom d'utilisateur des paramètres. Le chemin part du volume des
téléchargements : `/` désigne tout, `/movies/` un seul dossier. Une seconde exécution ne copie
que ce qui a changé. Placez la commande dans une tâche cron ou une minuterie systemd pour
récupérer les fichiers à intervalles réguliers.

Une clé permet uniquement de lire avec rsync. Elle n'obtient aucun shell ni redirection de port,
et ne peut ni écrire ni supprimer. Pour couper l'accès d'un serveur, retirez sa clé et
enregistrez.

Les clés d'hôte SSH restent les mêmes après les redémarrages, les mises à jour et les
restaurations. Le serveur continue donc de faire confiance à l'instance.

## Notifications par mail

Activez **Mail à la fin d'un téléchargement** et renseignez le destinataire. qBittorrent envoie
lui-même le mail, par le smarthost du cluster. Configurez d'abord le smarthost dans les
paramètres du cluster.

Quand le smarthost change, le module écrit les nouveaux paramètres et redémarre qBittorrent.
Sans smarthost, la notification reste désactivée.

## Sauvegarde, restauration, clonage et déplacement

La sauvegarde du cluster contient les paramètres, l'empreinte du mot de passe, les clés SSH et
les clés d'hôte, ainsi que la configuration de qBittorrent avec sa liste de torrents.

Par défaut, les téléchargements sont exclus, car ils peuvent être volumineux et peuvent être
téléchargés à nouveau. Activez **Sauvegarder les fichiers téléchargés** pour les conserver. Le
dossier `temp` des téléchargements inachevés n'est jamais sauvegardé.

### Restauration

Une instance restaurée ou clonée n'a pas de route web tant que vous n'avez pas enregistré les
paramètres avec son nom d'hôte. D'ici là, la page Rsync refuse d'enregistrer. L'instance ne peut
donc pas prendre la route de la source.

La restauration rend les paramètres, le mot de passe et les clés SSH. L'instance reçoit de
nouveaux ports du core : relevez-les sur la carte **Réseau** de la page État, puis mettez à jour
votre routeur et la commande rsync de vos serveurs.

Sans les téléchargements dans la sauvegarde, la liste des torrents revient sans aucun fichier.
Dans l'interface web, sélectionnez les torrents et lancez **Forcer une revérification** : ils se
téléchargent à nouveau.

Let's Encrypt est désactivé après une restauration, car le nom d'hôte ne pointe peut-être pas
encore vers le nouveau nœud. Faites pointer le nom DNS vers le nœud, puis activez-le à nouveau.

### Clonage et déplacement

Un clonage copie aussi les téléchargements. Le clone reçoit de nouveaux ports du core. Redirigez donc
les nouveaux ports torrent et SSH sur votre routeur. Let's Encrypt est désactivé, comme après
une restauration.

## Désinstallation

```sh
remove-module --no-preserve qbittorrent1
```

Le module ferme ses ports dans le pare-feu.

## Dépannage

**La page des fichiers redemande sans cesse le mot de passe.** Elle attend le compte des
paramètres, le même que l'interface web. Après un changement de nom d'utilisateur ou de mot de
passe, le navigateur peut conserver l'ancien : fermez l'onglet, ou ouvrez la page dans une
fenêtre privée.

**La connexion échoue.** Vérifiez que vous ouvrez le nom d'hôte défini dans les paramètres.
L'interface web refuse un autre nom. Quand deux instances partagent un nom d'hôte sur deux nœuds,
le navigateur peut atteindre la mauvaise.

**Les pairs ne se connectent pas.** Redirigez le port torrent sur le routeur, en TCP et UDP.

**rsync affiche `Permission denied (publickey)`.** La clé n'est pas dans la page Rsync, ou le
serveur utilise une autre clé. Indiquez la bonne avec `ssh -i`.

**rsync affiche `rrsync error`.** La commande demande autre chose qu'une lecture avec rsync,
comme un shell ou une écriture. Seule la lecture fonctionne.

**Aucun mail n'arrive.** Vérifiez le smarthost du cluster et le destinataire. Les journaux de
qBittorrent sont dans le journal du module :

```sh
runagent -m qbittorrent1 journalctl --user -u qbittorrent-app.service
```
