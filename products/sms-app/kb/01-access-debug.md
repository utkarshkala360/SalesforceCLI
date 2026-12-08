# 01 · Access debug: "user can't see the SMS/WhatsApp report or app"

The package's objects (e.g. `tdc_tsw__Message__c`) are hidden from any user without a **package seat**, even when a profile or permission set grants Read.

## Checklist (read-only, in this order)

1. **Report type:** `SELECT FolderName FROM Report WHERE Id = '<Id>'`, then `/analytics/reports/<Id>/describe`. A report type `CustomEntity$tdc_tsw__...` means it's on the SMS App.
2. **Seat:** `SELECT User.Name FROM UserPackageLicense WHERE PackageLicense.NamespacePrefix = 'tdc_tsw'`. Also compare `AllowedLicenses` with `UsedLicenses` on `PackageLicense`. A missing seat is the usual cause.
3. **Permission sets:** `SMS_App_Permission_Set`, `SMS_AddOnI_Permission_Set` (and `Whatsapp_Permission_Set` in some orgs).
4. **Object access:** `ObjectPermissions WHERE SobjectType = 'tdc_tsw__Message__c'`, plus `PermissionsRunReports` on the profile.
5. **Sender numbers:** `tdc_tsw__SMS_APP_Number__c WHERE tdc_tsw__User_Id__c = '<UserId>'`.
6. **Report filters with a fixed date** (a custom `startDate`). These look like "no data".

## Fix

- **Seat** (CLI OK): insert a `UserPackageLicense` with `PackageLicenseId` and `UserId`.
- **Permission sets** (CLI OK): insert `PermissionSetAssignment` records for `SMS_App_Permission_Set` and `SMS_AddOnI_Permission_Set`.
- **Sender numbers:** use the package UI at `/lightning/n/tdc_tsw__SMS_Setup`. Each number creates a per-user record (`Name = <UserId><Number>`, `tdc_tsw__Org_SMS_Config__c` pointing to the org number record). A CLI insert hasn't been verified to be equivalent, so test it in a sandbox first.
- After the fix, the user may need to log out and back in.

## History

- 2026-11-16, Wunderbar prod: a user couldn't open the "FD NPS Whatsapp Message Delivery Status" report. They had no `tdc_tsw` seat (9 of 15 in use). The customer's admin added the seat, both permission sets and 3 numbers through the UI.
