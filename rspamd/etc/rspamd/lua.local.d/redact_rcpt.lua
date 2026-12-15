-- These symbols put envelope recipients (addresses or tags) in their
-- options. milter_headers copies the options into X-Spamd-Result, so every
-- recipient could read the other ones, BCC included. Upstream has no option
-- to hide them: https://github.com/rspamd/rspamd/issues/4788
local rcpt_revealing_symbols = {
  'FORGED_RECIPIENTS',
  'TAGGED_RCPT',
  'BYPASS_RECIPIENT',
  'BYPASS_RECIPIENT_DOMAIN',
}

rspamd_config:register_symbol({
  name = 'REDACT_RCPT_OPTIONS',
  type = 'postfilter',
  -- bypass rules set an accept pre-result, which skips plain postfilters
  flags = 'empty,nostat,ignore_passthrough',
  callback = function(task)
    for _, sym in ipairs(rcpt_revealing_symbols) do
      local res = task:get_symbol(sym)
      if res then
        local score = res[1].score
        task:remove_result(sym)
        task:insert_result(sym, 1.0)
        -- insert_result applies the configured weight, restore the real score
        task:adjust_result(sym, score)
      end
    end
  end,
})
