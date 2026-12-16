# ns8-mail

NS8 Mail module with SMTP, IMAP, Spam/Virus filter

## Install

Instantiate the module with:

    add-module ghcr.io/nethserver/mail:latest

The output of the command will return the instance name.
Output example:

    {"module_id": "mail1", "image_name": "mail", "image_url": "ghcr.io/nethserver/mail:latest"}

## Configure

As an example, the following command configures a mail server
"mail.example.com" with default settings.

    api-cli run module/mail1/configure-module --data '{"hostname":"mail.example.com","user_domain":"ad.example.com","mail_domain":"example.com"}'

- Users from the domain "ad.example.com" can authenticate with SMTP
  submission, IMAP and POP services. They are offered an unlimited mailbox
  quota by default.

- The domain "example.com" is accepted as final destination with the
  default configuration for the SMTP MX server, listening on port 25.

## Custom configuration

### Dovecot custom configuration

**Dovecot** custom configuration is saved in the `dovecot-custom` volume.
To edit it, run the following commands while `dovecot.service` is running:

    # print the config values that differ from Dovecot defaults
    # WARNING! changing one of them may be dangerous!
    podman exec -ti dovecot doveconf -n
    # start the editor
    podman exec -ti dovecot vi /etc/dovecot/local.conf.d/myoverride.conf
    systemctl --user reload dovecot

If the service is stopped, start a dedicated container to mount the volume
properly:

    podman run --rm -ti -v dovecot-custom:/srv:z alpine vi /srv/myoverride.conf
    systemctl --user reload dovecot

### Postfix custom configuration

For **Postfix** the commands are similar. Custom configuration is saved in
the `postfix-custom` volume. Edit it with:

    # print the config values that differ from Postfix defaults
    # WARNING! changing one of them may be dangerous!
    podman exec -ti postfix postconf -n
    # start the editor
    podman exec -ti postfix vi /etc/postfix/main.cf.d/myoverride.cf
    systemctl --user reload postfix

If Postfix is stopped run this one instead:

    podman run --rm -ti -v postfix-custom:/srv:z alpine vi /srv/myoverride.cf
    systemctl --user reload postfix

### Postfix master.cf custom configuration

Postfix services, defined by `master.cf`, are customized with the
`master.append` file of the same `postfix-custom` volume. Its contents
are appended to `master.cf`, so it contains entries with the
`master.cf` syntax. Its name does not end with `.cf`, so it is not
appended to `main.cf`.

An entry with the same service name and type (the first two fields) as
an entry of `master.cf` replaces it: Postfix uses the last entry and
logs a "duplicate master.cf entry" warning at every reload. To change an
existing service, copy its whole entry and edit the copy:

    # print the current master.cf entries
    podman exec -ti postfix postconf -Mf
    # start the editor
    podman exec -ti postfix vi /etc/postfix/main.cf.d/master.append
    systemctl --user reload postfix

For example, to limit the number of concurrent `submission` (port 587)
processes to 20, print the current entry with `postconf -Mf
submission/inet`, save it in the file and change the `maxproc` field
(the 7th) from `-` to `20`:

    submission inet n       -       n       -       20      smtpd
        -o smtpd_sasl_auth_enable=yes
        -o smtpd_sender_restrictions=

**Warning**: a replaced entry is static. If its original entry depends on
the module configuration, like the `smtpd_sender_restrictions` option
above, which follows the restricted sender setting of the UI, the
replaced entry no longer follows it: update the file after changing such
settings.

**Warning**: the file is not checked. An invalid entry, or a service
address that cannot be bound, stops Postfix, and the container restarts
until the file is fixed or removed. The cause is in the `postfix/master`
errors of the journal. As Postfix is stopped, edit the file with a
dedicated container, as shown in the previous section:

    podman run --rm -ti -v postfix-custom:/srv:z alpine vi /srv/master.append
    systemctl --user restart postfix

After applying a custom configuration, check the services are running properly:

    systemctl --user status postfix dovecot

### Custom LDAP alias attribute

Domains with the `addaliases` flag enabled accept, as an additional valid
address, the value of a per-user LDAP attribute (see the `add-domain`/
`alter-domain` actions, and the corresponding checkbox in the domain
configuration UI). By default the standard `mail` attribute is queried.

