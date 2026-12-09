# add-bypass-rule input Schema

```txt
http://schema.nethserver.org/mail/add-bypass-rule.json
```

Add bypass rule

| Abstract            | Extensible | Status         | Identifiable            | Custom Properties | Additional Properties | Access Restrictions | Defined In                                                               |
| :------------------ | :--------- | :------------- | :---------------------- | :---------------- | :-------------------- | :------------------ | :----------------------------------------------------------------------- |
| Can be instantiated | No         | Unknown status | Unknown identifiability | Forbidden         | Allowed               | none                | [add-bypass-rule.json](mail/add-bypass-rule.json "open original schema") |

## add-bypass-rule input Type

merged type ([add-bypass-rule input](add-bypass-rule.md))

all of

* [Bypass rule](mail-defs-bypass-rule.md "check type definition")

## add-bypass-rule input Examples

```json
{
  "value": "9.9.9.9",
  "type": "ip",
  "direction": "to"
}
```

```json
{
  "value": "importantclient@domain.com",
  "type": "email",
  "direction": "from"
}
```
