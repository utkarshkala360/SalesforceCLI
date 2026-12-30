# 05 · Custom settings and "Enabled on request" options

Source: 360 CTI User Guide (India), Sept 2026. These behaviours are not on the General Settings page; they are switched by a custom setting record or by 360 CTI Support. The guide names the records but not always the custom setting object or field; check the org (Setup › Custom Settings, `tdc_360CTI` namespace) before changing anything. In prod, a change here is a data change: query the current value, confirm with the user, and log it.

## Custom setting records

| Record name | Value | Effect | § |
| --- | --- | --- | --- |
| `Override_Utility_Bar_Info` | Utility bar item's (renamed) name | Shows "360 CTI: Online/Offline" status on a renamed utility bar item | 3.4 |
| `Show_Utility_Notification` | Muted by default | International numbers: missed call / voicemail counts on the utility bar | 3.4 |
| `Disable_Notify` | Enable = True | Notify-in-Call doesn't interrupt an agent on the end-call screen (call counts as missed / follows forwarding) | 6.2 |
| `ShowQueueNameOnSoftphone` | On | Group name on ringing calls, kept after transfer | 6.3 |
| `ShowAllVoicemails` | `Default_mute__c = true` | Voicemail View All shows other users' voicemails too (also set Softphone Dashboard Settings › Voicemail = App Default) | 6.7 |
| `Display_Storage_Message` | true | Hides the file storage warnings | 15.5 |

## Switched on by 360 CTI Support

| Option | § |
| --- | --- |
| Rename the "360 CTI" utility bar label | 3.4 |
| VoIP: ring on a single browser tab (provider request) | 3.2 |
| Turn off new-call notifications during wrap-up | 6.2 |
| Group name on the incoming pop-up | 6.3 |
| Ownership options: Disable Last Communicator / Enable Sticky Agent As Owner / Enable Last Communicator As Owner (then visible in General Settings) | 10.3 |
| Voice Broadcast Number of Concurrent Calls (per purchased channels) | 14.2 |
| Recording file names without the customer phone number | 15.3 |
| Hide file storage warnings | 15.5 |
| Recording URL change when the provider changes its address | 2.1 |