Some sites already use the `mail` attribute for another purpose -- for
example it is kept in sync from an external directory (Active Directory
Connect, an HR system, ...) and holds a value that must not be exposed as
an additional Postfix alias. In that case, point the `addaliases` lookup
to a different, unused LDAP attribute instead (e.g. `otherMailbox`, a free
`extensionAttributeN`, or any custom schema attribute available in your
directory) so it doesn't collide with the existing usage of `mail`.

LIMITATION: the `list-addresses` API, and therefore the Addresses UI page,
only reads the standard `mail` attribute. If `POSTFIX_LDAP_ALIAS_ATTR` is
set to something else, addresses derived from it are still fully handled
by Postfix, but they are not listed in the UI or in the API output.

If the same address is assigned to more than one user's LDAP attribute,
Postfix delivers the message to all of them.

An LDAP alias has no "internal" flag, unlike regular addresses: Postfix's
internal-access check does not consult the LDAP mail attribute at all. If
one is needed, override the LDAP alias with a standard address alias for
the same local part and domain, with its "internal" flag enabled -- an
explicit address (wildcard or not) always takes priority over an
LDAP-derived one.

To use a different attribute:

1. Set the environment variable:

       runagent -m mail1 python3 -c 'import agent ; agent.set_env("POSTFIX_LDAP_ALIAS_ATTR", "otherMailbox")'

1. Reload the Postfix container:

       runagent -m mail1 systemctl --user reload postfix

1. Enable the `addaliases` flag on the wanted domains, either from the UI
   or with `alter-domain`:

       api-cli run module/mail1/alter-domain --data '{"domain":"example.com","addaliases":true}'

To revert to the default `mail` attribute, unset the variable and reload
Postfix again:

    runagent -m mail1 python3 -c 'import agent ; agent.unset_env("POSTFIX_LDAP_ALIAS_ATTR")'
    runagent -m mail1 systemctl --user reload postfix

### Rspamd custom configuration

