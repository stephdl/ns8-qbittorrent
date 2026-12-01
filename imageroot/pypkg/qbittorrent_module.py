#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import base64
import ctypes
import ctypes.util
import errno
import hashlib
import os
import re
import socket

import agent

WEBUI_SECRET = "secrets/webui.env"
# A leading dash or dot reads as an option or a hidden name on the ssh command line
USERNAME_PATTERN = r"[a-zA-Z0-9][a-zA-Z0-9._-]{2,31}"
# Users and groups of the rsync image: the SSH account cannot take their name
RESERVED_USERNAMES = {"abuild", "adm", "audio", "bin", "cdrom", "cron", "daemon", "dialout",
                      "disk", "floppy", "ftp", "games", "guest", "halt", "input", "kmem", "kvm",
                      "lp", "mail", "netdev", "news", "nobody", "nogroup", "ntp", "ping", "root",
                      "shadow", "shutdown", "sshd", "sync", "sys", "tape", "tty", "users", "utmp",
                      "uucp", "video", "wheel", "www-data"}
PASSWORD_MIN_LENGTH = 12
SSH_AUTHORIZED_KEYS = "ssh_authorized_keys"
SSH_KEY_TYPES = ("ssh-ed25519", "ssh-rsa", "ecdsa-sha2-nistp256", "ecdsa-sha2-nistp384",
                 "ecdsa-sha2-nistp521", "sk-ssh-ed25519@openssh.com", "sk-ecdsa-sha2-nistp256@openssh.com")
# Restic pattern added to state-exclude.conf when the downloads stay out of the cluster backup
DOWNLOADS_EXCLUDE = "volumes/downloads"


def username_is_valid(username):
    return re.fullmatch(USERNAME_PATTERN, username) is not None and username not in RESERVED_USERNAMES


def password_is_strong(password):
    """Same rules as the NsPasswordInput strength meter in the UI."""
    return (len(password) >= PASSWORD_MIN_LENGTH
            and all(re.search(pattern, password) for pattern in (r"[a-z]", r"[A-Z]", r"[0-9]", r"[^A-Za-z0-9]")))


def sha512_crypt(password):
    """The only hash dufs accepts. The core Python has no crypt module: libxcrypt of the node has it."""
    libcrypt = ctypes.CDLL(ctypes.util.find_library("crypt") or "libcrypt.so.1")
    libcrypt.crypt_gensalt.argtypes = [ctypes.c_char_p, ctypes.c_ulong, ctypes.c_char_p, ctypes.c_int]
    libcrypt.crypt_gensalt.restype = ctypes.c_char_p
    libcrypt.crypt.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    libcrypt.crypt.restype = ctypes.c_char_p
    salt = libcrypt.crypt_gensalt(b"$6$", 0, None, 0)
    digest = libcrypt.crypt(password.encode(), salt) if salt else None
    if not digest or not digest.startswith(b"$6$"):
        raise RuntimeError("libcrypt cannot compute a SHA-512 crypt hash")
    return digest.decode()


def write_admin_password(password):
    """Store only the hashes: PBKDF2-HMAC-SHA512 for qBittorrent, SHA-512 crypt for dufs."""
    salt = os.urandom(16)
    digest = hashlib.pbkdf2_hmac("sha512", password.encode(), salt, 100000, 64)
    pbkdf2 = f"{base64.b64encode(salt).decode()}:{base64.b64encode(digest).decode()}"
    files_hash = sha512_crypt(password)
    os.makedirs("secrets", mode=0o700, exist_ok=True)
    fd = os.open(WEBUI_SECRET + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fp:
        fp.write(f"WEBUI_PASSWORD_PBKDF2={pbkdf2}\nFILES_PASSWORD_SHA512={files_hash}\n")
    os.replace(WEBUI_SECRET + ".tmp", WEBUI_SECRET)


def read_secret(name):
    try:
        with open(WEBUI_SECRET) as fp:
            for line in fp:
                key, sep, value = line.rstrip("\n").partition("=")
                if sep and key == name:
                    return value
    except FileNotFoundError:
        pass
    return ""


def write_dufs_env(path):
    """dufs reads its account from DUFS_AUTH. Without a hash dufs would serve everyone: refuse."""
    files_hash = read_secret("FILES_PASSWORD_SHA512")
    if not files_hash:
        raise SystemExit("No password hash for the file page: run configure-module with a password")
    username = os.environ.get("ADMIN_USERNAME", "admin")
    fd = os.open(path + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fp:
        # rw gives delete only: upload and rename stay off in the dufs options
        fp.write(f"DUFS_AUTH={username}:{files_hash}@/:rw\n")
    os.replace(path + ".tmp", path)


def webui_password_set():
    return os.path.exists(WEBUI_SECRET)


def ports():
    """Split TCP_PORTS of the core. A torrent port set by the user replaces the default one."""
    webui, files, torrent, ssh = (int(p) for p in os.environ["TCP_PORTS"].split(",")[:4])
    return {"webui": webui, "files": files, "ssh": ssh,
            "torrent": int(os.environ.get("TORRENT_PORT") or torrent)}


def write_ports_env(path):
    """Ports for the systemd units, in a runtime file: they come from the core at each start."""
    p = ports()
    with open(path + ".tmp", "w") as fp:
        fp.write(f"WEBUI_PORT={p['webui']}\nFILES_PORT={p['files']}\n"
                 f"TORRENT_PORT={p['torrent']}\nSSH_PORT={p['ssh']}\n")
    os.replace(path + ".tmp", path)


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


def ssh_key_lines(text):
    return [line.strip() for line in text.splitlines() if line.strip() and not line.strip().startswith("#")]


def ssh_key_is_valid(line):
    """A plain public key line: no options, a known type, and a blob of that same type."""
    parts = line.split(None, 2)
    if len(parts) < 2 or parts[0] not in SSH_KEY_TYPES:
        return False
    try:
        blob = base64.b64decode(parts[1], validate=True)
    except ValueError:
        return False
    name = parts[0].encode()
    return blob[:4] == len(name).to_bytes(4, "big") and blob[4:4 + len(name)] == name


def read_ssh_keys():
    try:
        with open(SSH_AUTHORIZED_KEYS) as fp:
            return fp.read()
    except FileNotFoundError:
        return ""


def write_ssh_keys(text):
    lines = ssh_key_lines(text)
    with open(SSH_AUTHORIZED_KEYS + ".tmp", "w") as fp:
        fp.write("".join(line + "\n" for line in lines))
    os.chmod(SSH_AUTHORIZED_KEYS + ".tmp", 0o644)
    os.replace(SSH_AUTHORIZED_KEYS + ".tmp", SSH_AUTHORIZED_KEYS)
