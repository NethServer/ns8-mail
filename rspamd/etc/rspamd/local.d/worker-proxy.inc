#
# Milter proxy -- https://rspamd.com/doc/workers/rspamd_proxy.html
#
# There is only one scanner upstream: a retry cannot select another one
# and makes the proxy crash (rspamd/rspamd#6333). Fail the message at
# once with a temporary error instead.
max_retries = 1;