To customize the **Rspamd** configuration and to access advanced Rspamd
settings use the Rspamd web admin UI. A route matching URL path `/rspamd`
(e.g. ``https://<SERVER-FQDN/rspamd``, ``https://<SERVER-IP>/rspamd``) is
configured on Mail installation, with HTTP-Basic authentication.
Credentials valid for Cluster Admin are accepted also to access the Rspamd
UI.

As alternative, access Rspamd web UI from the local host on TCP port
11334. The web UI is internally protected by a random token that can be
obtained with

    podman exec rspamd ash -c 'echo $RSPAMD_adminpw'

Some settings cannot be controlled by the web UI. In that case, override
the Rspamd configuration by adding configuration files under
`/etc/rspamd/override.d`, which is mounted as a persistent volume. For instance run

    podman exec -ti rspamd vi /etc/rspamd/override.d/example.conf

Refer to Rspamd documentation, for the allowed file names and expected
contents.

The module self-generates a 2048-bit RSA key for DKIM at installation
time. The key is used for DKIM signing when any message is submitted by an
authenticated user, or from a local IP address.

It is possible to use a different DKIM key for a particular domain by
applying the following procedure. Given the DNS TXT record is be selected
by `myselector`,

1. open an interactive shell in the Rspamd running container:

       podman exec -ti rspamd ash

1. generate a new key, with the wanted selector:

       rspamadm dkim_keygen -s myselector -b 2048 -k /var/lib/rspamd/dkim/myselector.key > /var/lib/rspamd/dkim/myselector.txt
       chgrp rspamd /var/lib/rspamd/dkim/myselector.key

2. access the Rspamd admin UI, and edit
   `/var/lib/rspamd/dkim_selectors.map`. Add a line like

       mydomain.example.com myselector

3. add a DNS TXT record to `mydomain.example.com`, as described in
   `/var/lib/rspamd/dkim/myselector.txt`

## Disable SRS (Sender Rewriting Scheme)

Since Mail 1.9, forwarded mail's envelope sender is rewritten by
[postsrsd](https://github.com/roehling/postsrsd), so that it passes the
destination's SPF check instead of being rejected. See the "Sender
Rewriting Scheme (SRS)" section in `postfix/README.md` for background,
and for a concrete case (an archiver fed through `POSTFIX_ALWAYS_BCC`,
e.g. Piler) where an admin may prefer to turn it off.

To disable it:

1. Edit the module's `state/environment` file and set

       POSTFIX_SRS=0

1. Reload the Postfix container:

       systemctl --user reload postfix

Reloading is enough: it stops rewriting envelope senders right away.
The `postsrsd` process itself keeps running regardless (like the
Rspamd milter), since nothing in `main.cf` references it anymore.

To re-enable SRS, set `POSTFIX_SRS` line to `1` in `state/environment`,
then reload Postfix again:

    systemctl --user reload postfix

If you want to completely remove the `POSTFIX_SRS` line, a full postfix
restart is required instead.

## Configuration override for ClamAV unofficial signatures

Changes to `clamav-unofficial-sigs` configuration are volatile. When the
`clamav` container starts, the configuration is reset to the defaults of
the module image, and local configuration changes are lost.

To manage a persistent and custom `clamav-unofficial-sigs` configuration:

1. Edit the `state/environment` file and set the following variable

       CLAMAV_CUSCFG_VOLUME_FLAGS=Z

1. Restart the clamav container. The configuration is now mounted on a persistent volume, `clamav-cus-cfg`:

       systemctl --user restart clamav

1. Edit `/etc/clamav-unofficial-sigs/user.conf` as wanted:

       podman exec -ti clamav vi /etc/clamav-unofficial-sigs/user.conf

The `clamav-cus-cfg` volume is not included in the module backup: after a
restore, apply the custom configuration again. Module updates do not
change a persistent configuration: compare it with the defaults of new
module releases.

To switch back to the volatile configuration

1. Edit the variable line in `state/environment` (or remove it completely):

       CLAMAV_CUSCFG_VOLUME_FLAGS=O

1. Restart the clamav service. The custom changes are removed:

       systemctl --user restart clamav

Either in persistent or volatile mode, changes to the configuration are
picked up on the next `clamav-unofficial-sigs.timer` run.

To forcibly download new signatures, run:

    podman exec clamav download-sigs cus -F

## User impersonation

The username `vmail` is reserved and granted the *impersonate* privilege.
If the user database backend has a homonym `vmail` user, it is ignored.

Another module can obtain `vmail` credentials by invoking the action
`reveal-master-credentials`, provided it has been granted the `mailadm`
role.

## Public mailboxes

Subfolders of Vmail's INBOX are visible to all users under the Public
namespace.  Vmail's INBOX is initialized with a special `lookup`
permission granted to all authenticated users. To reset it run this
command:

    podman exec dovecot doveadm acl set -u vmail INBOX authenticated lookup

The `add-public-mailbox` action also creates a wildcard address with the
mailbox name, e.g. `sales@` for the `sales` mailbox, if the name is a
valid address local part. A name with spaces or other characters not
valid in an address gets no address: create one with `add-address`.

Public mailboxes are not limited by the default mailbox quota: the
`vmail` user has no quota. To limit the total size of public mailboxes,
for example to 10 GB:

1. Set the environment variable, with the value in MB (`0` means
   unlimited):

       runagent -m mail1 python3 -c 'import agent ; agent.set_env("DOVECOT_VMAIL_QUOTA_MB", "10240")'

1. Reload the Dovecot container:

       runagent -m mail1 systemctl --user reload dovecot

The `vmail` quota is enforced only if the mailbox quota is enabled.

## Services

1. Dovecot -- `dovecot.service`. See also dovecot/README.md
2. Postfix -- `postfix.service`. See also postfix/README.md
3. Rspamd -- `rspamd.service`. See also rspamd/README.md
4. Diffie-Hellman group generator `dhgen.service`. Starts at module boot,
   then every 15 days. See also `dhgen.timer`.
5. Freshclam signatures download -- `freshclam.service` (with timer)
6. ClamAV unofficial signatures download -- `clamav-unofficial-sigs.service` (with timer)
7. Obtain/Generate TLS certificates -- `get-certificate.service`

## Rspamd admin UI

To access the admin web UI of Rspamd point the browser to

    https://<mail host>/rspamd/

## Rspamd bulk Bayesian filter training

To efficiently train the Rspamd Bayesian filter plugin in an NS8
environment, use the `rspamc` wrapper command, which incorporates Rspamd's
authentication header logic.

To display the help output for the `rspamc-wrapper` command, run:

    # Display the help output for rspamc-wrapper
    runagent -m mail1 podman exec -i dovecot rspamc-wrapper --help

To train the filter with ham messages, specify the mailbox path relative
to Dovecot's working directory. For example, to train with messages from
`first.user`'s mailbox:

    # Read ham messages from an existing Maildir in the container
    runagent -m mail1 podman exec -i dovecot rspamc-wrapper learn_ham first.user/Maildir/cur

For a single spam file (e.g., in mbox format), use shell redirection to
pass the file through stdin. For example:

    # Train filter with spam messages in a single mbox file
    runagent -m mail1 podman exec -i dovecot rspamc-wrapper learn_spam < spamarchive.mbox

If you have multiple spam files in a directory on the host, copy them into
the container's filesystem using:

    # Copy directory and its contents into Dovecot's container, under /srv
    tar -c ./some-spamdir | runagent -m mail1 podman cp - dovecot:/srv

Note that `/srv/some-spamdir` is not mounted to a persistent volume, so
its contents are volatile and will be lost on the next container restart.
To train with messages from the container directory, run:

    # Train filter with spam messages in the volatile destination directory
    runagent -m mail1 podman exec -i dovecot rspamc-wrapper learn_spam /srv/some-spamdir

For best results, verify successful training by reviewing the Rspamd logs
or using diagnostic commands. Consult the Rspamd documentation for further
details.

## Reset Rspamd Bayes rule database

Rspamd's Bayes data lives in the `rspamd-redis` Podman volume, accessible
from a Redis Unix socket.

Assuming `mail1` is the Mail module ID, access the `rspamd` container
shell with:

    runagent -m mail1 podman exec -ti rspamd ash -l # Enter rspamd shell

From the `rspamd` container shell run these commands:

    # Create a snapshot of current Redis DB:
    redis-cli -s /run/redis/persistent.sock --rdb \
        /var/lib/redis/persistent.rdb_bak_$(date +%Y%m%d-%H%M%S)
    # Remove Redis keys used by Bayes rules:
    (
        redis-cli -s "/run/redis/persistent.sock" --scan --pattern 'RS_*' --count 1000
        redis-cli -s "/run/redis/persistent.sock" --scan --pattern 'BAYES_*' --count 1000
        redis-cli -s "/run/redis/persistent.sock" --scan --pattern 'learned_*' --count 1000
        echo RS
    ) | xargs -r redis-cli -s "/run/redis/persistent.sock" unlink
    exit # Exit rspamd shell

Check the learn count with Dovecot's `rspamc-wrapper` command:

    runagent -m mail1 podman exec -ti dovecot rspamc-wrapper stat

Refer to previous section for bulk Bayesian filter training instructions.

Example procedure that restores the Redis DB snapshot (optional):

    runagent -m mail1 # Enter mail1 environment
    systemctl --user stop rspamd
    pushd "$(podman volume inspect rspamd-redis --format '{{.Mountpoint}}')"
    ls -l persistent.rdb_bak_* # Find the correct snapshot timestamp
    chown -v --reference persistent.rdb persistent.rdb_bak_20261020-102030
    mv -v persistent.rdb_bak_20261020-102030 persistent.rdb
    popd
    systemctl --user start rspamd
    exit # Exit mail1 environment

Use a similar procedure to purge the `rspamd-redis` volume from unused
snapshots, since the volume is included in the module backup set.

## Rspamd plugin for Spamhaus DQS

Accessing public Spamhaus DNS Blocklists (DNSBLs) is subject to a [fair-use policy](https://www.spamhaus.org/blocklists/dnsbl-fair-use-policy/) and may not work from certain networks (i.e. [Hetzner](https://www.spamhaus.org/resource-hub/email-security/query-the-legacy-dnsbls-via-hetzner/)).

Spamhaus’ Data Query Service (DQS) is the alternative protocol, implemented with an [Rspamd 3.x plugin](https://github.com/spamhaus/rspamd-dqs?tab=readme-ov-file#installation-instructions), that provides similar functionality with better performance, and requires a registered token.

To enable the Spamhaus DQS plugin, a [Spamhaus account](https://www.spamhaus.com/data-access/free-data-query-service/) is required to get a DQS token/key.

Edit the module's `state/rspamd.env` file by adding the following line:

    RSPAMD_dqs_token=<MY_DQS_KEY>

Restart the Rspamd container:

    systemctl --user restart rspamd

To disable the plugin, just remove the RSPAMD_dqs_token variable from the `state/rspamd.env` file and restart the affected service.

## Rspamd block rules

Following block rule configuration files are available in the Rspamd UI configuration tab:

- Exact domain: `/var/lib/rspamd/block_sender_domain.map`
  - Examples: `domain.tld`, `nethserver.org`
- Domain suffix: `/var/lib/rspamd/block_sender_domain_suffix.map`
  - Examples: `.domain.tld`, `.org`
- Sender mail address: `/var/lib/rspamd/block_sender.map`
  - Examples: `user@domain.tld`, `support@nethserver.org`

Rspamd refuses to save a completely empty map: to remove all the entries
of a map, leave a single empty line.

## Rspamd allow rules

Allow rules are managed by the module UI, in the Filter > Bypass rules
page. The module UI saves each rule through the Rspamd API, in one of the
following map files. The same files are also available in the Rspamd UI
configuration tab:

- Sender mail address: `/var/lib/rspamd/bypass_sender.map`
  - Examples: `user@domain.tld`, `newsletter@nethserver.org`
- Sender domain: `/var/lib/rspamd/bypass_sender_domain.map`
  - Examples: `domain.tld`, `nethserver.org`
- Recipient mail address: `/var/lib/rspamd/bypass_recipient.map`
  - Examples: `user@domain.tld`
- Recipient domain: `/var/lib/rspamd/bypass_recipient_domain.map`
  - Examples: `domain.tld`
- Client IP address: `/var/lib/rspamd/bypass_ip.map`
  - Examples: `192.168.1.10`, `10.0.0.0/8`

Sender rules match both the SMTP envelope sender (`MAIL FROM`) and the
MIME `From` header. This way, newsletters sent through a relay service
are recognized. Block rules match only the SMTP envelope sender.

By default, a matching allow rule accepts the message and skips any
further check, antivirus included. Set `RSPAMD_bypass_score` to a
negative number to add a ham score instead and keep the other checks
running. See [rspamd/README.md](rspamd/README.md) for details.

## Rspamd rate limit for authenticated users

A stolen password is often used to send large amounts of spam through
the mail server. The rate limit restricts how many messages each
authenticated user can send. Mail received from other servers is not
affected. The feature is disabled by default.

To enable it, edit the module's `state/rspamd.env` file and set the
maximum number of messages per hour, per user. For example:

    RSPAMD_RL_HOURLY=300

Then apply the change:

    systemctl --user reload rspamd

A user can send a burst of `RSPAMD_RL_HOURLY / 12` messages (5 minutes
of messages) at once, then `RSPAMD_RL_HOURLY` messages per hour. For
example, with `RSPAMD_RL_HOURLY=300` a user that sends without pause gets
25 messages accepted at once, then one every 12 seconds.

Messages over the limit get a temporary error (`451 Sending rate limit
exceeded, try again later`). Mail servers and applications that send
through an authenticated account queue the message and retry later, so
it is delivered with a delay. Mail clients show the error and keep the
message in the outbox. Messages refused by the limit do not count. A
message counts once, regardless of the number of recipients.

The following map files list one user name per line. Changes are
applied automatically within a minute. When the rate limit is enabled,
the files are also available in the Rspamd UI configuration tab: to
fill them before enabling the rate limit, edit them inside the `rspamd`
container, for example with `podman exec -ti rspamd vi
/var/lib/rspamd/ratelimit_exempt.map`. To empty a list, leave a single
empty line, as Rspamd refuses to save a completely empty map.

- Users never limited: `/var/lib/rspamd/ratelimit_exempt.map`
- Users that legitimately send more messages (newsletters, scanners,
  applications): `/var/lib/rspamd/ratelimit_bulk.map`. Their limit is
  `RSPAMD_RL_BULK_HOURLY` messages per hour, with the same burst formula.
  If it is not set, the default is 10 times `RSPAMD_RL_HOURLY`.

Rspamd logs each refused message with the user name and the
`RATELIMIT_EXCEEDED` symbol. To disable the rate
limit, remove `RSPAMD_RL_HOURLY` from `state/rspamd.env` and reload the
service.

## Service discovery

Another module can discover IMAP and SUBMISSION endpoints by looking up
the following Redis key pattern:

- `KEYS module/mail[1-9]*/srv/tcp/imap`
- `KEYS module/mail[1-9]*/srv/tcp/submission`

Returned key type is HASH, with the the following items:

| key    | value example   | description |
| ------ | --------------- | ----------- |
| `host` | 10.5.4.1        |             |
| `port` | 143             | for IMAP    |
| `node` | 1               | the node identifier where the service is located |
| `user_domain` | nethserver.test | name of user domain (LDAP protocol only)  |
| `uuid` | 35457a5f-b0c1-421f-86f3-81df090df818 | module instance universal identifier |

When settings change, the `mail-settings-changed` event is published. Payload format is

```json
{
  "reason": "configure-module",
  "module_id": "mail1",
  "module_uuid": "35457a5f-b0c1-421f-86f3-81df090df818",
  "node_id": 1
}
```

The event reason reflects the action name that raises the event.

## Uninstall

To uninstall the instance:

    remove-module --no-preserve mail1

## Running tests locally

This module uses the NS8 standard testing infrastructure. For instructions on how to run the test suite locally, refer to the [Running tests locally](https://github.com/NethServer/ns8-github-actions/blob/v1/README.md#running-tests-locally) section of the ns8-github-actions repository.

## Migration from nethserver-mail (NS7)

The NS7 migration tool (`nethserver-ns8-migration` RPM) transfers the
Email app configuration and mailboxes data. It invokes the `import-module`
action, which implements the conversion procedure from NS7 to NS8 format.

Migration notes:

1. SMTP/IMAP user name. Any `@domain` suffix is ignored, only the user
   name is considered.

1. Mail storage. The user `@domain` suffix was removed in NS8. Mailbox
   paths are renamed from the old `user@domain` form to new `user`. ACLs
   and shared-mailboxes.db files are fixed accordingly.

1. "Full control" ACLs now includes the "delete" permission. Granted ACLs
   are upgraded as necessary.

1. `root` user. Even if in NS8 a **root user does not exist**, its mailbox
   contents are transferred. For additional security the `root` mailbox is
   disabled (see the `set-mailbox-enabled` action). It is possible to
   access its contents by either configuring it as shared, or by creating
   a "root" user in the LDAP database with a new, secure password, and
   enabling its mailbox.

1. Quota temporarily unavailable. The new "quota count" Dovecot backend is
   used. Large mailboxes need a while to reindex the quota size. During
   reindexing, quota information is not available and the following
   message is logged:

       quota-count: Ongoing quota calculation blocked

1. Filter settings are migrated. Filter bypass rules and Postfix
   `mynetworks` setting are converted and imported from the following
   e-smith DB props: `postfix/AccessBypassList`, `rspamd/SenderWhiteList`,
   `rspamd/RecipientWhiteList`.

1. New Full Text Search (FTS) engine Flatcurve. Old FTS indexes are
   excluded from the migration. Refer to **Full Text Searche (FTS)**
   section below.

## Full Text Search (FTS)

The default configuration enables full-text search over mail headers and
body. To keep the FTS index size small, only exact-word tokens are indexed
by default.

To enable complete substring searches, the indexes must be rebuilt, which
significantly increases disk space usage.

### Enable FTS substring search

It is advisable to run this procedure outside of working hours because
mailbox reindexing has high system resource demands.

Edit the module's `state/environment` file by adding the following line:

    DOVECOT_FLATCURVE_SUBSTRING_SEARCH=yes

Reload the Dovecot container:

    systemctl --user reload dovecot

Open a shell in the Dovecot container:

    podman exec -ti dovecot ash -l

Calculate the size of the current FTS indexes (in MB):

    find . -type d -name fts-flatcurve -print0 | xargs -r -0 -- du -m | awk '{ tot += $1 } ; END { print tot }'

Remove existing `fts-flatcurve` directories:

    find . -type d -name fts-flatcurve -exec rm -rf '{}' \;

To rebuild the search indexes in bulk, run the following command during
system idle time:

    nice doveadm index -A -q '*'

### Disable FTS indexer

To reduce the size of the user's mailbox, you may prefer to disable the Flatcurve Indexer plugin.

Edit the module's `state/environment` file by adding the following line:

    DOVECOT_FLATCURVE_ENABLED=no

Reload the Dovecot container:

    systemctl --user reload dovecot

## UI translation

Translated with [Weblate](https://hosted.weblate.org/projects/ns8/).

To setup the translation process:

- add [GitHub Weblate app](https://docs.weblate.org/en/latest/admin/continuous.html#github-setup) to your repository
- add your repository to [hosted.weblate.org](https://hosted.weblate.org) or ask a NethServer developer to add it to ns8 Weblate project
