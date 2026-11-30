# Architecture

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
            N["files-proxy-app<br/>nginx 127.0.0.1:FILES"]
            D["dufs-app<br/>127.0.0.1:8090 in the pod"]
            R["rsync-app<br/>sshd :SSH"]
        end
        V[("volume downloads")]
    end
    B -- "https://host/" --> T -- "route qbittorrentN" --> Q
    T -- "route qbittorrentN-files, /files" --> N -- "auth_request" --> Q
    N --> D
    S -- "SSH :SSH" --> FW --> R
    P -- "TCP and UDP :TORRENT" --> FW --> Q
    Q & D & R --- V
```

The core gives four TCP ports through `TCP_PORTS`, in this order: WebUI, file page, default
torrent port, SSH. The WebUI and the file page listen on `127.0.0.1`, behind Traefik. The
torrent port, in TCP and UDP, and the SSH port are open in the firewall, in the service
named after the instance.

The module never stores these ports in its environment: the core owns them and gives new ones
on restore and clone. Each action splits `TCP_PORTS` with `qm.ports()`. At each start of the
pod, `write-ports-env` writes them to the runtime file `%t/qbittorrent-ports.env`, which the
units read. Only a torrent port picked by hand is stored, as `TORRENT_PORT`, because it is a
setting. Setting it back to the default port removes it.

The pod uses the pasta network with `--map-host-loopback`: the node loopback is `10.0.2.2`
inside the pod, so qBittorrent reaches a smarthost on the node.

## Components

| Container | Image | Role |
| --- | --- | --- |
| `qbittorrent-app` | `qbittorrentofficial/qbittorrent-nox` | WebUI and torrent engine, runs as uid 1000 |
| `dufs-app` | `sigoden/dufs` | file page: list, download, zip, search, delete |
| `files-proxy-app` | `nginx` alpine | session check in front of dufs |
| `rsync-app` | `qbittorrent-rsync`, built in this repository | OpenSSH and `rrsync -ro` |

### Systemd units

`qbittorrent.service` creates the pod and starts the four `*-app.service` units. Before the
pod starts, it writes the ports file, creates the `downloads` volume and gives its top folder
to uid 1000, with a `temp` folder inside. Podman gives an empty volume the owner of the mount
point at each mount, root here, so the folder must not stay empty.

`qbittorrent-app.service` runs `qbittorrent-apply-config` before it starts. qBittorrent
rewrites its whole configuration file on exit, so the module writes its settings only while
qBittorrent is stopped.

## The session check

The file page has no login. nginx sends each request to dufs only after an `auth_request` to
`/api/v2/app/version` on the WebUI answers 200.

That subrequest carries only the cookie, with the `GET` method and `Host: 127.0.0.1:<port>`.
qBittorrent checks CSRF on every API call: a `Referer`, an `Origin` or a
`Sec-Fetch-Site: same-site` from a link in cluster-admin made it refuse a valid session. A
`PUT` or `DELETE` subrequest was dropped too. Traefik `forward_auth` passes all the browser
headers, so the check moved into the pod.

Without a valid session, nginx answers a relative redirect to `/`, the WebUI login.

dufs runs with `--allow-delete --allow-archive --allow-search`. Upload, rename and new folders
stay off.

## rsync

`rsync-app` runs `sshd` on the SSH port, in its own image built from
[rsync/Containerfile](../rsync/Containerfile):

- one account, `admin`, uid 1000, no password;
- `PasswordAuthentication no`, `PermitTTY no`, `DisableForwarding yes`;
- `ForceCommand /usr/bin/rrsync -ro /downloads`: every command becomes a read-only rsync
  rooted at the downloads, `..` refused;
- the downloads mounted read-only.

The keys come from `state/ssh_authorized_keys`, written by `configure-module` and mounted
read-only. `configure-module` accepts only plain key lines of a known type whose blob matches
that type, so no key carries options. The host keys live in the `ssh-hostkeys` volume.

## Backup and restore

[state-include.conf](../imageroot/etc/state-include.conf) lists `state/secrets` (the password
hash), `state/ssh_authorized_keys`, and the volumes `ssh-hostkeys`, `qbittorrent-config` and
`downloads`.

`module-dump-state` runs before each backup. It writes `etc/state-exclude.conf`, which leaves
out `volumes/downloads` unless `BACKUP_DOWNLOADS` is on. `volumes/downloads/temp` is always
left out.

`restore-module` copies back the host, Let's Encrypt, mail and backup settings, then runs
`configure-module` with `lets_encrypt` off. It does not copy `TORRENT_PORT`: the restored
instance uses the torrent port of the core. `clone-module` runs `configure-module` the same
way and drops `TORRENT_PORT`, since the source still uses it.

`configure-module/01validate` compares the host with `TRAEFIK_HOST` before it checks Traefik.
A restore or a clone keeps the host of the source while the source still holds its route.

## Actions

| Action | Purpose |
| --- | --- |
| `create-module` | first settings: mail and backup of the downloads off |
| `configure-module` | validate, write the settings, the password hash and the keys, open the firewall, set the two Traefik routes, restart |
| `get-configuration` | settings with the ports and the keys, never the password |
| `restore-module` | copy back the settings, then `configure-module` |
| `clone-module` | `configure-module` with the settings of the source |
| `destroy-module` | close the ports in the firewall |

The `smarthost-changed` event writes the new smarthost and restarts `qbittorrent-app`.

All configuration fields are in
[configure-module/validate-input.json](../imageroot/actions/configure-module/validate-input.json).
