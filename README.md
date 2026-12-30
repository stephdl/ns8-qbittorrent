# ns8-qbittorrent

**English** · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

A [qBittorrent](https://www.qbittorrent.org) client for [NethServer 8](https://github.com/NethServer/ns8-core).
Add torrents in the qBittorrent WebUI, then take the finished files from a web page or fetch
them from another server with rsync. qBittorrent can send a mail through the cluster
smarthost when a download ends.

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

One account, with a user name chosen at install, opens the WebUI and the file page at
`/files/`. The file page asks for it with HTTP Basic auth, so a direct link or `curl -u` works
without the WebUI. It lists, downloads, zips and deletes, but cannot upload or rename. A share
link, made with `?tokengen`, opens one file without the account for three days.
A server fetches the downloads with rsync over SSH, read-only, with a key pasted on the Rsync page.

## Documentation

- [Admin guide](docs/admin-guide.md): install, settings, rsync, mail, backup and restore,
  troubleshooting.
- [User guide](docs/user-guide.md): for the person who downloads. Log in, add torrents, get
  the files.
- [Architecture](docs/architecture.md): containers, ports, the file page login, rsync, backup
  and actions.

## Quick start

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

The output of the command returns the instance name, for example `qbittorrent1`. Then fill in
the Settings page, or:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_username": "admin", "admin_password": "Secret-Pass-12"}'
```

Let's Encrypt needs a valid public domain name for `host`, pointing to the node. Set
`lets_encrypt` to `true` only then, or the certificate request fails.

Open `https://torrent.example.org/` and log in with the user name and password you chose.
Forward the torrent port shown on the Network card of Status on your router, or peers cannot
reach you.

The downloads are left out of the cluster backup by default. Turn on **Back up the downloaded
files** in Settings to keep them. See the admin guide.

## Known limits

- One account only. Anyone with the password sees and deletes every download.
- The file page does not slow down wrong passwords. The WebUI bans an address after a few
  failures, the file page does not.
- The file page cannot select several files. Download a folder as a zip, or use rsync.
- The SSH port for rsync is open to the whole Internet. Only the listed keys get in, but it
  shows up in port scans.
- Let's Encrypt is turned off after a restore or a clone. Turn it on again in Settings.

## Testing

The unit tests of the Python library of the module run in containers, with only podman:

```sh
tests/unit/run.sh
```

They run on Python 3.11 and 3.13, the versions of the NS8 core, and cover the checks that protect
the file access: SSH keys, the file page account, the backup exclude list and the user name. The
CI runs them before the image build.

The Robot Framework tests in [tests/](tests/) run on an NS8 node, one file per topic, in one of
two scenarios:

- `install` installs the image under test on a clean node.
- `update` installs the stable release of the stephdl forge, then `15_update` moves it to the
  image under test with `update-module`. It checks that the settings, the account, the
  downloads, the torrent list and the SSH host key of rsync survive the update.

Then both scenarios run the same checks: the user name, password and key validation (install
only), the firewall, the owner of the downloads volume, the WebUI login, the file page with
and without the account, share links, a change of user name on the three logins, rsync with a
generated key, and that a key gets no shell, cannot write and cannot leave the downloads.

The backup suite runs two backups to the local repository of node 1 and restores each in
place: one with the downloads, one without, the default. After each restore it checks the
settings, the account, both routes, the new ports, the torrent list and the SSH host key. With
the downloads they come back without the unfinished pieces of `temp`. Without them they stay
out. Then the module is removed.

The CI runs `install` and `update` on Rocky Linux 9 and Debian 13, rotating the pairs. To run
one scenario by hand, pass `-v SCENARIO:update` to Robot.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest
```

## Translations

The UI is translated into English, French, Italian, German, Spanish, Portuguese, Brazilian
Portuguese and Basque, in `ui/public/i18n/<lang>/translation.json`. This README and the pages
of `docs/` are translated into French, Spanish, Italian and German, in `README.<lang>.md` and
`docs/<lang>/`.
