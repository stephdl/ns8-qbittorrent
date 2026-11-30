#!/bin/sh
set -e
# Host keys live in a volume: clients keep trusting the server across restarts
for type in ed25519 rsa; do
    key=/etc/ssh/keys/ssh_host_${type}_key
    [ -f "$key" ] || ssh-keygen -q -t "$type" -N "" -f "$key"
done
exec /usr/sbin/sshd -D -e -p "${SSH_PORT:?}"
