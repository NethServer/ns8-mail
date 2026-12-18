#!/bin/ash

#
# Copyright (C) 2023 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# shellcheck shell=dash disable=SC3045

set -e

if [ $# -eq 0 ]; then

    reload-config

    # Create path for DKIM keys
    dkim_dir="/var/lib/rspamd/dkim"
    if [ ! -d "${dkim_dir}" ]; then
        mkdir -v -m 0750 "${dkim_dir}"
        echo "Generating DKIM signing key. Add the following TXT record to DNS domains:"
        rspamadm dkim_keygen -s "${RSPAMD_dkim_selector:?}" -b 2048 -k "${dkim_dir}/${RSPAMD_dkim_selector}.key" | tee "${dkim_dir}/${RSPAMD_dkim_selector}.txt"
        chgrp -cR rspamd "${dkim_dir}"
    fi
    chmod -c g+r "${dkim_dir}"/*.key # Fix 1.4.3 regression -- bug #6963

    # A volume created by restore is owned by root
    chown -c redis:redis /var/lib/redis
    su -s /bin/ash - redis -c "exec /usr/bin/redis-server /etc/redis-persistent.conf" </dev/null &
    su -s /bin/ash - redis -c "exec /usr/bin/redis-server /etc/redis-volatile.conf" </dev/null &

    # Start local Unbound DNS server (UDP port 11336)
    /usr/sbin/unbound-anchor -v || :
    /usr/sbin/unbound -d <&- &

    # Start rspamd. Its controller checks the admin password against this
    # hash. The Lua script reads the password from the environment, so it
    # never appears on a command line (rspamadm pw -p would expose it to ps)
    : "${RSPAMD_adminpw:?}"
    RSPAMD_adminpwhash=$(rspamadm lua -e 'local cryptobox = require "rspamd_cryptobox"; io.write(cryptobox.pbkdf(os.getenv("RSPAMD_adminpw")))')
    export "RSPAMD_adminpwhash=${RSPAMD_adminpwhash:?}"
    mkdir -v -m 0750 -p /run/rspamd
    chown -c rspamd:rspamd /run/rspamd
    /usr/bin/rspamd -u rspamd -g rspamd -f <&- &

    wait -n
    exit $?
else
    exec "${@}"
fi
