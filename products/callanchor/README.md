# Call Anchor

Call Anchor is a mobile call-tracking app. After each call it sends a webhook to Salesforce. Our Apex logs the call as a Task on the matched Lead, Opportunity or Contact, creates follow-up Tasks, and shows the recording on the record. Most customers have their own webhook class in their folder. A unified managed package is being built for new customers.

| | |
| --- | --- |
| Namespace | none in customer orgs today (custom code per customer); planned managed package `x360_callanchor` |
| Package repo | `../sf_package_call_anchor` (design: `docs/DESIGN.md`, setup: `docs/SETUP.md`); Dev Hub alias `callanchor-devhub` |
| Customers using it | see [Customers](#customers) |
| Reusable kit | `customers/--dev-utkarsh--/main/default/` (User phone mapping field, permission set, list view; webhook and player versions) |

## Rules in this repo

These add to `critical-instructions/`; they come from incidents on Call Anchor work.

- `CallAnchorWebService`, `CallAnchorWebhookService` and `CallAnchorRecordingController` exist in many customer folders with different code. Deploy only with `--source-dir customers/<customer>/...`, then retrieve and diff against that customer's file. (A manifest deploy once pushed Giftedson's webhook to Runwal.)
- Never download `recordingUrl` in Apex. The app uploads the recording File itself. See `kb/01-how-it-works.md`.
- Prefer the read-side recording approach (the controller reads Files on sibling Tasks) over a ContentDocumentLink trigger.
- Never rename keys in the webhook response. The app relies on them.
- Permission sets list activity fields as `Task.X` and `Event.X`, never `Activity.X`.
- Tests on new fields `System.runAs` a user holding the feature permission set.
- Before creating or changing Call Anchor reports or dashboards, read that customer's Call Anchor class end to end. Note which objects it links calls to, which Task and parent fields it writes, how it stores follow-ups and who owns the Tasks. Build the reports from those notes, not from another customer's template. See `kb/05-reports-and-dashboards.md` §0.

## Knowledge base

| File | Covers |
| --- | --- |
| [`kb/01-how-it-works.md`](kb/01-how-it-works.md) | Webhook flow, which user it runs as, recordings, response keys |
| [`kb/02-build-checklist.md`](kb/02-build-checklist.md) | New customer or change: fields, permission set, record types, agent mapping, tests, deploy order, prod checks |
| [`kb/03-troubleshooting.md`](kb/03-troubleshooting.md) | Symptom → cause → fix |
| [`kb/04-managed-package.md`](kb/04-managed-package.md) | Decisions for the `x360_callanchor` package (for new customers) |
| [`kb/05-reports-and-dashboards.md`](kb/05-reports-and-dashboards.md) | Standard report pack and dashboard: field map, metric definitions, key reports, layout, build steps |

## Customers

| Component | Customer folders |
| --- | --- |
| `CallAnchorWebhookService` (newer webhook, `/CallAnchorWebhook/*`) | prod-elegant-altima, prod-elephantine, prod-kohinoor-pune, prod-wunderbar, sandbox-govche, sandbox-naiknavare, sandbox-wunderbar, dev-shalu, --dev-utkarsh-- |
| `CallAnchorWebService` (older webhook) | prod-manish-minerals, prod-rudra-motors, sandbox-manish-minerals, sandbox-rudra-motors, sandbox-runwal, dev-giftedson, --prod-hr-org-- |
| `CallAnchorWebServiceRuparel` | prod-ruparel |
| `LeadCallLogWebhookService` (`/LeadCallLogWebhook/*`) | prod-elegant-altima (not in the folder or the org's ApexClass list on 2026-12-10; Elegant uses `CallAnchorWebhookService`) |
| `CallAnchorRecordingController` + `callAnchorTaskPlayer` LWC | prod-wunderbar, prod-etha-realty, prod-elephantine, sandbox-runwal, sandbox-wunderbar, sandbox-naiknavare, dev-shalu, --dev-utkarsh-- |
| `CallAnchorRecordingLinker` + `CallAnchorFileLinkTrigger` (older, trigger-based) | sandbox-runwal |
| Call log reports / dashboards (`CallAnchor` folders) | prod-wunderbar, prod-manish-minerals, prod-elegant-altima (Lead-only variant, see `customers/prod-elegant-altima/docs/callanchor/reports.md`) |

This table was built from file names on 2026-12-04; re-check with `find customers -iname "*callanchor*"`.
