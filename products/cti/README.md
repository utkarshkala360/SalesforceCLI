# 360 CTI

360 CTI is our Computer Telephony Integration app, built natively on Salesforce as a managed package. It connects a telephony provider (India: Teleforce, SIP; international numbers are a separate module) to Salesforce. Agents make and receive calls from a softphone in the utility bar, and every call is logged as a Call Log and Task. Admins configure routing (User Config, Call Routing, IVR), voicemail, recordings, AI transcripts and call monitoring. Around it we usually build reports on Call Logs, flows on Call Log fields (for example Key Press), and record-page setup (Click to Dial, Power Dial).

| | |
| --- | --- |
| Namespace | `tdc_360CTI` (managed package). Main object: `tdc_360CTI__Call_Log__c` |
| Package / version | 360 CTI (India). KB written from the user guide covering package version 1.36 (Sept 2026 edition, incl. Release Notes 1.34 additions) |
| Customers using it | Task layouts reference `tdc_360CTI__Call_Log__c` in: dev-shalu, prod-elegant-altima, prod-kohinoor-pune, prod-wunderbar, sandbox-elegant-altima, sandbox-runwal (checked 2026-12-28 with `grep -rl tdc_360CTI customers`; a layout reference proves the package is installed, not that it is in active use) |
| Support | care@360smsapp.com · +91 806 902 7849. Options marked "Enabled on request" are switched on by 360 CTI Support |
| Skill | — |

Source document: `360_CTI_User_Guide_India_Sept2026_Updated.pdf` (proprietary; not stored in the repo). The KB paraphrases it for internal use.

## Rules in this repo

These add to `critical-instructions/`.

| The guide says / the package does | Do this here |
| --- | --- |
| Some features need a custom field with a fixed name or label: `DNC__c` (checkbox, Do Not Call on custom objects), a field labelled **Call Disposition** (record-specific dispositions), a **Sticky Agent** Text Area field, a Date/Time **Schedule Date Time** field on Call Log | The package looks these up by name, so the field naming rule in `objects-and-fields.md` (`<Feature>_<Purpose>__c`) can't apply. Use the name the package expects; confirm the exact API name with 360 CTI Support if the guide only gives a label. Still add `description` and `inlineHelpText`, and grant the field in a feature permission set |
| My CTI Setup → Mobile Number: removing or changing it **deletes or updates the user's calling agent at the provider** | Treat a change to this value as a prod data change with an external side effect. Never blank it in a bulk load or cleanup. Query and back up current values first, and confirm with the user |
| CTI writes Call Logs and Tasks on every call; Link Unknown Call creates Leads or Accounts/Contacts; Missed Call Number creates Tasks | Before adding a flow or trigger on Task, Lead, Contact or `tdc_360CTI__Call_Log__c`, remember that CTI inserts and updates these records constantly. Follow the zero-side-effects rule; never trigger outbound messages on any Call Log update without ISCHANGED-style entry conditions |
| Many behaviours are switched by custom setting records (`Disable_Notify`, `ShowAllVoicemails`, `Display_Storage_Message`, …) | Changing a custom setting record in prod is a data change: query the current value, confirm with the user, log what you changed. See [`kb/05-settings-and-toggles.md`](kb/05-settings-and-toggles.md) |
| Do Not Call (`DNC__c` or the record's DNC checkbox) blocks calls from CTI org-wide | Never clear DNC flags in a data operation without explicit confirmation |
| The guide suggests building a flow on the Key Press or Call Destination field | Allowed, but it is a record-triggered flow on a managed object: follow `flows.md` (description, entry conditions) and the prod side-effect audit |

## Knowledge base

| File | Covers |
| --- | --- |
| [`kb/01-overview-and-setup.md`](kb/01-overview-and-setup.md) | How calls work (PSTN vs VoIP), prerequisites, softphone, My CTI Setup, upgrade notes, CTI Setup reference (User Config, Object Setup, General Settings), admin how-tos |
| [`kb/02-calling.md`](kb/02-calling.md) | Outgoing and incoming calls, call-ended screen, transfer, Do Not Call, dispositions, scheduled calls, Power Dial, Calling List, Experience Cloud, screen flow pop-up |
| [`kb/03-routing-ivr-voicemail.md`](kb/03-routing-ivr-voicemail.md) | User Config routing, group mechanisms, sticky agent, last communicator, missed call number, Call Routing, IVR (Validate, keyword routing), voicemail, Outbound IVR Flow, Voice Broadcast |
| [`kb/04-recordings-ai-monitoring-reporting.md`](kb/04-recordings-ai-monitoring-reporting.md) | Recordings and download access, storage alerts, AI transcripts (OpenAI / Sarvam), AI fields, Call Monitoring, Call Log reporting fields |
| [`kb/05-settings-and-toggles.md`](kb/05-settings-and-toggles.md) | Custom setting records and "Enabled on request" options: names and what they do |
| [`kb/06-troubleshooting-and-limits.md`](kb/06-troubleshooting-and-limits.md) | Symptom → cause → fix, known limitations |

## Per-customer files

- Metadata: `customers/<customer>/main/default/`
- Notes: `customers/<customer>/docs/cti/`
- Working files (git-ignored): `workspace/<customer>/cti/`
