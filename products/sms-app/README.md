# SMS App (TextSMS / WhatsApp)

A managed package for SMS, WhatsApp and other messaging channels from Salesforce: one-to-one and bulk sending, message history (`tdc_tsw__Message__c`, the "SMS History" report type), templates, sender numbers per user, opt-out, drip campaigns, keyword surveys (iText), voice drops, phone verification and AI replies. We don't build the package. We debug access issues and build reports and automation around it in customer orgs.

| | |
| --- | --- |
| Packages | **360 SMS**, namespace `tdc_tsw` (the app). **SMS Add-On I**, namespace `x360I` (Meta template management, WhatsApp Personal sync). Usually both are installed |
| Versions seen | dev 1.323.12 / x360I 1.23 · Wunderbar prod 1.323.23 / x360I 1.26 (2026-12-30). Check `sf package installed list -o <alias>` per org |
| Customers using it (with our metadata) | `customers/prod-wunderbar` (WhatsApp report pack `WA_*`), `customers/prod-century-real-estate`, `customers/--dev-utkarsh--` (Smart Retry prototype) |

## Rules in this repo

- **No code inside the package's own saves.** Don't add triggers, before-save flows or other automation on package objects such as `tdc_tsw__Message__c`. A failure or limit hit in our code would roll back the package's insert and lose message logs, and trigger order with package triggers isn't guaranteed. Read-side or scheduled designs only. State the capacity and write-count trade-off before proposing one.
- Prod: confirm with the user before each seat, permission set or data change.
- **Package triggers run on standard objects** (Lead, Contact, Account, Opportunity, Case after insert/update; User before update). Active drip campaigns with `Event__c` isUpdated / isCreatedOrIsUpdate send messages when a record is updated. Before any bulk update in prod, run the drip query in [`kb/05-data-model.md`](kb/05-data-model.md#query-recipes) and report the result.
- Sender numbers (`tdc_tsw__SMS_APP_Number__c`) and package settings: change them through the package's setup pages, not by DML. Custom setting values (`tdc_tsw__SMSIncomingAlert__c`) are prod data changes: back up and confirm first.

## Knowledge base

| File | Covers |
| --- | --- |
| [`kb/01-access-debug.md`](kb/01-access-debug.md) | "User can't see the SMS/WhatsApp report or app": checklist and fix |
| [`kb/02-design-notes.md`](kb/02-design-notes.md) | What we tried around the package (Wunderbar "Source Name") and why it was rolled back |
| [`kb/03-scheduled-sms-send-timing.md`](kb/03-scheduled-sms-send-timing.md) | Sending from automation: a dateless Scheduled SMS sends immediately and is **deleted**; with `Scheduled_Time__c` + `Next_SMS_Send_Date__c` it's kept and linked. Also: `ContextId__c` marks a button-tap reply |
| [`kb/04-package-overview.md`](kb/04-package-overview.md) | The two packages, 15 modules + 2 add-on modules, apps, tabs, permission sets, **package triggers on Lead/Contact/Account/Opportunity/Case/User**, jobs, invocable actions for Flow, endpoints, providers |
| [`kb/05-data-model.md`](kb/05-data-model.md) | Every object by module: what it holds, key fields, record types, how they link (diagram), values seen in real data (status, source, error codes), report types, SOQL recipes |
| [`kb/06-field-reference.md`](kb/06-field-reference.md) | All 640 package fields with type, picklist values and package description. **Generated**: re-run `kb/scripts/field_reference.py "<org alias>"` after an upgrade |

## Utilities (our add-ons around the package)

See [`utilities/README.md`](utilities/README.md). Current: [Smart Retry + Utility Fallback](utilities/smart-retry-utility-fallback/README.md) for WhatsApp error 131049 (prototype in `--dev-utkarsh--`; it has an open clash with the "no code inside package saves" rule).

Report XML gotchas for custom report types are in `products/callanchor/kb/03-troubleshooting.md`. They apply to SMS History reports too.
