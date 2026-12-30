# Guide de l'utilisateur

[English](../user-guide.md) · **Français** · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Ce guide s'adresse à la personne qui télécharge avec qBittorrent. Votre administrateur vous donne
l'adresse, par exemple `https://torrent.example.org/`, le nom d'utilisateur et le mot de passe.

## Se connecter

Ouvrez l'adresse et connectez-vous avec le nom d'utilisateur et le mot de passe. Le même compte
ouvre l'interface web et la page des fichiers.

## Ajouter un torrent

Dans l'interface web, cliquez sur **Ajouter un lien torrent** pour coller un lien magnet ou un
lien vers un fichier `.torrent`, ou sur **Ajouter un fichier torrent** pour en envoyer un. Le
téléchargement démarre tout seul. Les fichiers inachevés restent dans le dossier `temp` jusqu'à
ce qu'ils soient complets. Ne touchez pas à ce dossier sur la page des fichiers : y supprimer
des éléments casse les téléchargements en cours.

Quand votre administrateur a activé cette option, vous recevez un mail à la fin d'un
téléchargement.

## Récupérer les fichiers

Ouvrez `https://torrent.example.org/files/`, ou utilisez le bouton **Ouvrir les fichiers** de la
page État du module. Le navigateur demande le nom d'utilisateur et le mot de passe. Vous n'avez
pas besoin de vous connecter d'abord à l'interface web. Vous pouvez donc ajouter la page ou un
dossier à vos favoris.

Depuis un terminal, passez le compte à `curl` ou `wget` :

```sh
curl -u myuser -O https://torrent.example.org/files/movies/film.mkv
```

La page liste les fichiers et les dossiers terminés :

- Cliquez sur un fichier pour le télécharger.
- Téléchargez un dossier entier en zip avec son icône de téléchargement.
- Supprimez un fichier ou un dossier avec son icône de corbeille. Cette action est irréversible.
- Recherchez avec le champ en haut de la page.
- Déconnectez-vous avec le bouton en haut à droite.

Pour partager un fichier avec une personne qui n'a pas de compte, ouvrez son adresse avec
`?tokengen` à la fin, par exemple `https://torrent.example.org/files/movies/film.mkv?tokengen`.
La page affiche un jeton. Envoyez l'adresse avec `?token=` et ce jeton à la fin. Le lien ouvre
uniquement ce fichier, pendant trois jours. Un changement de nom d'utilisateur ou de mot de passe
met fin à tous les liens.

Vous ne pouvez ni envoyer ni renommer des fichiers depuis cette page.

## Récupérer les fichiers depuis un serveur

Votre administrateur peut autoriser un serveur à récupérer les fichiers avec rsync. Envoyez-lui
la clé publique SSH de ce serveur, le fichier `.pub`, jamais la clé privée. L'administrateur vous
donne en retour la commande à exécuter, par exemple :

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

Seule la lecture fonctionne. Supprimez les fichiers depuis la page des fichiers ou l'interface
web.

## Se déconnecter

L'interface web et la page des fichiers gardent chacune leur propre connexion. Déconnectez-vous
de l'interface web avec son menu, et de la page des fichiers avec le bouton en haut à droite. Le
navigateur peut encore se souvenir du mot de passe de la page des fichiers : fermez le navigateur
pour qu'il l'oublie.
