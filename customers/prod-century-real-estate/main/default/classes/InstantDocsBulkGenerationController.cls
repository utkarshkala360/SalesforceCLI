/**
 * Controller for the instantDocsBulkGeneration component.
 * Lists the InstantDocs templates of a tower and the reports of an object, then starts
 * an InstantDocs bulk generation for the records a report returns.
 */
public with sharing class InstantDocsBulkGenerationController {
    private static final String CREATED_FROM = 'Report - All Records';
    // File content one getFileContents call returns. Keeps the files and their encoded copies well
    // inside the 6 MB Apex memory limit.
    private static final Integer MAX_BYTES_PER_CALL = 1500000;
    // A single file larger than this does not fit in Apex memory together with its encoded copy.
    private static final Integer MAX_FILE_BYTES = 2500000;

    @AuraEnabled(cacheable=true)
    public static List<X360_InstantDocs_Document_Template__c> getDocumentTemplates(Id towerId) {
        return [
            SELECT
                Id,
                Document_Type__c,
                Annexure__c,
                Template__c,
                Template__r.Name,
                Template__r.x360dc__Document_Name__c,
                Template__r.x360dc__Document_Type__c,
                Template__r.x360dc__SObject_Name__c
            FROM X360_InstantDocs_Document_Template__c
            WHERE Tower__c = :towerId AND Template__r.x360dc__IsActive__c = TRUE
            WITH USER_MODE
            ORDER BY Document_Type__c NULLS LAST, Template__r.Name
            LIMIT 200
        ];
    }

    // The newest file in the Tower's Notes & Attachments whose title contains "annexure", or null when
    // there is none. Not cacheable, so a file uploaded a moment ago is found.
    @AuraEnabled
    public static ContentDocument getAnnexureFile(Id towerId) {
        try {
            List<ContentDocumentLink> links = [
                SELECT ContentDocument.Id, ContentDocument.Title
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :towerId AND ContentDocument.Title LIKE '%annexure%'
                WITH USER_MODE
                ORDER BY ContentDocument.CreatedDate DESC
                LIMIT 1
            ];
            return links.isEmpty() ? null : links[0].ContentDocument;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // ReportTypeApiName cannot be filtered in SOQL, so the report type is matched here.
    @AuraEnabled(cacheable=true)
    public static List<Report> getReports(String objectName) {
        String keyword = objectName.removeEnd('__c');
        List<Report> reports = new List<Report>();
        for (Report report : [
            SELECT Id, Name, FolderName, ReportTypeApiName
            FROM Report
            WITH USER_MODE
            ORDER BY Name
            LIMIT 2000
        ]) {
            if (report.ReportTypeApiName != null && report.ReportTypeApiName.containsIgnoreCase(keyword)) {
                reports.add(report);
            }
        }
        return reports;
    }

    // Called when the user picks a report. Runs it and returns the Ids of the template's object found in its rows.
    @AuraEnabled
    public static List<Id> getReportRecordIds(Id reportId, Id templateId) {
        try {
            String objectName = [
                SELECT x360dc__SObject_Name__c
                FROM x360dc__Template__c
                WHERE Id = :templateId
                WITH USER_MODE
            ]
            .x360dc__SObject_Name__c;
            String keyPrefix = Schema.describeSObjects(new List<String>{ objectName })[0].getKeyPrefix();

            // A report run returns at most 2,000 detail rows.
            Reports.ReportResults results = Reports.ReportManager.runReport(reportId, true);
            if (!results.getAllData()) {
                throw new IllegalArgumentException(
                    'The report has more than 2,000 rows. Add a filter and generate it in smaller parts.'
                );
            }

            // Every report cell that holds an Id of the template's object is a record to generate.
            // The set keeps each record once, even when it appears in several rows.
            Set<Id> recordIds = new Set<Id>();
            for (Reports.ReportFact fact : results.getFactMap().values()) {
                if (!(fact instanceof Reports.ReportFactWithDetails)) {
                    continue;
                }
                for (Reports.ReportDetailRow row : ((Reports.ReportFactWithDetails) fact).getRows()) {
                    for (Reports.ReportDataCell cell : row.getDataCells()) {
                        Object value = cell.getValue();
                        if (value instanceof Id && String.valueOf(value).startsWith(keyPrefix)) {
                            recordIds.add(Id.valueOf(String.valueOf(value)));
                        }
                    }
                }
            }
            if (recordIds.isEmpty()) {
                throw new IllegalArgumentException(
                    'No ' + objectName + ' records were found in the report. Add the record name or Id as a report column.'
                );
            }
            return new List<Id>(recordIds);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // outputFormat is the format the component sends (PDF, DOCX or DOC). It is required: given no format,
    // InstantDocs generates nothing and reports no error.
    @AuraEnabled
    public static Map<String, Object> generateDocuments(Id templateId, List<Id> recordIds,Id annexureContentDocumentId, String outputFormat) {
        try {
            x360dc__Template__c template = [
                SELECT x360dc__SObject_Name__c
                FROM x360dc__Template__c
                WHERE Id = :templateId
                WITH USER_MODE
            ];
            String objectName = template.x360dc__SObject_Name__c;
            if (String.isBlank(outputFormat)) {
                throw new IllegalArgumentException('No Output Format was sent. Reload the page and choose an Output Format.');
            }

            // Booking Id -> ContentDocument Id of the newest file on the booking's Unit.
            // A booking without a Unit, or whose Unit has no file, is left out of the map.
            Map<Id, Id> unitDocIdByBookingId = new Map<Id, Id>();
            // Booking Id -> its Quotation, and Quotation Id -> its payment milestones in schedule order.
            Map<Id, Id> bookingToQuoteIdMap = new Map<Id, Id>();
            Map<Id, List<Payment_Milestones__c>> quoteToPaymentMilestoneMap = new Map<Id, List<Payment_Milestones__c>>();
            if (objectName == 'Booking__c') {
                Map<Id, Id> unitIdByBookingId = new Map<Id, Id>();
                for (Booking__c booking : [
                    SELECT Id, Unit__c, Quotation__c
                    FROM Booking__c
                    WHERE Id IN :recordIds
                    WITH USER_MODE
                ]) {
                    if (booking.Unit__c != null) {
                        unitIdByBookingId.put(booking.Id, booking.Unit__c);
                    }
                    if (booking.Quotation__c != null) {
                        bookingToQuoteIdMap.put(booking.Id, booking.Quotation__c);
                    }
                }

                // Milestone names are auto-numbers given in creation order, which is the schedule order.
                if (!bookingToQuoteIdMap.isEmpty()) {
                    for (Payment_Milestones__c paymentMileStone : [
                        SELECT
                            Id,
                            Quotation__c,
                            Milestone_Name__c,
                            Charge2Percentage__c,
                            Total_of_all_Charges_Amount_Inc_GST__c
                        FROM Payment_Milestones__c
                        WHERE Quotation__c IN :bookingToQuoteIdMap.values()
                        WITH USER_MODE
                        ORDER BY Quotation__c, Name
                    ]) {
                        if (!quoteToPaymentMilestoneMap.containsKey(paymentMileStone.Quotation__c)) {
                            quoteToPaymentMilestoneMap.put(paymentMileStone.Quotation__c, new List<Payment_Milestones__c>());
                        }
                        quoteToPaymentMilestoneMap.get(paymentMileStone.Quotation__c).add(paymentMileStone);
                    }
                }

                // Links come back newest file first, so the first one seen for a Unit is its latest file.
                Map<Id, Id> latestDocIdByUnitId = new Map<Id, Id>();
                if (!unitIdByBookingId.isEmpty()) {
                    for (ContentDocumentLink link : [
                        SELECT LinkedEntityId, ContentDocumentId
                        FROM ContentDocumentLink
                        WHERE LinkedEntityId IN :unitIdByBookingId.values() and ContentDocument.Title like '%floor plan%'
                        WITH USER_MODE
                        ORDER BY ContentDocument.CreatedDate DESC
                    ]) {
                        if (!latestDocIdByUnitId.containsKey(link.LinkedEntityId)) {
                            latestDocIdByUnitId.put(link.LinkedEntityId, link.ContentDocumentId);
                        }
                    }
                }

                for (Id bookingId : unitIdByBookingId.keySet()) {
                    Id unitDocId = latestDocIdByUnitId.get(unitIdByBookingId.get(bookingId));
                    if (unitDocId != null) {
                        unitDocIdByBookingId.put(bookingId, unitDocId);
                    }
                }
            }

            List<Map<String, Object>> fieldValuesMapCustom = new List<Map<String, Object>>();

            for(Id recId : recordIds){
                Map<String, Object> fm = new Map<String, Object>{
                'x360dc__Template__c' => String.valueOf(templateId),
                'x360dc__Parent_Record_Id__c'   => String.valueOf(recId),
                'x360dc__Parent_Object_Name__c' => objectName,
                'x360dc__Created_From__c'       => 'Flow/Apex',
                'x360dc__Status__c'             => 'Draft',
                'x360dc__Document_Type__c'      => outputFormat
                };
                Map<String,String> fieldMap = new Map<String,String>();
                if(annexureContentDocumentId != null && String.isNotBlank(annexureContentDocumentId)){
                    fieldMap.put('X360ID.annexureDoc',annexureContentDocumentId);
                }
                if(unitDocIdByBookingId != null && unitDocIdByBookingId.containsKey(recId)){
                    fieldMap.put('X360ID.bookingImage',unitDocIdByBookingId.get(recId));
                }
                fm.put('listOfObjectFields',JSON.serialize(fieldMap));

                // Payment schedule of the booking's Quotation: one entry per milestone, for the
                // X360ID.paymentSchedule table in the template. Empty when there are no milestones.
                Map<String,Object> wrapperMap = new Map<String,Object>();
                List<Map<String,String>> paymentMilestoneWrapperList = new List<Map<String,String>>();
                Id qId = bookingToQuoteIdMap.get(recId);
                if(qId != null && quoteToPaymentMilestoneMap.containsKey(qId)){
                    for(Payment_Milestones__c pm : quoteToPaymentMilestoneMap.get(qId)){
                        Map<String,String> tWrapper = new Map<String,String>();
                        tWrapper.put('milestoneName',pm.Milestone_Name__c);
                        tWrapper.put('chargePercentage',String.valueOf(pm.Charge2Percentage__c));
                        tWrapper.put('amountIncGst',pm?.Total_of_all_Charges_Amount_Inc_GST__c != null ? pm.Total_of_all_Charges_Amount_Inc_GST__c.round(System.RoundingMode.HALF_UP).format() : '');
                        paymentMilestoneWrapperList.add(tWrapper);
                    }
                }
                wrapperMap.put('X360ID.paymentSchedule',paymentMilestoneWrapperList);
                fm.put('listOfWrapper',JSON.serialize(wrapperMap));

                fieldValuesMapCustom.add(fm);
            }

            String jobId = x360dc.DocumentGeneration.dispatch(fieldValuesMapCustom);

            return new Map<String, Object>{ 'jobId' => jobId, 'total' => recordIds.size() };
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // Documents of one run, found by its batch job Id. Runs started by other users, or by the same
    // user in another tab, have a different job Id and are never mixed in.
    @AuraEnabled
    public static Map<String, Object> getProgress(Id jobId) {
        Integer failed = 0;
        List<String> versionIds = new List<String>();
        for (x360dc__X360_Document_Manager__c manager : [
            SELECT x360dc__Status__c, x360dc__Document_Version_Id__c
            FROM x360dc__X360_Document_Manager__c
            WHERE x360dc__Batch_Job_Id__c = :jobId
            WITH USER_MODE
            LIMIT 2000
        ]) {
            if (manager.x360dc__Status__c == 'Failed') {
                failed++;
            } else if (String.isNotBlank(manager.x360dc__Document_Version_Id__c)) {
                versionIds.add(manager.x360dc__Document_Version_Id__c);
            }
        }
        return new Map<String, Object>{ 'failed' => failed, 'versionIds' => versionIds };
    }

    // Returns the content of as many of the given files as fit in one response, base64 encoded.
    // The component calls it again with the files that were left out and builds the zip from the answers.
    @AuraEnabled
    public static List<Map<String, String>> getFileContents(List<Id> versionIds) {
        try {
            // Sizes are read first, without the content, to choose the files that fit.
            List<Id> chosenIds = new List<Id>();
            Integer remainingBytes = MAX_BYTES_PER_CALL;
            for (ContentVersion version : [
                SELECT Id, Title, ContentSize
                FROM ContentVersion
                WHERE Id IN :versionIds
                WITH USER_MODE
            ]) {
                if (version.ContentSize > MAX_FILE_BYTES) {
                    throw new IllegalArgumentException('"' + version.Title + '" is too large to add to the zip.');
                }
                if (!chosenIds.isEmpty() && version.ContentSize > remainingBytes) {
                    break;
                }
                chosenIds.add(version.Id);
                remainingBytes -= version.ContentSize;
            }

            List<Map<String, String>> files = new List<Map<String, String>>();
            for (ContentVersion version : [
                SELECT Id, Title, FileExtension, VersionData
                FROM ContentVersion
                WHERE Id IN :chosenIds
                WITH USER_MODE
            ]) {
                String name = version.Title;
                if (String.isNotBlank(version.FileExtension) && !name.endsWithIgnoreCase('.' + version.FileExtension)) {
                    name += '.' + version.FileExtension;
                }
                files.add(
                    new Map<String, String>{
                        'id' => version.Id,
                        'name' => name,
                        'data' => EncodingUtil.base64Encode(version.VersionData)
                    }
                );
            }
            return files;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}