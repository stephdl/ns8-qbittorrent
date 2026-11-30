# ns8-qbittorrent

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
        T -- "/files/" --> N["nginx<br/>checks the session"] --> D["dufs<br/>file page"]
        R["sshd + rrsync<br/>read-only"]
        Q --- V[("downloads")]
        D --- V
        R --- V
    end
```

The WebUI holds the only login, user `admin`. The file page at `/files/` has none: it opens
with the WebUI session. It lists, downloads, zips and deletes, but cannot upload or rename.
A server fetches the downloads with rsync over SSH, read-only, with a key pasted in Settings.

## Documentation

- [Admin guide](docs/admin-guide.md): install, settings, rsync, mail, backup and restore,
  troubleshooting.
- [User guide](docs/user-guide.md): for the person who downloads. Log in, add torrents, get
  the files.
- [Architecture](docs/architecture.md): containers, ports, the session check, rsync, backup
  and actions.

## Quick start

```sh
add-module ghcr.io/stephdl/qbittorrent:latest 1
```

The output of the command returns the instance name, for example `qbittorrent1`. Then fill in
the Settings page, or:

```sh
api-cli run module/qbittorrent1/configure-module --data '{"host": "torrent.example.org", "lets_encrypt": false, "admin_password": "Secret-Pass-12"}'
```

Let's Encrypt needs a valid public domain name for `host`, pointing to the node. Set
`lets_encrypt` to `true` only then, or the certificate request fails.

Open `https://torrent.example.org/` and log in as `admin`. Forward the torrent port shown in
Settings on your router, or peers cannot reach you.

The downloads are left out of the cluster backup by default. Turn on **Back up the downloaded
files** in Settings to keep them. See the admin guide.

## Known limits

- One account only, `admin`. Anyone with the password sees and deletes every download.
- The file page cannot select several files. Download a folder as a zip, or use rsync.
- After the WebUI login, the browser lands on the WebUI, not on `/files/`. Open the file page
  again from the Status page.
- The SSH port for rsync is open to the whole Internet. Only the listed keys get in, but it
  shows up in port scans.
- Let's Encrypt is turned off after a restore or a clone. Turn it on again in Settings.
- Moving from a release with three ports needs a new install: the module now asks the core
  for four.

## Testing

The Robot Framework tests in [tests/](tests/) run on a NS8 node, one file per topic. They
install and configure the module, then check the password and key validation, the firewall,
the owner of the downloads volume, the WebUI login, the file page with and without a session,
the link from cluster-admin, rsync with a generated key, and that a key gets no shell, cannot
write and cannot leave the downloads. They back up the module to the local repository of node
1, restore it in place, and check the settings, the password, the key, the downloads and the
new ports. Then they remove the module.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/qbittorrent:latest
```
