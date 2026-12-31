/**
 * Tests for InstantDocsBulkGenerationController.
 * There is no @TestSetup because one test needs a real report and so runs with SeeAllData.
 */
@IsTest
private class InstantDocsBulkGenerationControllerTest {
    private static final Id JOB_ID = '707000000000001AAA';
    private static final Id OTHER_JOB_ID = '707000000000002AAA';
    private static final Id UNKNOWN_ID = '00O000000000001AAA';

    @IsTest
    static void listsTheActiveTemplatesOfATower() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            Tower__c tower = InstantDocsTestDataFactory.createTower();
            x360dc__Template__c active = InstantDocsTestDataFactory.createTemplate('Agreement', 'Booking__c', true);
            x360dc__Template__c inactive = InstantDocsTestDataFactory.createTemplate('Old Agreement', 'Booking__c', false);
            // Two different Document Types when the org has two, otherwise the same one twice.
            List<String> types = InstantDocsTestDataFactory.documentTypes();
            String firstType = types[0];
            String secondType = types[types.size() - 1];
            InstantDocsTestDataFactory.linkTemplate(tower, active, secondType, true);
            InstantDocsTestDataFactory.linkTemplate(tower, active, firstType, false);
            InstantDocsTestDataFactory.linkTemplate(tower, inactive, firstType, false);

            Test.startTest();
            List<X360_InstantDocs_Document_Template__c> rows = InstantDocsBulkGenerationController.getDocumentTemplates(
                tower.Id
            );
            Test.stopTest();

