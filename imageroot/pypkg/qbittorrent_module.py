#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import base64
import errno
import hashlib
import os
import re
import socket

import agent

WEBUI_SECRET = "secrets/webui.env"
# Restic pattern added to state-exclude.conf when the downloads stay out of the cluster backup
DOWNLOADS_EXCLUDE = "volumes/downloads"


def password_is_strong(password):
    """Same rules as the NsPasswordInput strength meter in the UI."""
    return (len(password) >= 8
            and re.search(r"[a-z]", password)
            and re.search(r"[A-Z]", password)
            and re.search(r"[0-9]", password)
            and re.search(r"[^A-Za-z0-9]", password)) is not None


def write_webui_password(password):
    """Store only the hash qBittorrent expects: PBKDF2-HMAC-SHA512, 100000 rounds, 16-byte salt."""
    salt = os.urandom(16)
    digest = hashlib.pbkdf2_hmac("sha512", password.encode(), salt, 100000, 64)
    value = f"{base64.b64encode(salt).decode()}:{base64.b64encode(digest).decode()}"
    os.makedirs("secrets", mode=0o700, exist_ok=True)
    fd = os.open(WEBUI_SECRET + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fp:
        fp.write(f"WEBUI_PASSWORD_PBKDF2={value}\n")
    os.replace(WEBUI_SECRET + ".tmp", WEBUI_SECRET)


def webui_password_set():
    return os.path.exists(WEBUI_SECRET)


def ports_of_other_modules(rdb, module_id, node_id):
    """Map each TCP or UDP port that another module of this node holds to that module."""
    taken = {}
    for key in rdb.scan_iter("module/*/environment"):
        other = key.split("/")[1]
        if other == module_id:
            continue
        env_node, tcp, udp, torrent = rdb.hmget(key, "NODE_ID", "TCP_PORTS", "UDP_PORTS", "TORRENT_PORT")
        if env_node != str(node_id):
            continue
        for value in (tcp, udp, torrent):
            for port in (value or "").split(","):
                if port.strip().isdigit():
                    taken[int(port)] = other
    return taken


def port_is_bound(port):
    """True when a process of the node already listens on the port, in TCP or in UDP."""
    for kind in (socket.SOCK_STREAM, socket.SOCK_DGRAM):
        with socket.socket(socket.AF_INET, kind) as sock:
            try:
                sock.bind(("0.0.0.0", port))
            except OSError as ex:
                if ex.errno in (errno.EADDRINUSE, errno.EACCES):
                    return True
                raise
    return False


def own_route():
    return agent.get_route(os.environ["MODULE_ID"]) or {}


def write_state_exclude(backup_downloads, path=None):
    """Add or drop the downloads pattern in the exclude list the core reads after module-dump-state."""
    path = path or os.path.join(os.environ["AGENT_INSTALL_DIR"], "etc", "state-exclude.conf")
    try:
        with open(path) as fp:
            lines = [line for line in fp.read().splitlines() if line.strip() != DOWNLOADS_EXCLUDE]
    except FileNotFoundError:
        lines = []
    if not backup_downloads:
        lines.append(DOWNLOADS_EXCLUDE)
    with open(path + ".tmp", "w") as fp:
        fp.write("\n".join(lines) + "\n")
    os.replace(path + ".tmp", path)
