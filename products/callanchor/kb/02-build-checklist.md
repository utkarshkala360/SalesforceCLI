# 02 · Build checklist (new customer or change)

## Before writing code

- [ ] Read `customers/<customer>/CLAUDE.md`, and check whether the customer already has a webhook class and which generation it is (see the table in `../README.md`).
- [ ] **Prod: list everything that fires on the objects the webhook writes.** That means Lead, Opportunity, Contact and Task flows, Apex triggers (including managed `tdc_tsw` and `tdc_360CTI`), workflow rules, assignment rules and drip campaigns. Some orgs send e-mail or WhatsApp on *any* update with no ISCHANGED check (Wunderbar), so a webhook field update can re-send customer messages.
- [ ] Put risky updates to existing records behind an off-by-default setting (Custom Metadata or Custom Setting).
- [ ] Find out who will connect the app (`01-how-it-works.md`), and plan to give that user the permission set.

## Fields and permission set

- [ ] Fields follow `Call_Anchor_<Purpose>__c`, with a description and the narrowest type. `Call_Anchor_Call_Id__c` on Task is the key for de-duplication and recordings.
- [ ] The permission set grants only the new fields and classes. **List activity fields as `Task.X` and `Event.X`.** `Activity.X` works on the first deploy, then a redeploy reports success while wiping every Task/Event field permission.
- [ ] After a permission set deploy, verify: `SELECT SobjectType, COUNT(Id) FROM FieldPermissions WHERE Parent.Name = '<Permset>' GROUP BY SobjectType`.

## Agent → owner mapping

- [ ] Reuse the kit in `customers/--dev-utkarsh--/main/default/`: `User.Call_Anchor_Phone__c` (Phone), permission set `Call_Anchor_Phone_Access`, list view `Call_Anchor_Phone_Mapping`.
- [ ] Reference matcher: `findAgentUserByPhone` in `customers/prod-rudra-motors/.../CallAnchorWebService.cls` (last 10 digits, active users, oldest wins, then fallback).
- [ ] **Deploy the User field before any Apex that references it.** Deploying them together fails tests ("fields being inaccessible on Sobject User", "Variable does not exist: tmpVar1").
- [ ] Assign `Call_Anchor_Phone_Access` to the CLI admin user before setting values, or the API says "No such column".
- [ ] The User layout isn't in the kit: retrieve the org's User layout and add the field to "Additional Information" only.

## Task record types

- [ ] If Task gets record types (Call vs follow-up), create a record type for **every** kind of Task the code inserts and set `RecordTypeId` explicitly. A record type granted through a permission set becomes the silent default for inserts without `RecordTypeId` (seen on Shalu Dev: follow-ups came out as `Call`).

## Tests

- [ ] `@TestSetup` creates a System Administrator user and assigns the feature permission set, inside `System.runAs(new User(Id = UserInfo.getUserId()))` to avoid mixed DML.
- [ ] Every test body runs in `System.runAs(runner())`. Without this, prod tests fail with "No such column" on new fields even for the deploying admin; a sandbox can pass only because its admin already had FLS. Reference: `customers/prod-elegant-altima/main/default/classes/LeadCallLogWebhookServiceTest.cls`.
- [ ] Cover duplicate call ids, no match, multiple matches, unknown agent, 200-record bulk, bad JSON.

## Deploy

- [ ] `--source-dir customers/<customer>/...` only, with `--test-level RunSpecifiedTests --tests <TestClass>`.
- [ ] Order: fields → permission set (+ assign to the connecting user and the CLI user) → Apex → LWC → layouts and FlexiPages.
- [ ] Afterwards, retrieve the deployed class and diff it against the customer's file. Then send a test webhook and check the Task, owner, follow-up and recording.
- [ ] Flows on Wunderbar prod deploy as inactive drafts. Activate them via Tooling `FlowDefinition` before deploying code that depends on them.

## Reports and dashboards

- Call log reports are Task-based (`reports/CallAnchor/CA_*`). Templates: prod-wunderbar, prod-manish-minerals. Read the customer's Call Anchor class first, then follow `05-reports-and-dashboards.md` (standard pack, definitions, build steps).
- Report XML gotchas (column tokens, buckets, matrix columns): see `03-troubleshooting.md`.
