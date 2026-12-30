# 03 · Routing, IVR, voicemail and automated calls

Source: 360 CTI User Guide (India), Sept 2026, §10–14.

## Choosing a routing tool (§10)

| Tool | Use for |
| --- | --- |
| **User Config** | Simple: one number, primary user, optional group, missed call forwarding. Fixed order |
| **Call Routing** (recommended for new setups) | Step-by-step routing for one or many numbers: business hours, holidays, several groups in sequence, personalised voicemail |
| **IVR** | Key-press menus, plus data-driven routing (Validate) |

For every incoming call **Out of Office** (User Config time range) is checked first, then the configured routing. A number used for an IVR must not be used for anything else.

## User Config routing (§10.1)

Order: **sticky agent / last communicator → primary user or group → missed call routing**.

- Primary user: answered → task to them; rejected/missed → missed call task to them.
- Group: primary user must be a member; whoever answers gets the task; nobody answers → missed task to primary user.
- Missed call routing (busy, Away, Offline, on a call): **Missed Call Forwarding** (task goes to the user linked to the number that answers; agents can also set forwarding numbers in softphone › Settings), **Voice Message** (then end; missed task to primary user), **Voicemail** (beep; Voicemail Drop task to primary user; hang-up before beep = missed task).
- User Config uses its own voice message/voicemail for the primary user, never personal My CTI Setup ones (provider only offers Accept/Reject here).
- Out of Office: Enable, Business Hours (Salesforce), days, time range, start/end date, Route To Group or Voice Message.

Status effects (§10.5): Away/Offline → missed call routing (or call ends). Online but on a call (PSTN) → missed call routing. A voicemail plays when Away, Offline or on a call.

## Group routing mechanisms (§10.2)

| Mechanism | Behaviour |
| --- | --- |
| Round Robin | One at a time in turn; after B answers, next call starts at C |
| Simultaneous | All at once; first to answer wins. Now also for SIP. **Max 10 users**: if the group is bigger, 10 active licensed users are picked; only as many as free channels are dialled. Call Log records why others weren't dialled; on a miss, all non-answerers go in **Missed By User**. Applies in User Config, IVR, Call Routing, Round Robin default and Missed Call Forwarding |
| Random | Random member |
| Sequential | By priority; skips Away/Offline/on-call users |
| Longest Wait Time | Member who has gone longest without a call |

IVR dark hours offer only Simultaneous and Round Robin.

## Last Communicator, Record Owner, Sticky Agent (§10.3–10.4)

- **Last Communicator:** returning caller goes to the agent they last spoke to. **Record Owner:** owner of the matching record.
- Ownership options in General Settings (enabled by Support; one at a time): **Disable Last Communicator**; **Enable Sticky Agent As Owner** (try sticky agent; if unavailable call ends and the missed task goes to them); **Enable Last Communicator As Owner** (same, for the last communicator).
- **Sticky Agent:** a **Text Area** field on the customer's record (any object) holding Salesforce User Ids (15/18 chars), comma-separated, in ring order. If none answer, normal routing continues. Skipped if not Online, no access to the number, no licence, or inactive. Sticky agent beats last communicator. Recommended max 2–3; use a group beyond that. **Incoming only.**
- Sticky Agent is also a Call Routing **Auto Forward** target, and IVR Route To has **Sticky Agent** and **Sticky Agent Then Group** (Callback Route To: Sticky Agent Then Group).

## Missed Call Number and blocking (§10.6–10.7)

- User Config › Other Settings › **Call Direction = Missed Call Number**: incoming calls drop immediately (no message), a Task and Call Log are assigned to the primary user, unknown callers get a record via Link Unknown Call. For "give us a missed call" campaigns.
- General Settings › Other Settings › **Blacklisted Numbers** (comma-separated): calls are refused and not tracked.

## Call Routing (§11)

360 CTI app › **Call Routing** tab › New Call Routing.

