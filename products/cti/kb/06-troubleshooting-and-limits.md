# 06 · Troubleshooting and known limitations

Source: 360 CTI User Guide (India), Sept 2026, §21–22, plus notes from the feature chapters.

## Symptom → cause → fix

| Symptom | Cause / fix |
| --- | --- |
| Agent stopped receiving calls | My CTI Setup mobile number removed or wrong → agent deleted at provider. Add the number back. Also check status Online, licence, number assigned |
| Click to Dial does nothing | Softphone still loading. Wait for the loading message to clear |
| Incoming pop-up on every tab (VoIP) | Provider default. Support can request single-tab ringing |
| Can't call after going Offline in Power Dial / Calling List | Outgoing needs Online status |
| Sticky agent didn't ring | Not Online, no number access, no licence, or inactive. Incoming only |
| Missed call didn't clear after callback | Auto Remove Missed Call On Callback off, callback not connected, or a different number was used |
| Voicemail Drop with no message | Caller hung up after the beep without speaking (still a voicemail drop) |
| `#` doesn't work in IVR | Not supported (provider). Use 0–9 or `*` |
| Callers hear a plain ringtone while routing | Ringback is the provider's. Add a Voice Message greeting as the first Call Routing step |
| Recording error on save in Call Routing / IVR | Recording from a different provider (TW / SP / TF) than the routing's number |
| "Recording not available from the provider" | Provider gave no recording. Contact Support if frequent |
| "Recording URL is invalid or not configured" | Contact Support to update recording config |
| New recordings missing, User Config / IVR won't save | Salesforce file storage full. Free space or buy more |
| No transcript | Manual mode (needs Sync Transcript), call shorter than minimum, no recording, invalid AI key, wrong AI model name (saves without error). Check the "reason not generated" field on the Call Log |
| Can't see live calls in Call Monitoring | No CTI number or no monitoring access; the on-screen message says which |
| Manage Disposition table shows a warning | Lightning Web Security off (Setup › Session Settings) |
| AI key missing after upgrade | Click CTI Setup in User Config once to move it to General Settings |
| Warm transfer to group fails | Target user Online on softphone but not logged in / component not loaded |
| No call logs at all | Check General Settings › Other Settings › **Disable All Webhooks** |

## Known limitations

- Sticky Agent: incoming calls only.
- IVR keys: 0–9 and `*`; no `#`.
- Key pressed after a Play Recording transfer is stored, can't route further (use a flow on Key Press).
- Multi-digit capture in Outbound IVR Flow: SIP only; Teleforce = 1 digit.
- Voice Broadcast can't route to agents; only message-type IVRs.
- Call Destination stores only the last group rung.
- Bulk Call Transcript button: list views only, not reports; ≤200 selected records.
- A Call Routing Voice Message & Voicemail step does one or the other; Capture Digit only on Voice Message.
- Personal (My CTI Setup) voice message / voicemail don't apply to User Config routing.
- Community users can't create Calling Lists.
- Ringback tone is set by the provider.
- One monitored call at a time.
- Simultaneous ring: max 10 users, limited by free channels.
- Outbound IVR Flow: if all channels are busy the call isn't placed (Call Log still created).
