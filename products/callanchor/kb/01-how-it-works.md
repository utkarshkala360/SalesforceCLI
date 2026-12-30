# 01 · How Call Anchor talks to Salesforce

## Webhook

- The app POSTs one JSON payload per call to an Apex REST resource in the customer org (usually `/services/apexrest/CallAnchorWebhook/`).
- The payload includes the call id, call type, agent number, customer number, duration, disposition fields and a `recordingUrl` (which redirects to S3).
- Our class matches the customer number to a record (Lead / Opportunity / Contact, per customer), finds the agent's Salesforce user, writes a closed Task for the call and, when the disposition asks for one, an open follow-up Task.
- Every Task of one call carries `Call_Anchor_Call_Id__c`. The same call id arriving again updates the existing Task; it doesn't create a duplicate.

## Call types

The app sends one of four call types (`Call_Anchor_Call_Type__c`: `Outgoing`, `Incoming`, `Missed`, `Rejected`).

- **Missed:** an incoming call the agent did not pick up. Either it rang out, or the caller hung up before it stopped ringing.
- **Rejected:** an incoming call the agent explicitly declined.

Both are incoming calls with no talk time and no recording. The standard `CallType` mapping for them differs per customer (see `05-reports-and-dashboards.md`), so report on `Call_Anchor_Call_Type__c`.

## Which user it runs as

- The Call Anchor External Client App uses authorization code + PKCE (`permittedUsersPolicyType = AllSelfAuthorized`, no client-credentials user).
- The webhook therefore runs as **the user who clicked "Connect Salesforce" in the Call Anchor app**. Find them with `SELECT User.Name FROM OauthToken WHERE AppName = 'CallAnchor'`.
- That user needs the webhook permission set (field access to the `Call_Anchor_*` fields). Classes run in user mode, so a missing permission shows as "No such column" or a 500.
- Deactivating that user revokes the token, and refresh tokens expire after 365 days. Have a long-lived customer admin do the Connect, not a 360 consultant. Who created the ECA doesn't matter.

## Recordings

- The app uploads the recording (`.m4a`; sometimes AMR, decoded in the browser by `callAnchorAmrDecoder`) into Salesforce Files itself, as its connected user, about 1–5 seconds after the webhook. It attaches the File to **one** Task of the call.
- **Never download `recordingUrl` in Apex.** It would duplicate every recording. (A Queueable that did this was built for Runwal in Oct 2026 and removed.)
- To show the recording on every Task or record of the call:
  - **Preferred, read-side:** `CallAnchorRecordingController.getRecordings()` also reads Files on sibling Tasks with the same `Call_Anchor_Call_Id__c`, with sharing enforced. Nothing changes org-wide. Used on Wunderbar prod.
  - Older, write-side: `CallAnchorRecordingLinker` + a ContentDocumentLink trigger shares the File with all sibling Tasks (sandbox-runwal). Avoid it in prod: it is an org-wide trigger on file uploads.
- How the app picks which Task gets the File isn't documented. It is probably driven by the Id-like keys in the webhook response (`bookingTaskId`, `activityId`, `recordId`). Keep those keys stable.

## Response contract

- Never rename keys that the app or the customer's other systems already read.
- Shape the app asked for (Wunderbar prod, Dec 2026): `{"id": <call Task Id>, "log": [...], "related_ids": {"recordId", "followUpId", "activityId"}, "success": true}`, keys in that order. The app reads the call Task from the top-level `id`.
- Apex `JSON.serialize(Map)` doesn't keep insertion order. When key order matters, build the body with `JSONGenerator`, and write null values with `writeNullField`: `writeObjectField(key, null)` throws.
- Config-driven skips should return 2XX. The app retries non-2XX responses at 15 min, 1 h and 4 h.
- For the planned package contract, see `04-managed-package.md`.