| Field | Notes |
| --- | --- |
| Call Routing Name | Required |
| Primary User | Active, licensed. Gets voicemail drops and some missed calls |
| Numbers | One or more numbers (one routing can replace ten User Configs). Number-less routings choose India or International |
| Missed Call Notification Users | Email when every step misses |
| Call Recording | Incoming / Outgoing / Both / None |
| Outgoing Call Access Users | Can call out on these numbers without receiving their incoming calls |
| Missed Call Assigned To | Last Communicator (else primary), Primary User, Record Owner (unknown caller → primary), or a specific User |
| Call Routing Time Zone | Company Wise or Primary User Wise (drives time and holiday rules) |
| Follow Holiday Calendars | Yes → holiday calls use the Holiday Calendar Routing Option: Mobile, Group, or Voice Message |

### Steps (§11.4)

Added with **+** / Add First / Add Last Routing Step; run in order; can be inserted, reordered, edited inline. Inapplicable steps are skipped automatically.

| Step | Behaviour |
| --- | --- |
| Auto Forward | Route To Number (valid 10-digit mobile), User, Group (+ mechanism), Sticky Agent (skipped if none) |
| Last Communicator | Skipped without call history or number access. Add only once (a second is skipped) |
| Record Owner | Known callers only; skipped for unknown callers or inactive owners |
| Voice Message & Voicemail | Types below |
| Time Based Routing | Own sub-steps for Days (Weekdays / Weekend / Any Day) and Time (All Day or a range). Several rules allowed; ranges on the same days can't overlap. No rules = 24/7 |
| Hangup | Ends the call, with or without a message. Must be last |

Voice Message & Voicemail types (§11.5):
- **Voice Message:** play, then end. **Capture Digit** toggle stores one key in Call Log **Key Pressed** (Voice Message type only).
- **Voicemail:** play + beep; Voicemail Drop task to the Call Routing primary user.
- **Record Owner Voicemail / Last Communicator Voicemail:** that person's My CTI Setup voicemail; falls back to their voice message; neither → disconnect. Voicemail/voice-message task to that person; missed calls to the routing's Missed Call Assigned To.

One step either plays a message or takes a voicemail, not both (record "please leave a message after the beep" into a Voicemail recording). Hang-up before the beep = missed task; after the beep = Voicemail Drop, even if silent. ~1 minute recording after the beep. A greeting as the first step may add 1–2 s before the next step. Ringback tone while ringing agents is the provider's and can't be changed.

Worked pattern (§11.7): 1 greeting → 2 Weekdays 10:00–19:00: Last Communicator → Group (Round Robin) → "all agents busy" → 3 Weekdays 19:00–23:45: after-hours message → 4 Weekend: day-off message; plus holiday calendar.

## IVR (§12)

360 CTI app › **IVR** tab: pick number, set greeting, No Response, Hangup and Wrong Entry messages, Primary User, optional IVR-level Voice Message/Voicemail, entries, then save and activate. "+ IVR Entry" opens a popup.

