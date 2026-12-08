# SMS App (TextSMS / WhatsApp)

A managed package for SMS and WhatsApp messaging from Salesforce: sending, message history (`tdc_tsw__Message__c`, the "SMS History" report type), sender numbers per user, and reports. We don't build the package. We debug access issues and build reports and automation around it in customer orgs.

| | |
| --- | --- |
| Namespace | `tdc_tsw` |
| Customers using it (with our metadata) | `customers/prod-wunderbar` (WhatsApp report pack `WA_*`), `customers/prod-century-real-estate` |

## Rules in this repo

- **No code inside the package's own saves.** Don't add triggers, before-save flows or other automation on package objects such as `tdc_tsw__Message__c`. A failure or limit hit in our code would roll back the package's insert and lose message logs, and trigger order with package triggers isn't guaranteed. Read-side or scheduled designs only. State the capacity and write-count trade-off before proposing one.
- Prod: confirm with the user before each seat, permission set or data change.

## Knowledge base

| File | Covers |
| --- | --- |
| [`kb/01-access-debug.md`](kb/01-access-debug.md) | "User can't see the SMS/WhatsApp report or app": checklist and fix |
| [`kb/02-design-notes.md`](kb/02-design-notes.md) | What we tried around the package (Wunderbar "Source Name") and why it was rolled back |

Report XML gotchas for custom report types are in `products/callanchor/kb/03-troubleshooting.md`. They apply to SMS History reports too.
