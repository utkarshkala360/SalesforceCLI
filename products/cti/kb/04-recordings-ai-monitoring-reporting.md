# 04 · Recordings, AI transcripts, monitoring and reporting

Source: 360 CTI User Guide (India), Sept 2026, §15–18.

## Recordings (§15)

- Recorded per number's Recording setting (Incoming / Outgoing / Both). Saved as **Salesforce Files**, played from the related Task and Call Log (Call Recording VF page).
- **Download access:** General Settings › Other Settings › **Users With Recording Download Access**: All (default), None, Users, **Record Owner** (owner of the Task/Call Log, not of the Lead/Contact), **Profile**. Users without download access can still play.
- **File names without the customer's phone number:** on request.
- Player messages: "Recording not available from the provider" (provider supplied none; nothing to do in Salesforce) / "Unable to play the recording. The recording URL is invalid or not configured" (contact Support).

### File storage alerts (§15.5)

Recordings consume Salesforce **file storage**. ~90% used → yellow warning on CTI Setup and softphone Home; 100% → red banner. **When full, new recordings can't be saved and User Config / IVR changes may fail to save.** Hide warnings with custom setting `Display_Storage_Message` = true (shown by default).

## AI transcripts and insights (§16)

### Setup — General Settings › AI Settings

| Setting | Notes |
| --- | --- |
| AI Provider | **OpenAI** or **Sarvam AI** |
| AI Model | Default filled per provider; can be typed. **An unsupported model saves fine but every transcript fails** |
| Transcript Key | Provider API key, stored encrypted; validated on save. Customer needs their own provider account |
| Post Call Transcript Mode | Automatic (default, every recorded call) or Manual (Sync Transcript / bulk only) |
| Transcribe Calls Longer Than | Seconds; blank/0 = all calls |
| Call Transcript In English Language | No (default, spoken language where supported) / Yes (translate to English; costs more). Summary fields are always English |
| Call Score / Call Insight / MOM Instruction | Plain-language instructions for the AI (both providers) |
| Call Transcript Keywords | Keywords + scores feeding Keyword Details and Call Score |

After an upgrade, migrate the old key: User Config › **CTI Setup** button once.

### Generating

- One call: Call Log › **Sync Transcript**.
- Bulk: create a list-view button **Call Transcript** on Call Log and add it to the list view layout; select up to 200 records (or none = whole list view) › Generate Transcript. Sent in batches of 200. A field stores why a transcript wasn't generated; a hidden field tracks readiness so unnecessary calls are skipped. Works on list views only, not reports. Filter first (has recording, no transcript, above minimum duration) to save cost.

### Fields written on the Call Log (§16.7)

Call Transcript (long ones attached as a File), Call Sentiments (Positive/Neutral/Negative), MOM, Call Insight, Topics, Action Items, Call Score, Keyword Details, Talk Time, Intent / Sub Intent, Engagement Score, Sentiment Score, Weighted Score.

## Call Monitoring (§17)

360 CTI app › **Call Monitoring** tab. Sections: Live Calls, Waiting Calls, User Status (Online/Away/Offline/on call) with a **Groups** column ("Sales, Support (2)", names link to the group).

- **Listen** (silent), **Join**, **Call Whisper** (agent only hears). One call at a time; only live, connected calls appear.
- Who: user needs a CTI number + licence, and admin-level monitoring access via the settings below or the role hierarchy. Missing access shows a clear message (no number vs. no monitoring access).
- Works in Experience Cloud.

General Settings › Call Monitoring Access Settings: **Provide Additional Access To Users**, **Follow Role Hierarchy**, **Grant Admin Access To Users** (User Ids, comma-separated), **Grant Admin Access To Profiles** (Profile Ids, comma-separated), **Notify Agent When The Manager Listens To The Call** (Other Settings).

## Reporting fields on Call Log (§18)

Object: `tdc_360CTI__Call_Log__c`. Add these to layouts and reports.

| Field | Contains | Use |
| --- | --- | --- |
| Call Source (`Call_Source__c`) | How the call was made/received: Click to Dial, Softphone, Power Dial, Calling List, Call Routing, Voice Broadcast, Flow, Salesforce mobile app, IVR, … | Feature usage |
| Call Source ID (`Call_Source_Id__c`) | Id of the Calling List / Call Routing / Voice Broadcast behind the call | Compare lists/campaigns |
| Call Destination (`Call_Destination__c`) | Name of the **last** group the incoming call rang (User Config, IVR or Call Routing), answered, missed or voicemail | e.g. flow distributing a group's missed calls |
| Key Press / Key Pressed | Keys from Play Recording transfer, Call Routing Capture Digit, IVR, Outbound IVR Capture Response | Survey / rating reports |
| Missed By User | Users rung simultaneously who didn't answer | Missed-call accountability |

Call Source fields from the International package were merged into one field set that works across providers. Field API names above are from the guide's release notes; in reports and metadata they carry the `tdc_360CTI__` prefix — check the org (`sf sobject describe -s tdc_360CTI__Call_Log__c`) before building.
