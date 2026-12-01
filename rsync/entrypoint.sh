#!/bin/sh
set -e
# The image ships the account as admin: give it the user name of Settings.
# The container is recreated at every start, so the files always begin with admin.
user="${SSH_USER:?}"
if [ "$user" != admin ]; then
    # Fixed-string match: a dot in the name must not act as a regex wildcard
    if cut -d: -f1 /etc/passwd /etc/group | grep -qxF "$user"; then
        echo "User name ${user} already exists in the image" >&2
        exit 1
    fi
    sed -i "s/^admin:/${user}:/" /etc/passwd /etc/shadow /etc/group
    sed -i "s/^AllowUsers .*/AllowUsers ${user}/" /etc/ssh/sshd_config
fi
# The authorized keys file is global: AllowUsers must name only this account
grep -qx "AllowUsers ${user}" /etc/ssh/sshd_config
[ "$(id -u "$user")" = 1000 ]
# Host keys live in a volume: clients keep trusting the server across restarts
for type in ed25519 rsa; do
    key=/etc/ssh/keys/ssh_host_${type}_key
    [ -f "$key" ] || ssh-keygen -q -t "$type" -N "" -f "$key"
done
exec /usr/sbin/sshd -D -e -p "${SSH_PORT:?}"
