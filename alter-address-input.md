# alter-address input Schema

```txt
http://schema.nethserver.org/mail/alter-address-input.json
```

Alter a mail address

| Abstract            | Extensible | Status         | Identifiable            | Custom Properties | Additional Properties | Access Restrictions | Defined In                                                                       |
| :------------------ | :--------- | :------------- | :---------------------- | :---------------- | :-------------------- | :------------------ | :------------------------------------------------------------------------------- |
| Can be instantiated | No         | Unknown status | Unknown identifiability | Forbidden         | Allowed               | none                | [alter-address-input.json](mail/alter-address-input.json "open original schema") |

## alter-address input Type

merged type ([alter-address input](alter-address-input.md))

all of

* [Mail address change request](mail-defs-mail-address-change-request.md "check type definition")

## alter-address input Examples

```json
{
  "atype": "domain",
  "local": "info",
  "domain": "mydom.test",
  "description": "Changed description of info@mydom.test"
}
```
