# remove-address input Schema

```txt
http://schema.nethserver.org/mail/remove-address-input.json
```

Remove a mail address

| Abstract            | Extensible | Status         | Identifiable            | Custom Properties | Additional Properties | Access Restrictions | Defined In                                                                         |
| :------------------ | :--------- | :------------- | :---------------------- | :---------------- | :-------------------- | :------------------ | :--------------------------------------------------------------------------------- |
| Can be instantiated | No         | Unknown status | Unknown identifiability | Forbidden         | Allowed               | none                | [remove-address-input.json](mail/remove-address-input.json "open original schema") |

## remove-address input Type

merged type ([remove-address input](remove-address-input.md))

all of

* [Mail address change request](mail-defs-mail-address-change-request.md "check type definition")

## remove-address input Examples

```json
{
  "atype": "domain",
  "local": "sales",
  "domain": "mydom.test"
}
```
