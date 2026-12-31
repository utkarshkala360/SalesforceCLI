/**
 * Test data for the InstantDocs generation controllers: a tower with its project, a booking on that
 * tower, InstantDocs templates and files.
 */
@IsTest
public class InstantDocsTestDataFactory {
    private static final String PERMISSION_SET = 'X360_InstantDocs_Bulk_Document_Generation';

    // Booking automation in this org can make HTTP callouts. Tests answer them with an empty success.
    public class AnyCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setBody('{}');
            return response;
        }
    }

    // The running user, with the components' permission set assigned. The controllers query in user
    // mode, so without it a test fails wherever the user's profile has no access to the new fields.
    // Use it as System.runAs(InstantDocsTestDataFactory.userWithAccess()) { ... }.
    public static User userWithAccess() {
        User currentUser = new User(Id = UserInfo.getUserId());
        System.runAs(currentUser) {
            List<PermissionSet> permissionSets = [SELECT Id FROM PermissionSet WHERE Name = :PERMISSION_SET];
            if (!permissionSets.isEmpty()) {
                Integer assignments = [
                    SELECT COUNT()
                    FROM PermissionSetAssignment
                    WHERE AssigneeId = :currentUser.Id AND PermissionSetId = :permissionSets[0].Id
                ];
                if (assignments == 0) {
                    insert new PermissionSetAssignment(
                        AssigneeId = currentUser.Id,
                        PermissionSetId = permissionSets[0].Id
                    );
                }
            }
        }
        return currentUser;
    }

    // A tower under a new project. The returned record has its Project__c set.
    public static Tower__c createTower() {
        // Property Type and RERA Project Name are required by validation rules on Project.
        // Project Code and Minimum Blocking Amount are required fields in production. The code is
        // unique across the org and five characters long, so each project gets a random one.
        Project__c project = new Project__c(
            Name = 'Test Project',
            RERA_Project_Name__c = 'Test RERA Project',
            Property_Type__c = firstActiveValue(Project__c.Property_Type__c),
            Project_Code__c = randomText(5),
            Minimum_Blocking_Amount__c = 50000
        );
        fillRequiredFields(project);
        insert project;

        Tower__c tower = new Tower__c(Name = 'Test Tower', Project__c = project.Id);
        fillRequiredFields(tower);
        insert tower;
        return tower;
    }

    // A booking with its quotation, on a new unit of the tower. Pass null for a booking without a unit.
    // The returned record has its Unit__c and Quotation__c set.
    public static Booking__c createBooking(Tower__c tower) {
        Test.setMock(HttpCalloutMock.class, new AnyCallout());

        Id unitId;
        if (tower != null) {
            Unit__c unit = new Unit__c(Name = 'Test Unit', Tower__c = tower.Id, Project__c = tower.Project__c);
            fillRequiredFields(unit);
            insert unit;
            unitId = unit.Id;
        }

        Opportunity opportunity = new Opportunity(
            Name = 'Test Opportunity',
            StageName = firstActiveValue(Opportunity.StageName),
            CloseDate = Date.today().addDays(30)
        );
        fillRequiredFields(opportunity);
        insert opportunity;

        Quotation__c quotation = new Quotation__c(Opportunity__c = opportunity.Id, Unit__c = unitId);
        fillRequiredFields(quotation);
        insert quotation;

        // Booking Date is a required field in production.
        Booking__c booking = new Booking__c(
            Quotation__c = quotation.Id,
            Unit__c = unitId,
            Booking_Date__c = Datetime.now()
        );
        fillRequiredFields(booking);
        insert booking;
        return booking;
    }

    // A payment milestone of the quotation.
    public static Payment_Milestones__c createMilestone(Id quotationId, String milestoneName) {
        Payment_Milestones__c milestone = new Payment_Milestones__c(
            Quotation__c = quotationId,
            Milestone_Name__c = milestoneName
        );
        fillRequiredFields(milestone);
        insert milestone;
        return milestone;
    }

    // An InstantDocs template built on the given object.
    public static x360dc__Template__c createTemplate(String name, String objectName, Boolean isActive) {
        x360dc__Template__c template = new x360dc__Template__c(
            Name = name,
            x360dc__SObject_Name__c = objectName,
            x360dc__Document_Name__c = name + ' Document',
            x360dc__IsActive__c = isActive
        );
        insert template;
        return template;
    }

    // The Document Type values this org allows on a template link. The picklist is restricted and
    // production's values differ from the sandbox's, so tests take them from here and never name one.
    // Holds a single null when the org has no active value; Document Type is not required.
    public static List<String> documentTypes() {
        List<String> types = new List<String>();
        for (
            Schema.PicklistEntry entry : X360_InstantDocs_Document_Template__c.Document_Type__c.getDescribe()
                .getPicklistValues()
        ) {
            if (entry.isActive()) {
                types.add(entry.getValue());
            }
        }
        if (types.isEmpty()) {
            types.add(null);
        }
        return types;
    }

    // Makes the template available on the tower under a Document Type.
    public static X360_InstantDocs_Document_Template__c linkTemplate(
        Tower__c tower,
        x360dc__Template__c template,
        String documentType,
        Boolean annexure
    ) {
        X360_InstantDocs_Document_Template__c link = new X360_InstantDocs_Document_Template__c(
            Name = template.Name,
            Project__c = tower.Project__c,
            Tower__c = tower.Id,
            Template__c = template.Id,
            Document_Type__c = documentType,
            Annexure__c = annexure
        );
        insert link;
        return link;
    }

    // A PDF file whose content is "Content of <title>", attached to the record when one is given.
    // The returned record has its ContentDocumentId set.
    public static ContentVersion createFile(String title, Id recordId) {
        ContentVersion version = new ContentVersion(
            Title = title,
            PathOnClient = title + '.pdf',
            VersionData = Blob.valueOf('Content of ' + title),
            FirstPublishLocationId = recordId
        );
        insert version;
        return [SELECT Id, Title, ContentDocumentId FROM ContentVersion WHERE Id = :version.Id];
    }

    // Gives a value to every field the org requires on create that the test left empty. Production
    // requires fields the sandbox does not, so they cannot all be listed by name. Lookups are skipped
    // because a related record cannot be invented, and validation rules are not covered by this.
    private static void fillRequiredFields(SObject record) {
        for (Schema.SObjectField field : record.getSObjectType().getDescribe().fields.getMap().values()) {
            Schema.DescribeFieldResult info = field.getDescribe();
            Boolean isRequired = info.isCreateable() && !info.isNillable() && !info.isDefaultedOnCreate();
            if (!isRequired || record.get(field) != null) {
                continue;
            }
            switch on info.getType() {
                when STRING, TEXTAREA {
                    record.put(field, randomText(Math.min(info.getLength(), 12)));
                }
                when PICKLIST, MULTIPICKLIST {
                    record.put(field, firstActiveValue(field));
                }
                when CURRENCY, DOUBLE, PERCENT {
                    record.put(field, Decimal.valueOf(1));
                }
                when INTEGER {
                    record.put(field, 1);
                }
                when DATE {
                    record.put(field, Date.today());
                }
                when DATETIME {
                    record.put(field, Datetime.now());
                }
                when EMAIL {
                    record.put(field, 'test@example.com');
                }
                when PHONE {
                    record.put(field, '9999999999');
                }
                when URL {
                    record.put(field, 'https://example.com');
                }
                when else {
                    continue;
                }
            }
        }
    }

    // Random letters and digits, so values in unique fields do not collide with existing records.
    private static String randomText(Integer length) {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(length).toUpperCase();
    }

    private static String firstActiveValue(Schema.SObjectField picklistField) {
        for (Schema.PicklistEntry entry : picklistField.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                return entry.getValue();
            }
        }
        return null;
    }
}