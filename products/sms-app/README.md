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
| [`kb/03-scheduled-sms-send-timing.md`](kb/03-scheduled-sms-send-timing.md) | Sending from automation: a dateless Scheduled SMS sends immediately and is **deleted**; with `Scheduled_Time__c` + `Next_SMS_Send_Date__c` it's kept and linked. Also: `ContextId__c` marks a button-tap reply |

## Utilities (our add-ons around the package)

See [`utilities/README.md`](utilities/README.md). Current: [Smart Retry + Utility Fallback](utilities/smart-retry-utility-fallback/README.md) for WhatsApp error 131049 (prototype in `--dev-utkarsh--`; it has an open clash with the "no code inside package saves" rule).

Report XML gotchas for custom report types are in `products/callanchor/kb/03-troubleshooting.md`. They apply to SMS History reports too.
