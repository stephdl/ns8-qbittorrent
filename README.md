# ns8-qbittorrent

A [qBittorrent](https://www.qbittorrent.org) client for [NethServer 8](https://github.com/NethServer/ns8-core).

The WebUI adds and follows the torrents. A small web page lists the finished files, to download or delete them. A server can also fetch them with rsync over SSH, read-only. qBittorrent can send a mail through the cluster smarthost when a download ends.

## How it works

```text
 Browser                         NS8 node running this module
┌──────────────┐                ┌───────────────────────────────────────────┐
│ WebUI login  │  HTTPS         │ Traefik ──▶ qBittorrent WebUI             │
│ /files/      │ ─────────────▶ │    │                                      │
└──────────────┘                │    └─────▶ nginx ──▶ dufs ──▶ downloads   │
                                │            checks the       volume        │
 Your server                    │            WebUI session      ▲           │
┌──────────────┐  SSH, key only │                               │           │
│ rsync        │ ─────────────▶ │ sshd + rrsync, read-only ─────┘           │
└──────────────┘                │                                           │
 Torrent peers    TCP and UDP   │ qBittorrent writes the downloads          │
 ──────────────────────────────▶│                                           │
                                └───────────────────────────────────────────┘
```

The WebUI has the only login, user `admin`. The file page has none: nginx asks qBittorrent if the session cookie is valid. Without a session, `/files/` sends you to the WebUI login. Log in there, then open `/files/` again.

The file page can list, download, download a folder as a zip, search and delete. It cannot upload, rename or create folders.

rsync uses its own port and the SSH keys you paste in the Settings page. A key can only read the downloads with rsync. It gets no shell, no port forwarding, and cannot write.

## What runs

One rootless pod with four containers:

- `qbittorrent-app`: qBittorrent, the WebUI and the torrent engine.
- `dufs-app`: [dufs](https://github.com/sigoden/dufs), the file page. It listens only inside the pod.
- `files-proxy-app`: nginx in front of dufs. It checks the qBittorrent session.
- `rsync-app`: OpenSSH with `rrsync -ro`, for rsync.

The core gives four TCP ports: WebUI, file page, torrent and SSH. The module reads them from `TCP_PORTS` at each start and never stores them. A restore or a clone gets new ports. The WebUI and the file page listen on `127.0.0.1` behind Traefik. The torrent port, in TCP and UDP, and the SSH port are open in the firewall.

The downloads live in the `downloads` volume. It can go on an additional disk at install.

## Install

    add-module ghcr.io/stephdl/qbittorrent:latest 1

The command prints the instance name, for example `qbittorrent1`.

## Configure

Run `configure-module` with:

- `host`: host name of the WebUI, like `torrent.example.org`. Required.
- `lets_encrypt`: request a Let's Encrypt certificate (true/false).
- `admin_password`: password of the WebUI `admin` account. Required the first time, empty keeps the current one. At least 8 characters, with an uppercase letter, a lowercase letter, a digit and a symbol.
- `torrent_port`: port the peers use, 1024 to 65535. Omit it to keep the current port. Forward it on your router, or peers cannot reach you.
- `ssh_authorized_keys`: public SSH keys allowed to use rsync, one per line. Omit it to keep the current keys, send `""` to remove them all.
- `mail_notify`: send a mail when a download ends (true/false). Needs `mail_to` and the cluster smarthost.
- `mail_to`: recipient of the mail.
- `mail_from`: sender. Empty means `noreply@<host>`.
- `backup_downloads`: put the downloads in the cluster backup (true/false). Off by default.

Example:

```
api-cli run configure-module --agent module/qbittorrent1 --data - <<EOF
{
  "host": "torrent.example.org",
  "lets_encrypt": false,
  "admin_password": "Secret-Pass-12",
  "ssh_authorized_keys": "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl user@example.org",
  "mail_notify": true,
  "mail_to": "admin@example.org",
  "backup_downloads": false
}
EOF
```

The module stores only the PBKDF2 hash of the password, never the password itself.

Read the settings back:

    api-cli run module/qbittorrent1/get-configuration

It returns the ports too: `torrent_port` and `ssh_port`.

## Fetch the downloads with rsync

Paste the public key of your server in Settings, under "Fetch with rsync". The page shows the command, with the SSH port of the instance:

    rsync -av -e "ssh -p 20013" admin@torrent.example.org:/ ./downloads/

The user is always `admin`. The path starts at the downloads volume: `/` is the whole volume, `/movies/` one folder. A second run copies only what changed.

The host keys live in the `ssh-hostkeys` volume. They survive restarts and backups, so your server keeps trusting them.

The SSH port is open to the whole Internet. Only the listed keys get in, and passwords are refused.

## Mail notifications

qBittorrent sends the mail itself, through the cluster smarthost. When the smarthost changes, the module updates qBittorrent and restarts it. Without a smarthost, the notification stays off.

## Backup

The NS8 backup covers the settings, the password hash, the SSH keys and host keys, and the qBittorrent configuration with its torrent list. The downloads are left out, unless `backup_downloads` is on. The `temp` folder of unfinished downloads is never saved.

A restore or a clone gets new ports from the core. A torrent port you picked by hand does not follow them: the new instance uses the one of the core. Let's Encrypt is turned off after a restore or a clone: the host may not point to the new node yet, and a failed request would stop the task. Turn it on again in Settings.

## Uninstall

    remove-module --no-preserve qbittorrent1

## Test

The Robot tests are in `tests/`. They install the module, then check the login, the file page, rsync, a backup and a restore, and remove the module.

    ./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest

The backup test uses the local repository of node 1, and creates it if needed.

## UI translation

Translated with [Weblate](https://hosted.weblate.org/projects/ns8/).
