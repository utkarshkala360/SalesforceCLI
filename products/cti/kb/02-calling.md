# 02 · Calling (agents and the admin setup behind it)

Source: 360 CTI User Guide (India), Sept 2026, §5–9, §19.9.

## Outgoing calls (§5)

Ways to call: DialPad, Click to Dial on a record, Home tab (Outgoing/Incoming/Missed entries), Call Logs.

- Click to Dial is disabled until the softphone has loaded after a refresh ("Please wait while the softphone is loading…"). Clicks before that used to do nothing.
- DialPad: picking a different **From Number** during search now dials from that number.
- **Default caller number** (User Config) applies when a user has several numbers. **Sticky Caller** (a field on the record holding the number to call from) overrides it, so a customer always sees the same number. Sticky Caller ≠ Sticky Agent (incoming).
- Number labels (User Config › Label) help agents tell numbers apart.

### Call-ended screen (§5.3)

Agent picks a **Disposition**, fills description/required fields, clicks Save. A status icon on this screen lets the agent go Away/Offline before saving (works for all incoming and outgoing call types). During Power Dial or a Calling List an agent who is Away/Offline must go Online to place the next call.

### Scheduled calls (§5.5)

1. General Settings › Softphone Settings › **Softphone Pending Calls** = Pending CTI Tasks (follow-up tasks) *or* Pending Scheduled Calls (scheduled for today). Only one.
2. Create a Date/Time field (Schedule Date Time) on the Call Log object.
3. When an agent saves a call with a future date/time in that field, a schedule record is created and the call shows under Pending Calls on that day.

## Incoming calls (§6)

- VoIP: rings in the softphone; Accept/Decline. PSTN: pop-up in softphone, ring on mobile; answer on mobile. Pop-up shows Object, Call From, Call To and up to 5 admin-chosen fields (Object Setup › Incoming Call Fields).
- **New call while on the call-ended screen:** agent can **Minimize** the notification, finish saving, then accept/reject. Custom setting `Disable_Notify` (Enable = True) stops Notify-in-Call interrupting the end-call screen at all; such calls count as missed (or follow missed call forwarding).
- **Group name on the pop-up** (and kept after a transfer from A to B): custom setting `ShowQueueNameOnSoftphone`. IVR Call Tags can show alongside.
- **Mute ring:** My CTI Setup › Mute Incoming Call = Yes.
- **Unknown numbers:** General Settings › Unknown Call Settings › **Link Unknown Call** creates a Lead *or* Account & Contact for Incoming/Outgoing/Both, with preset field values. Skip Lead Criteria (Other Settings) excludes Leads from matching by SOQL WHERE clause.
- **Missed calls:** Home › Missed Calls. **Auto Remove Missed Call On Callback** (Missed Call Settings, default Off) clears all missed entries from a number after a *connected* call with the *same* number, made from anywhere in the app. Call logs stay; only the softphone list clears.
- **Voicemail Drop:** a voicemail creates a Voicemail Drop task, shown in the Home › Voicemail Drop section. View All shows own + others' voicemails when Softphone Dashboard Settings › Voicemail = App Default and custom setting `ShowAllVoicemails` has `Default_mute__c = true`.

## During a call (§7)

### Transfer (§7.1)

Enable: General Settings › Call Settings › Enable Call Transfer, Call Transfer Type:
- **Warm:** customer on hold; after the primary agent leaves, only transferee and customer talk. Can transfer to a whole **Group** (round robin; next member if no answer). If the transferee doesn't join, the agent can keep transferring (B, then C…) until someone joins; works in Community and SF1.
- **Cold:** agent is disconnected as soon as the transfer starts.

Targets: **User**, **Dial Number**, **Object** (search a record, use its number), **Play Recording** (cold only, VoIP/PSTN): customer hears a recording; the key pressed is saved in the Call Log's **Key Press** field. The key can't route the call further; act on it with a flow on Key Press.

A blue banner shows the transferee's status (connecting / answered / rejected / no answer), also in conferences. Group transfer can fail if a user is Online on the softphone but not logged in or the CTI component hasn't loaded.

### Do Not Call (§7.2)

DNC checkbox on the record or at the bottom of the softphone before saving. Blocks everyone in the org from calling that record via CTI. Custom objects need a checkbox field `DNC__c`. Hide the softphone checkbox with General Settings › Other Settings › Disable DNC.

## Dispositions and fields (§8)

**Per profile:** General Settings › Softphone Settings › Manage Profile Wise Setting. One row per profile:

| Column | Notes |
| --- | --- |
| Softphone Task Fields | Up to 5 Task/Call Log fields; types Text, Text Area, Picklist, Checkbox, Date, Date/Time |
| Required Softphone Task Fields | Must be filled before save |
| Softphone Navigation Menu | Tab order |
| Disposition | Comma-separated values |
| Default Disposition For Outgoing / Incoming Call | Pre-selected value |
| Mandatory Comment For Disposition | Dispositions that need a description |

Needs **Lightning Web Security** on (Setup › Session Settings); otherwise a message explains it.

**Per record:** create a field labelled **Call Disposition** on the called object and enter values on the record. Incoming, outgoing, IVR and SF1 calls for that record then show those values instead of the profile list.

Other field controls: incoming call screen (Object Setup › Incoming Call Fields), records opened from a call log (General Settings › Display Related Records).

## Power Dial (§9.1)

Calls a list view's records one after another; each call is logged.

- Works in the list view's **Split View**.
- Phone field from Object Setup › Default PowerDial Fields.
- Power Dial button on the layout (see `01-…` how-tos). After each saved call: **Call** (next), **Skip** (skip next), **Break** (stop).

## Calling List (§9.2)

General Settings › Call Settings: Enable Calling List, Enable Calling List Retry With Different Number, Auto Resume Calling List (auto-start next call after save).

Create: list view with filters → select records or all → name → **Call From** (a number or Sticky Caller) → assign to users/queues (users see only records they can access) → Retry Interval (hours) → Active (Inactive pauses). Agents run it from softphone › Settings.

## Experience Cloud (§9.3)

Community users with a CTI number can run Power Dial, Calling Lists and Call Monitoring. They can't create Calling Lists (an internal admin creates and shares them).

Power Dial in a community:
1. Object Manager › Lead › Buttons, Links & Actions › New Action: type Lightning Web Component, component `tdc_360CTI:powerDialCmp`, label e.g. "Power Dial Community".
2. Add it to the page layout.
3. Experience Builder: open the Home dropdown, search **RedirectAura**; under Components search **ClickToDial** and drop it in Content. Publish.
4. Community user opens a record › Power Dial Community › picks a list view.

## Screen flow pop-up (§19.9)

General Settings › Softphone Screen Flow Settings:

| Setting | Notes |
| --- | --- |
| Open Screen Flow | Yes to enable |
| Flow Name | Flow API name |
| Flow Param | Flow input variable names, comma-separated, e.g. `recordId,callId`. Supported values: the customer record Id and the current Call Log Id |
| Open Screen Flow At | Call event: answered by agent/customer, or call ended |

Passing `callId` lets the flow update the exact Call Log. Pop-ups also work in the Salesforce mobile app (SF1) with no extra setup.