IVR-level fields: **Primary User** (gets voicemail drops), **Voice Message / Voicemail** (when a routed entry isn't answered), **Missed Call Assigned To**, **Enable Holiday Calendar**, **Enable Dark Day**, **Enable Dark Hours** (each routes to Voice Message / Mobile / Group / Voicemail), **Enable Callback** (known customers skip the greeting and go to the Callback Route To target; unknown callers follow the normal IVR), **Auto Save Disposition** (seconds), **Max DTMF Input / Max Input Digits** (default 1).

Keys: **0–9 and \***. **# is not supported** (provider limitation).

| Action (Then) | Behaviour |
| --- | --- |
| Greeting Message | Plays the greeting |
| Play Recording | Plays a recording (Enable Voicemail Recording → voicemail recording) |
| Play Recording Then Route To | Message, then route to user, group, record owner, sticky agent |
| Route To | User, Queue (group), Record Owner, Last Communicator, Mobile, Sticky Agent, Sticky Agent Then Group, **Call Routing**, plus variants that also ring SF1 or fall back to a queue. Missed after Call Routing → task to that routing's assignee. Callback → only active Call Routings on the same provider number, or number-less ones |
| Send To New IVR | Sub-menu |
| Send To Voicemail | Straight to voicemail |
| Replay Message | Replays the current menu; only as a child of Send To New IVR |
| Back Level | Previous menu |
| Hang Up | End the call, optional voice message; task to Missed Call Assigned To; key captured |
| Validate | Look up the caller in Salesforce (below) |

**Step-level holiday / dark hours** (Route To entry › Edit): Enable Holiday Calendar (calendar + Voice Message or Voicemail) and Enable Dark Hours (time range + message). Priority: holiday → dark hours → normal. Voice message → missed task to IVR's Missed Call Assigned To; voicemail after beep → Voicemail Drop to IVR primary user.

**Whole-IVR dark hours:** IVR Dark Hours From/To; route to Mobile, Queue (Dark Hour Route To, Simultaneous or Round Robin) or Voicemail (robotic or recorded). Missed IVR calls email the Missed Call Notification User if notifications are on.

### Validate and keyword routing (§12.5)

- **Object & Field API Name**, format `ObjectAPIName.FieldName1,FieldName2`; child-to-parent up to **2 levels**, e.g. `Opportunity.Account.Phone`.
- **Enable Auto Detection:** match the caller's phone automatically against that field. Otherwise the caller enters a value.
- Branches: **Success** (one record; can branch on a field value of the record, e.g. Case Priority), **Success – Multiple Records** (ask for an identifier such as case number; needs **Handle Multiple Records** on), **Failure** (no match).
- **Retries**, **Invalid Input Message**, **Action After Max Retries** (message then disconnect).
- **Keyword Based Routing** (only after a Validate step): the validated field value (e.g. "Corporate") selects the sub-step whose keyword matches; no match → Success/Failure. When a Send To New IVR has Max Input Digits > 1, a step with keyword **Auto** is created automatically to receive the multi-digit input.

## Voice messages and voicemail (§13)

| | Voice message | Voicemail |
| --- | --- | --- |
| Caller hears | Recording | Recording + beep |
| Caller can | Press keys (where Capture Digit exists) | Leave a spoken message |
| Creates | Missed call task | Voicemail Drop (after beep) or missed task (before) |

**Voicemail tab** (360 CTI app): Record (≤30 s), Upload MP3/WAV (≤60 s), Delete. Names must be unique. Changes sync to the provider automatically (the old custom setting is no longer needed); with both VoIP/PSTN and International numbers, both are updated. Robotic male/female voice where offered. Used by greetings, IVR, Call Routing, User Config, My CTI Setup, transfer, Outbound IVR.

Which message plays (§13.3):

| Routed by | Message |
| --- | --- |
| User Config (missed / out of office) | User Config message; tasks to its primary user |
| IVR entry → group | IVR-level message, if set |
| IVR entry → user, no IVR-level message | User's My CTI Setup voice message, else voicemail, else call ends |
| Call Routing Voicemail step | Step's recording; tasks to routing primary user |
| Call Routing Record Owner / Last Communicator Voicemail | That person's My CTI Setup voicemail; skipped if none |

Voice message beats voicemail when a person has both.

## Outbound IVR Flow (§14.1)

A Salesforce flow action places an automatic call (e.g. on Lead create/status change). The page is now an LWC. Operation types:

| Type | Behaviour |
| --- | --- |
| Call | Through the user's softphone |
| Voice Message | Play, then end; keys not stored |
| Capture Response | Play and store keys in Call Log **Key Press**; Max Input Digits > 1 **SIP only** (Teleforce = 1 digit) |
| IVR | Connect the answered call to an active IVR (full IVR features, incl. routing to agents). Also used to play a message then transfer after a key press |

Uses normal calling channels; if all are busy the call isn't placed but a Call Log is still created.

## Voice Broadcast (§14.2)

Plays a recording to many customers on **dedicated broadcast numbers/channels** (doesn't use agent capacity). **Number of Concurrent Calls** is set by Support to the purchased channels.

- IVR action: only message-type IVRs (greeting, voice message, voicemail, Send To New IVR, Replay, Back Level); IVRs routing to users/groups aren't listed. Key presses captured.
- Voice Message action: play and disconnect. **Capture Digit** action: play, capture key, optional **Post Capture Voice Message**, disconnect.
- Can't route answered calls to agents. For agent connect, use Outbound IVR Flow with the IVR operation.
