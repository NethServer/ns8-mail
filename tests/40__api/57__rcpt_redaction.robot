*** Settings ***
Documentation    X-Spamd-Result must not show the envelope recipients,
...              otherwise BCC recipients can read each other.
Resource    ../api.resource

*** Keywords ***
Scan message for two recipients
    # 192.0.2.10 is not in local_addrs, so milter_headers adds X-Spamd-Result
    ${out}    ${err}    ${rc} =    Execute Command
    ...    printf '%s\\n' 'From: <sender@example.org>' 'To: <sender@example.org>' 'Subject: BCC test' '' 'Test message' | runagent -m ${MID} podman exec -i rspamd sh -c 'rspamc -h 127.0.0.1:11333 --password="$RSPAMD_adminpw" -F sender@example.org -r alice@domain.test -r bob+secret@domain.test -i 192.0.2.10 --mime'
    ...    return_rc=True    return_stderr=True
    Should Be Equal As Integers    ${rc}    0    rspamc failed: ${err}
    Should Not Contain    ${out}    alice@domain.test
    Should Not Contain    ${out}    bob@domain.test
    Should Not Contain    ${out}    secret
    RETURN    ${out}

*** Test Cases ***
Envelope recipients are hidden in X-Spamd-Result
    ${out} =    Scan message for two recipients
    Should Contain    ${out}    FORGED_RECIPIENTS
    Should Contain    ${out}    TAGGED_RCPT

Envelope recipients are hidden when a bypass rule matches
    Run task    module/${MID}/add-bypass-rule    {"type":"email","direction":"to","value":"bob@domain.test"}    decode_json=${FALSE}
    ${out} =    Scan message for two recipients
    Should Contain    ${out}    BYPASS_RECIPIENT
    [Teardown]    Run task    module/${MID}/remove-bypass-rule    {"type":"email","direction":"to","value":"bob@domain.test"}    decode_json=${FALSE}
