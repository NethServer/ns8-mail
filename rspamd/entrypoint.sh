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

    su -s /bin/ash - redis -c "exec /usr/bin/redis-server /etc/redis-persistent.conf" </dev/null &
    su -s /bin/ash - redis -c "exec /usr/bin/redis-server /etc/redis-volatile.conf" </dev/null &

    # Start local Unbound DNS server (UDP port 11336)
    # Unbound tracks the root key (RFC 5011) and rewrites this file, so it lives in the volume
    anchor_dir="/var/lib/rspamd/unbound"
    anchor_file="${anchor_dir}/root.key"
    # Unbound runs as its own user and must traverse the rspamd-owned parent, without listing it
    chmod -c 0751 /var/lib/rspamd
    mkdir -v -m 0750 -p "${anchor_dir}"
    if [ ! -s "${anchor_file}" ]; then
        cp -v /usr/share/dnssec-root/trusted-key.key "${anchor_file}"
    fi
    # Exit code is unreliable: it is 0 on failure if the file has content. Check the output.
    anchor_rc=0
    anchor_out=$(timeout 60 /usr/sbin/unbound-anchor -a "${anchor_file}" -v 2>&1) || anchor_rc=$?
    echo "${anchor_out}"
    case "${anchor_out}" in
        *"initialization failure"*)
            # Unreadable file (for example cut by a power loss): start again from the packaged key
            echo "unbound-anchor: ${anchor_file} is unusable, restoring the packaged key"
            cp -v /usr/share/dnssec-root/trusted-key.key "${anchor_file}"
            anchor_rc=0
            anchor_out=$(timeout 60 /usr/sbin/unbound-anchor -a "${anchor_file}" -v 2>&1) || anchor_rc=$?
            echo "${anchor_out}"
            ;;
    esac
    # Busybox timeout exits 124 (GNU) or 128+signal (143 TERM, 137 KILL) when it kills the command
    case "${anchor_rc}:${anchor_out}" in
        124:*|137:*|143:*|*"fail:"*|*"initialization failure"*|*"error"*)
            # Priority goes through /dev/log, plain stdout would be logged as info
            logger -s -t unbound-anchor -p user.warning "root trust anchor refresh failed, DNSSEC validation uses the last known anchor and recovers when the network is back" || :
            ;;
    esac
    chown -R unbound:unbound "${anchor_dir}"
    /usr/sbin/unbound -d <&- &

    # Start rspamd
    mkdir -v -m 0750 -p /run/rspamd
    chown -c rspamd:rspamd /run/rspamd
    /usr/bin/rspamd -u rspamd -g rspamd -f <&- &

    wait -n
    exit $?
else
    exec "${@}"
fi
