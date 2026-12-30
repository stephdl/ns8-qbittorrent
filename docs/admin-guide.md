# Admin guide

**English** · [Français](fr/admin-guide.md) · [Español](es/admin-guide.md) · [Italiano](it/admin-guide.md) · [Deutsch](de/admin-guide.md)

This guide is for the NS8 administrator who runs the module. The person who downloads has
its own [user guide](user-guide.md). How the module works inside is in
[architecture](architecture.md).

The examples use the instance `qbittorrent1`.

## Install

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

The output of the command returns the instance name, for example `qbittorrent1`.

The core gives the instance four TCP ports. Several instances can run on one node, each with
its own host name and ports.

## Pages of the module

**Status** shows the services, the images and the volumes. Two cards open the qBittorrent
WebUI and the file page. The **Network** card shows the ports to forward on your router.

**Settings** holds the host name, Let's Encrypt, the account, the mail notifications and the
backup of the downloads.

**Rsync** holds the SSH keys allowed to fetch the downloads, and the command to run.

## Settings

Fill in **Settings**, or from the command line send at least `host` and `admin_username`,
and `admin_password` the first time:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

### Fields

- `host`: host name of the WebUI, like `torrent.example.org`. Required. The file page is
  under `/files/` of the same host.
- `lets_encrypt`: request a Let's Encrypt certificate (true/false). The host must point to
  the node.
- `admin_username`: user name of the WebUI, the file page and rsync. Required. 3 to 32
  letters, digits, dots, dashes or underscores, starting with a letter or a digit. Names of
  the rsync image, like `root` or `sshd`, are refused. It can change later: the next restart
  applies it, and rsync clients must use the new name.
- `admin_password`: password of the same account. Required the first time, empty keeps the
  current one. At least 12 characters, with an uppercase letter, a lowercase letter, a
  digit and a symbol. The module stores only its hashes: PBKDF2 for qBittorrent, SHA-512
  crypt for dufs.
- `ssh_authorized_keys`: public SSH keys allowed to use rsync, one per line. Omit it to keep
  the current keys, send `""` to remove them all. Lines starting with `#` are ignored. A key
  with options, like `command=`, is refused.
- `mail_notify`: send a mail when a download ends (true/false). Needs `mail_to`.
- `mail_to`: recipient of the mail.
- `mail_from`: sender. Empty means `noreply@<host>`.
- `backup_downloads`: put the downloads in the cluster backup (true/false). Off by default.

Read the settings back, with the ports:

```sh
api-cli run module/qbittorrent1/get-configuration
```

### Network

The core gives the instance its ports at install, and they cannot be changed. Read them in
the **Network** card of Status or in `get-configuration`. Two of them are open in the firewall of the node:

- the torrent port, in TCP and UDP. Forward it on your router, or peers cannot reach you and
  the downloads stay slow;
- the SSH port, in TCP, for rsync. Forward it only if a server outside your network fetches
  the downloads.

The WebUI and the file page go through Traefik on port 443, under the host name.

## Fetch the downloads with rsync

1. On the server that fetches, create a key if it has none: `ssh-keygen -t ed25519`.
2. Paste its public key, the `.pub` file, on the **Rsync** page, and save.
3. Run the command shown on that page, on that server. The copy button takes it whole:

```sh
rsync -av -e "ssh -p 20013" myuser@torrent.example.org:/ ./downloads/
```

The SSH user is the user name of Settings. The path starts at the downloads volume: `/` is everything,
`/movies/` one folder. A second run copies only what changed. Put the command in a cron job
or a systemd timer to fetch on a schedule.

A key can only read with rsync. It gets no shell, no port forwarding, and cannot write or
delete. To cut the access of a server, remove its key and save.

The SSH host keys stay the same across restarts, updates and restores, so the server keeps
trusting the instance.

## Mail notifications

Turn on **Mail when a download ends** and fill in the recipient. qBittorrent sends the
mail itself, through the cluster smarthost. Set the smarthost in the cluster settings first.

When the smarthost changes, the module writes the new settings and restarts qBittorrent.
Without a smarthost, the notification stays off.

## Backup, restore, clone and move

The cluster backup holds the settings, the password hash, the SSH keys and host keys, and the
qBittorrent configuration with its torrent list.

The downloads are left out by default, since they can be large and can download again. Turn
on **Back up the downloaded files** to keep them. The `temp` folder of unfinished downloads is
never saved.

### Restore

A restored or cloned instance has no web route until you save Settings with its host name.
Until then the Rsync page refuses to save, so the instance cannot take the route of the
source.

The restore gives back the settings, the password and the SSH keys. The instance gets new
ports from the core: check them on the **Network** card of Status, and update your
router and the rsync command of your servers.

Without the downloads in the backup, the torrent list comes back with no files. In the WebUI,
select the torrents and run **Force recheck**: they download again.

Let's Encrypt is off after a restore, because the host may not point to the new node yet.
Point the DNS name to the node, then turn it on again.

### Clone and move

A clone copies the downloads too. It gets new ports from the core, so forward the new torrent
and SSH ports on your router. Let's Encrypt is off, as after a restore.

## Uninstall

```sh
remove-module --no-preserve qbittorrent1
```

The module closes its ports in the firewall.

## Troubleshooting

**The file page keeps asking for the password.** It takes the account of Settings, the same
as the WebUI. After a change of user name or password, the browser may keep the old one:
close the tab, or open the page in a private window.

**Login fails.** Check that you open the host name set in Settings. The WebUI refuses another
name. When two instances share a host name on two nodes, the browser may reach the wrong one.

**Peers do not connect.** Forward the torrent port on the router, in TCP and UDP.

**rsync says `Permission denied (publickey)`.** The key is not on the Rsync page, or the server uses
another key. Pass the right one with `ssh -i`.

**rsync says `rrsync error`.** The command asks for something else than a read with rsync, like
a shell or a write. Only reading works.

**No mail arrives.** Check the cluster smarthost and the recipient. The logs of qBittorrent are
in the module journal:

```sh
runagent -m qbittorrent1 journalctl --user -u qbittorrent-app.service
```