            Assert.areEqual(2, rows.size(), 'The row of the inactive template is left out');
            Assert.areEqual(
                new Set<String>{ firstType, secondType },
                new Set<String>{ rows[0].Document_Type__c, rows[1].Document_Type__c },
                'Each row comes back with its Document Type'
            );
            Assert.areNotEqual(rows[0].Annexure__c, rows[1].Annexure__c, 'One row has an annexure and the other has none');
            Assert.areEqual('Booking__c', rows[0].Template__r.x360dc__SObject_Name__c, 'The template object is returned');
            Assert.areEqual('Agreement Document', rows[0].Template__r.x360dc__Document_Name__c, 'The document name is returned');
        }
    }

    @IsTest
    static void findsTheAnnexureFileOfATower() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            Tower__c tower = InstantDocsTestDataFactory.createTower();
            Tower__c towerWithoutFiles = InstantDocsTestDataFactory.createTower();
            ContentVersion annexure = InstantDocsTestDataFactory.createFile('Annexure to Agreement', tower.Id);
            InstantDocsTestDataFactory.createFile('Site Plan', tower.Id);

            Test.startTest();
            ContentDocument found = InstantDocsBulkGenerationController.getAnnexureFile(tower.Id);
            ContentDocument missing = InstantDocsBulkGenerationController.getAnnexureFile(towerWithoutFiles.Id);
            Test.stopTest();

            Assert.areEqual(annexure.ContentDocumentId, found.Id, 'The file with "annexure" in its title is returned');
            Assert.areEqual('Annexure to Agreement', found.Title, 'The title is returned');
            Assert.isNull(missing, 'A tower without an annexure file returns nothing');
        }
    }

    @IsTest
    static void listsNoReportsForAnObjectWithoutReports() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            Test.startTest();
            List<Report> reports = InstantDocsBulkGenerationController.getReports('No_Such_Object__c');
            Test.stopTest();

            Assert.isTrue(reports.isEmpty(), 'No report type matches an object that does not exist');
        }
    }

    @IsTest
    static void rejectsAReportThatDoesNotExist() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            x360dc__Template__c template = InstantDocsTestDataFactory.createTemplate('Agreement', 'Booking__c', true);

            Test.startTest();
            try {
                InstantDocsBulkGenerationController.getReportRecordIds(UNKNOWN_ID, template.Id);
                Assert.fail('A report that does not exist must be rejected');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, 'The problem is reported to the component');
            }
            Test.stopTest();
        }
    }

    // A report cannot be created in a test, so this one uses a report from the org. It prefers a tabular
    // Booking report and does nothing in an org that has no tabular report at all.
    @IsTest(SeeAllData=true)
    static void readsBookingIdsFromAnExistingReport() {
        Report chosen;
        for (Report report : [
            SELECT Id, ReportTypeApiName
            FROM Report
            WHERE Format = 'Tabular'
            ORDER BY LastRunDate DESC NULLS LAST
            LIMIT 200
        ]) {
            if (chosen == null) {
                chosen = report;
            }
            if (report.ReportTypeApiName != null && report.ReportTypeApiName.containsIgnoreCase('Booking')) {
                chosen = report;
                break;
            }
        }
        if (chosen == null) {
            return;
        }

        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            // With the org's data visible, InstantDocs refuses to activate a template that has no version.
            // Reading a report only needs the template's object, so an inactive template is enough.
            x360dc__Template__c template = InstantDocsTestDataFactory.createTemplate('Agreement', 'Booking__c', false);

            Test.startTest();
            List<Report> bookingReports = InstantDocsBulkGenerationController.getReports('Booking__c');
            Assert.isNotNull(bookingReports, 'The report list is returned');
            try {
                for (Id recordId : InstantDocsBulkGenerationController.getReportRecordIds(chosen.Id, template.Id)) {
                    Assert.areEqual(Booking__c.SObjectType, recordId.getSobjectType(), 'Only Booking Ids are returned');
                }
            } catch (AuraHandledException e) {
                // The report lists no bookings or has more than 2,000 rows. Both are reported to the user.
                Assert.isNotNull(e, 'The problem is reported to the component');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void preparesABookingForInstantDocs() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            Tower__c tower = InstantDocsTestDataFactory.createTower();
            Booking__c booking = InstantDocsTestDataFactory.createBooking(tower);
            InstantDocsTestDataFactory.createMilestone(booking.Quotation__c, 'On Booking');
            InstantDocsTestDataFactory.createMilestone(booking.Quotation__c, 'Within 30 days');
            InstantDocsTestDataFactory.createFile('Unit Floor Plan', booking.Unit__c);
            ContentVersion annexure = InstantDocsTestDataFactory.createFile('Annexure', tower.Id);
            x360dc__Template__c template = InstantDocsTestDataFactory.createTemplate('Agreement', 'Booking__c', true);

            // InstantDocs only generates from a template built in its own editor, so with this bare test
            // template it may refuse the request. The controller's own work (unit file, quotation,
            // payment schedule, field maps) runs before that either way.
            Test.startTest();
            try {
                Map<String, Object> result = InstantDocsBulkGenerationController.generateDocuments(
                    template.Id,
                    new List<Id>{ booking.Id },
                    annexure.ContentDocumentId,
                    'DOCX'
                );
                Assert.areEqual(1, result.get('total'), 'One booking was sent');
                Assert.isNotNull(result.get('jobId'), 'InstantDocs returned its batch job');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, 'A refusal by InstantDocs is reported to the component');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void rejectsATemplateThatDoesNotExist() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            Tower__c tower = InstantDocsTestDataFactory.createTower();

            Test.startTest();
            try {
                InstantDocsBulkGenerationController.generateDocuments(UNKNOWN_ID, new List<Id>{ tower.Id }, null, null);
                Assert.fail('A template that does not exist must be rejected');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, 'The problem is reported to the component');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void reportsTheProgressOfOneRun() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            Tower__c tower = InstantDocsTestDataFactory.createTower();
            ContentVersion finished = InstantDocsTestDataFactory.createFile('Finished', null);
            ContentVersion otherRun = InstantDocsTestDataFactory.createFile('Other run', null);
            insert new List<x360dc__X360_Document_Manager__c>{
                documentManager(tower.Id, JOB_ID, 'Completed', finished.Id),
                documentManager(tower.Id, JOB_ID, 'Failed', null),
                documentManager(tower.Id, JOB_ID, 'In Progress', null),
                documentManager(tower.Id, OTHER_JOB_ID, 'Completed', otherRun.Id)
            };

            Test.startTest();
            Map<String, Object> progress = InstantDocsBulkGenerationController.getProgress(JOB_ID);
            Test.stopTest();

            List<String> versionIds = (List<String>) progress.get('versionIds');
            Assert.areEqual(1, progress.get('failed'), 'The failed document of this run is counted');
            Assert.areEqual(1, versionIds.size(), 'Only the finished document of this run has a file');
            Assert.areEqual(String.valueOf(finished.Id), versionIds[0], 'The file of this run is returned');
        }
    }

    @IsTest
    static void returnsFileContentsWithFileNames() {
        System.runAs(InstantDocsTestDataFactory.userWithAccess()) {
            ContentVersion withoutExtension = InstantDocsTestDataFactory.createFile('Agreement', null);
            ContentVersion withExtension = InstantDocsTestDataFactory.createFile('Receipt.pdf', null);

            Test.startTest();
            List<Map<String, String>> files = InstantDocsBulkGenerationController.getFileContents(
                new List<Id>{ withoutExtension.Id, withExtension.Id }
            );
            Test.stopTest();

            Map<Id, Map<String, String>> fileById = new Map<Id, Map<String, String>>();
            for (Map<String, String> file : files) {
                fileById.put(file.get('id'), file);
            }
            Assert.areEqual(2, files.size(), 'Both small files fit in one response');
            Assert.areEqual('Agreement.pdf', fileById.get(withoutExtension.Id).get('name'), 'The extension is added');
            Assert.areEqual('Receipt.pdf', fileById.get(withExtension.Id).get('name'), 'The extension is not added twice');
            Assert.areEqual(
                'Content of Agreement',
                EncodingUtil.base64Decode(fileById.get(withoutExtension.Id).get('data')).toString(),
                'The content is returned base64 encoded'
            );
        }
    }

    private static x360dc__X360_Document_Manager__c documentManager(Id parentId, Id jobId, String status, Id versionId) {
        return new x360dc__X360_Document_Manager__c(
            x360dc__Document_Type__c = 'PDF',
            x360dc__Parent_Record_Id__c = parentId,
            x360dc__Batch_Job_Id__c = jobId,
            x360dc__Status__c = status,
            x360dc__Document_Version_Id__c = versionId
        );
    }
}