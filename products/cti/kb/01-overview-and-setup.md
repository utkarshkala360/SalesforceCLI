# 01 · Overview and setup

Source: 360 CTI User Guide (India), Sept 2026, package 1.36. Section numbers (§) refer to the guide.

## How calls work (§3.2)

| | PSTN number | VoIP number |
| --- | --- | --- |
| Outgoing | Agent clicks call → agent's **own mobile rings first** → agent answers → app dials the customer → calls are bridged. If the agent declines on mobile, the customer is never called | Softphone connects straight to the customer |
| Incoming | Agent's mobile rings **and** a pop-up shows in the softphone. Accept/decline only on the mobile | Rings in the softphone; accept/reject on desktop |

- Both sides see the **CTI number**, never the agent's personal mobile.
- VoIP pop-ups appear on every open Salesforce tab by default (provider setting). Single-tab ringing: ask 360 CTI Support to request it from the provider.
- Outgoing call stages in the softphone: **Connecting** (calling agent's mobile) → **Ringing** (customer ringing) → **Connected**.

Providers: recordings and routing are tagged by provider: **TW** = International, **SP** = SIP, **TF** = Teleforce (§11 additions). For a Call Routing with no number, a field picks India (SIP + Teleforce recordings) or International. Picking a recording from another provider fails on save.

## Prerequisites for an agent (§3.3)

1. A CTI number assigned (CTI Setup › User Config).
2. A 360 CTI licence (package seat).
3. Correct mobile number in **My CTI Setup**; all PSTN calls ring this number.
4. Softphone status **Online**.

## Softphone (§3.4)

Opens from the utility bar. Tabs: **Home** (Outgoing, Incoming, Missed, Pending, Voicemail Drop), **DialPad**, **Call Logs** (All / Missed), **Settings** (missed call forwarding numbers, run Calling Lists).

- Status: Online (green) / Away (orange) / Offline (red). Admin-defined reasons under Away/Offline (General Settings › Away Suboption / Offline Suboption).
- Utility bar label shows status ("360 CTI: Online"). If the utility bar item was renamed, create custom setting `Override_Utility_Bar_Info` with the utility bar's name. Renaming the label itself: on request.
- International numbers: missed call / voicemail counts on the utility bar via custom setting `Show_Utility_Notification` (muted by default).

## My CTI Setup tab (§4)

Per-user settings page, added automatically on install/upgrade. Applies to the logged-in user and every number they have (directly or via a group).

| Field | Behaviour |
| --- | --- |
| Name | Read-only |
| Mobile Number | **Source of truth for the user's calling agent at the provider.** Create/update/delete of the agent follows this value. Copied from the User record on install/upgrade; after that the User record is ignored. **Removing it deletes the agent; the user stops receiving calls** |
| Voice Message | Played when a call routed to the user (IVR route-to-user, Record Owner, Sticky Agent) isn't answered; then call ends. Shown for VoIP/PSTN numbers |
| Voicemail | Message + beep, caller can leave a voicemail. Used by Call Routing Record Owner / Last Communicator Voicemail steps |
| Mute Incoming Call | Yes = silence softphone ring (mobile still rings). Default No. Works for international and VoIP/PSTN |

- If both Voice Message and Voicemail are set, **Voice Message plays**.
- Personal voice message / voicemail are **not** used for calls routed by User Config.
- Other setup fields show only when **Enable India Provider** is off; options depend on the number type assigned.

## Upgrade notes for admins (§2.1)

| Change | Action |
| --- | --- |
| Mobile numbers now come from My CTI Setup | Keep it correct; removing it deletes the agent |
| AI transcript key moved to General Settings | After upgrade: CTI Setup › User Config › click **CTI Setup** once (copies key into General Settings › AI Settings) |
| Manage Disposition table needs Lightning Web Security | Setup › Session Settings › "Use Lightning Web Security for Lightning web components" must stay on |
| Shield Platform Encryption on phone fields | Supported; install no longer fails |
| Recording link handling built in | No config; Support steps in only if the provider changes its recording URL |
| "Enabled on request" options | Switched on by 360 CTI Support; moving into General Settings over coming releases |

## CTI Setup reference (§20)

CTI Setup has three sub-tabs. User/group pickers show the first 50 entries; type to search the rest.

### User Config

Buttons: **New** (assign/update a number) and **CTI Setup** (sync config with the provider; also the one-time AI key migration). Every number is always listed here, even when routing comes from Call Routing or IVR (those settings are pushed into User Config automatically).

| Section / field | What it does |
| --- | --- |
| Number, Label, Country | Number assigned; label (e.g. "Sales") also shows on incoming call screen |
| Default Caller Number | Default outgoing number for a user with several numbers. Ignored when Sticky Caller is set |
| Recording | Incoming / Outgoing / Both |
| Filter User By Profile, Primary User | Primary user owns the number; must be a member of the group if one is used |
| Group / Group Routing Mechanism | See `03-routing-ivr-voicemail.md` |
| Missed Call Forwarding | Forward numbers, comma-separated (§10.1 says up to three; §20.1 says up to two; confirm with Support) |
| Voice Message / Voicemail | Missed call handling for the primary user |
| Out of Office | Enable, Business Hours, days, time range, start/end date, Route To (Group or Voice Message) |
| SF1 Notification | Push notification to the Salesforce mobile app on incoming calls |
| Call Direction | Incoming, Outgoing, Both, **Missed Call Number** |
| Auto Save Disposition | Seconds before the disposition is auto-saved and the next call can start |
| Voice Message For Disallowed Record / For Call Waiting | Messages for disallowed callers and while waiting (own voice or robotic male/female) |

### Object Setup

| Field | What it does |
| --- | --- |
| Object Name | Object to configure (Lead, Contact, …) |
| Priority | Which object wins when a number exists on several objects |
| Incoming Call Fields | Up to 5 fields on the incoming call screen (plus system fields: From, To, label, group) |
| Click To Dial Fields | Phone and Formula (Text/Number) fields in the Click to Dial component, two columns |
| Default PowerDial Fields | Phone field Power Dial calls |
| Default SF1 Calling Fields | Fields the mobile "Call" button dials directly (skips dialer screen). Avoid if several phone fields are called |

### General Settings (grouped)

- **Call Settings:** Site URL (used for outgoing calls), CTI App Owner, Enable Call Conference, Enable Call Transfer / Call Transfer Type (Warm/Cold), Calling List options, ownership options (Enable Sticky Agent As Owner / Disable Last Communicator / Enable Last Communicator As Owner — one at a time, visible once Support enables them), Enable Masking / Masking Type / Masking Level, Open Customer Record (new tab or background on incoming), Call Log Subject format.
- **Unknown Call Settings:** Link Unknown Call (object: Lead *or* Account & Contact; type Incoming/Outgoing/Both; field values for the new record).
- **Missed Call Settings:** Missed Call Notification, Send Missed Call Notification (Main User, or Main User + All Group Users), Auto Remove Missed Call On Callback (default Off).
- **Softphone Settings:** Softphone Pending Calls (Pending CTI Tasks *or* Pending Scheduled Calls), Minimize Softphone On Call Completion, Display Related Records, Away/Offline Suboptions, Softphone Task Fields / Manage Profile Wise Setting, Softphone Navigation Menu.
- **Softphone Dashboard Settings:** list views behind each Home section (Outgoing, Incoming, Missed, Pending, Voicemail), History View, Sync Button, Fields For View All Page (up to 15).
- **Call Monitoring Access Settings:** see `04-…`.
- **Softphone Screen Flow Settings:** see `02-calling.md`.
- **AI and Call Transcript Settings:** see `04-…`.
- **Other Settings:** Disable DNC (hide DNC checkbox on softphone), Disable Create Lead Button (unknown incoming calls), Play Voice Message For Unknown Calls, **Skip Lead Criteria** (SOQL WHERE clause for Leads to skip when matching unknown incoming calls), **Disable All Webhooks** (stops all provider call webhooks — effectively turns off call logging), Dialplan Id / Recording Ids (provider technical), Blacklisted Numbers, Call Transcript Keywords, Notify Agent When Manager Listens, Users With Recording Download Access.

## Admin how-tos (§19)

| Task | Steps |
| --- | --- |
| Assign a number | CTI Setup › User Config › New › pick Number, fill Incoming Routing › Save. Check the user's My CTI Setup mobile |
| Default outgoing number | User Config › Edit › Default Caller Number › Update |
| Groups | 360 CTI app › Group tab › New. Edit to add/remove members (searchable picker) |
| Click to Dial component | Record page › Edit Page › drag **ClickToDial** › Save/activate. Fields from Object Setup › Click To Dial Fields. Shows a "softphone is loading" message until ready |
| Power Dial button | Object Manager › Page Layouts › Mobile & Lightning Actions › drag **PowerDial** into the Lightning actions section. Custom objects: create a New Action (Lightning component `Powerdial`) first |
| Softphone navigation | General Settings › Softphone Settings › Softphone Navigation Menu (up to 5 tabs, ordered) |
| Number masking | General Settings › Enable Masking, Masking Type Front/Rear, Masking Level (visible digits, max 4) |
