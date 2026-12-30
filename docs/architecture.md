# Architecture

**English** · [Français](fr/architecture.md) · [Español](es/architecture.md) · [Italiano](it/architecture.md) · [Deutsch](de/architecture.md)

How ns8-qbittorrent works inside. For the daily use of the module, see the
[admin guide](admin-guide.md).

## Network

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

The core gives four TCP ports through `TCP_PORTS`, in this order: WebUI, file page,
torrent port, SSH. The WebUI and the file page listen on `127.0.0.1`, behind Traefik. The
torrent port, in TCP and UDP, and the SSH port are open in the firewall, in the service
named after the instance.

The module never stores these ports in its environment: the core owns them and gives new ones
on restore and clone. Each action splits `TCP_PORTS` with `qm.ports()`. At each start of the
pod, `write-ports-env` writes them to the runtime file `%t/qbittorrent-ports.env`, which the
units read. The torrent port cannot be changed: a port picked by hand would not be reserved
with the core, which could later give it to another module.

The pod uses the default network of rootless Podman, pasta. A smarthost on the node, such as the
local mail module, is reached at the name `cluster-localnode`. The core resolves it to the node VPN
IP in `/etc/hosts`, and Podman copies that file into the pod.

## Components

| Container | Image | Role |
| --- | --- | --- |
| `qbittorrent-app` | `qbittorrentofficial/qbittorrent-nox` | WebUI and torrent engine, runs as uid 1000 |
| `dufs-app` | `sigoden/dufs` | file page: list, download, zip, search, delete |
| `rsync-app` | `qbittorrent-rsync`, built in this repository | OpenSSH and `rrsync -ro` |

### Systemd units

`qbittorrent.service` creates the pod and starts the three `*-app.service` units. Before the
pod starts, it writes the ports file, creates the `downloads` volume and gives its top folder
to uid 1000, with a `temp` folder inside. Podman gives an empty volume the owner of the mount
point at each mount, root here, so the folder must not stay empty.

`qbittorrent-app.service` runs `qbittorrent-apply-config` before it starts. qBittorrent
rewrites its whole configuration file on exit, so the module writes its settings only while
qBittorrent is stopped.

## The account

One account opens the WebUI and the file page. `configure-module` stores its name as
`ADMIN_USERNAME` and two hashes of its password in `state/secrets/webui.env`:

- `WEBUI_PASSWORD_PBKDF2`, PBKDF2-HMAC-SHA512, that `qbittorrent-apply-config` writes to
  `qBittorrent.conf` with the user name;
- `FILES_PASSWORD_SHA512`, SHA-512 crypt, the only hash dufs accepts. The core Python has no
  crypt module, so the module calls libxcrypt of the node through ctypes.

The clear password is never written. A new name or password takes effect at the next restart,
which `configure-module` does.

## The file page

Before dufs starts, `write-dufs-env` writes `DUFS_AUTH=<user>:<hash>@/:rw` to the runtime file
`%t/dufs-auth.env`, mode 0600, which the unit passes with `--env-file`. Without a hash it
fails, so dufs never starts open to everyone. dufs then asks for the account with HTTP Basic
auth, on every request. A hashed password turns Digest auth off.

dufs runs with `--allow-delete --allow-archive --allow-search`, so `rw` gives delete only.
Upload, rename and new folders stay off.

`?tokengen` on a file returns a token signed with a key derived from the user and the hash.
`?token=` opens that file alone, with `GET` only, for three days. A new user name or password changes
the key and ends every token.

## rsync

`rsync-app` runs `sshd` on the SSH port, in its own image built from
[rsync/Containerfile](../rsync/Containerfile):

- one account, uid 1000, no password, named after `ADMIN_USERNAME`. The image ships it as
  `admin`. The entrypoint renames it in `/etc/passwd`, `/etc/shadow` and `/etc/group` and
  writes it in `AllowUsers`, then checks both before it starts sshd. The authorized keys file
  is global, so `AllowUsers` alone keeps the keys to this account;
- `PasswordAuthentication no`, `PermitTTY no`, `DisableForwarding yes`;
- `ForceCommand /usr/bin/rrsync -ro /downloads`: every command becomes a read-only rsync
  rooted at the downloads, `..` refused;
- the downloads mounted read-only.

The keys come from `state/ssh_authorized_keys`, written by `configure-module` and mounted
read-only. `configure-module` accepts only plain key lines of a known type whose blob matches
that type, so no key carries options. The host keys live in the `ssh-hostkeys` volume.

## Backup and restore

[state-include.conf](../imageroot/etc/state-include.conf) lists `state/secrets` (the password
hashes), `state/ssh_authorized_keys`, and the volumes `ssh-hostkeys`, `qbittorrent-config` and
`downloads`.

`module-dump-state` runs before each backup. It writes `etc/state-exclude.conf`, which leaves
out `volumes/downloads` unless `BACKUP_DOWNLOADS` is on. `volumes/downloads/temp` is always
left out.

`restore-module` copies back the host, the user name, Let's Encrypt, mail and backup
settings, then runs `configure-module` with `lets_encrypt` off. The restored instance uses
the ports the core gave it. `clone-module` runs `configure-module` the same way.

`configure-module/01validate` compares the host with `TRAEFIK_HOST` before it checks Traefik.
A restore or a clone keeps the host of the source while the source still holds its route.

## Actions

| Action | Purpose |
| --- | --- |
| `create-module` | first settings: mail and backup of the downloads off |
| `configure-module` | validate, write the settings, the password hashes and the keys, open the firewall, set the two Traefik routes, restart |
| `get-configuration` | settings with the ports and the keys, never the password |
| `restore-module` | copy back the settings, then `configure-module` |
| `clone-module` | `configure-module` with the settings of the source |
| `destroy-module` | close the ports in the firewall |

The `smarthost-changed` event writes the new smarthost and restarts `qbittorrent-app`.

All configuration fields are in
[configure-module/validate-input.json](../imageroot/actions/configure-module/validate-input.json).
