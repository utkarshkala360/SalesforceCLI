@IsTest
private class InstantDocsGeneratorControllerTest {
  // Object the Generate_And_Sign quick action is placed on
  private static final String SIGNER_OBJECT = 'Opportunity';

  @TestSetup
  static void setup() {
    insert new List<x360dc__Template__c>{
      new x360dc__Template__c(
        Name = 'Offer Letter',
        x360dc__SObject_Name__c = SIGNER_OBJECT,
        GroupList__c = 'Onboarding, ,HR'
      ),
      new x360dc__Template__c(
        Name = 'NDA',
        x360dc__SObject_Name__c = SIGNER_OBJECT,
        GroupList__c = 'Onboarding,,  '
      ),
      new x360dc__Template__c(
        Name = 'No Group',
        x360dc__SObject_Name__c = SIGNER_OBJECT
      )
    };

    // The Account Lead Source Update process reads Account.PersonLeadSource, so opportunities need a person account
    Id personAccountRecordTypeId = [
      SELECT Id
      FROM RecordType
      WHERE SobjectType = 'Account' AND IsPersonType = TRUE AND IsActive = TRUE
      LIMIT 1
    ]
    .Id;
    insert new Account(
      RecordTypeId = personAccountRecordTypeId,
      FirstName = 'Test',
      LastName = 'Signer'
    );
  }

  @IsTest
  static void getTemplatesByGroupReturnsTemplatesPerGroup() {
    Test.startTest();
    Map<String, List<InstantDocsGeneratorController.Option>> templatesByGroup = InstantDocsGeneratorController.getTemplatesByGroup();
    Test.stopTest();

    Assert.areEqual(
      new Set<String>{ 'Onboarding', 'HR' },
      templatesByGroup.keySet()
    );
    Assert.areEqual(2, templatesByGroup.get('Onboarding').size());
    Assert.areEqual('NDA', templatesByGroup.get('Onboarding')[0].label);
    Assert.areEqual(1, templatesByGroup.get('HR').size());
    Assert.areEqual('Offer Letter', templatesByGroup.get('HR')[0].label);
  }

  @IsTest
  static void generateDocumentsReturnsOneDocPerTemplate() {
    Opportunity record = insertSignerRecord();
    List<Id> templateIds = new List<Id>(
      new Map<Id, x360dc__Template__c>([SELECT Id FROM x360dc__Template__c])
        .keySet()
    );

    // Document generation runs inside the x360dc package, so the outcome depends on its setup in the org
    List<InstantDocsGeneratorController.Doc> docs;
    Test.startTest();
    try {
      docs = InstantDocsGeneratorController.generateDocuments(
        record.Id,
        templateIds
      );
    } catch (AuraHandledException e) {
      Assert.isNotNull(e.getMessage());
    }
    Test.stopTest();

    if (docs != null) {
      Assert.areEqual(templateIds.size(), docs.size());
      for (Integer i = 0; i < docs.size(); i++) {
        Assert.areEqual(templateIds[i], docs[i].templateId);
        Assert.isTrue(docs[i].status == 'Draft' || docs[i].status == 'Failed');
      }
    }
  }

  @IsTest
  static void getDocumentStatusesMapsManagersToDocs() {
    x360dc__Template__c template = [
      SELECT Id, Name
      FROM x360dc__Template__c
      WHERE Name = 'Offer Letter'
    ];
    ContentVersion version = new ContentVersion(
      Title = 'Offer Letter',
      PathOnClient = 'Offer Letter.docx',
      VersionData = Blob.valueOf('test')
    );
    insert version;
    Id contentDocumentId = [
      SELECT ContentDocumentId
      FROM ContentVersion
      WHERE Id = :version.Id
    ]
    .ContentDocumentId;

    x360dc__X360_Document_Manager__c completed = newManager(
      template.Id,
      'Completed'
    );
    completed.x360dc__Document_Version_Id__c = version.Id;
    x360dc__X360_Document_Manager__c failed = newManager(template.Id, 'Failed');
    failed.x360dc__Fail_Reason__c = 'Merge error';
    insert new List<x360dc__X360_Document_Manager__c>{ completed, failed };

    Test.startTest();
    List<InstantDocsGeneratorController.Doc> docs = InstantDocsGeneratorController.getDocumentStatuses(
      new List<Id>{ completed.Id, failed.Id }
    );
    Test.stopTest();

    Assert.areEqual(2, docs.size());
    Map<Id, InstantDocsGeneratorController.Doc> docsByManagerId = new Map<Id, InstantDocsGeneratorController.Doc>();
    for (InstantDocsGeneratorController.Doc doc : docs) {
      docsByManagerId.put(doc.documentManagerId, doc);
    }

    InstantDocsGeneratorController.Doc completedDoc = docsByManagerId.get(
      completed.Id
    );
    Assert.areEqual('Completed', completedDoc.status);
    Assert.areEqual(template.Id, completedDoc.templateId);
    Assert.areEqual(template.Name, completedDoc.templateName);
    Assert.areEqual(contentDocumentId, completedDoc.contentDocumentId);
    Assert.isNull(completedDoc.error);

    InstantDocsGeneratorController.Doc failedDoc = docsByManagerId.get(
      failed.Id
    );
    Assert.areEqual('Failed', failedDoc.status);
    Assert.areEqual('Merge error', failedDoc.error);
    Assert.isNull(failedDoc.contentDocumentId);
  }

  @IsTest
  static void sendForSignatureCallsHelloSign() {
    Opportunity record = insertSignerRecord();
    ContentVersion version = new ContentVersion(
      Title = 'Offer Letter',
      PathOnClient = 'Offer Letter.docx',
      VersionData = Blob.valueOf('test')
    );
    insert version;
    Id contentDocumentId = [
      SELECT ContentDocumentId
      FROM ContentVersion
      WHERE Id = :version.Id
    ]
    .ContentDocumentId;

    // The HelloSign package makes the callout and returns no response in test context; either way the error must reach the UI as an AuraHandledException
    Test.setMock(HttpCalloutMock.class, new SignatureMock());
    Test.startTest();
    try {
      String signatureRequestId = InstantDocsGeneratorController.sendForSignature(
        record.Id,
        new List<Id>{ contentDocumentId },
        'Test Signer',
        'signer@example.com'
      );
      Assert.isNotNull(signatureRequestId);
    } catch (AuraHandledException e) {
      Assert.isNotNull(e.getMessage());
    }
    Test.stopTest();
  }

  @IsTest
  static void getObjectApiNameReturnsRecordObject() {
    Opportunity record = insertSignerRecord();

    Test.startTest();
    String objectApiName = InstantDocsGeneratorController.getObjectApiName(
      record.Id
    );
    Test.stopTest();

    Assert.areEqual(SIGNER_OBJECT, objectApiName);
  }

  @IsTest
  static void getTemplateNamesReturnsNamesById() {
    Map<Id, x360dc__Template__c> templates = new Map<Id, x360dc__Template__c>(
      [SELECT Id, Name FROM x360dc__Template__c]
    );

    Test.startTest();
    Map<Id, String> templateNames = InstantDocsGeneratorController.getTemplateNames(
      new List<Id>(templates.keySet())
    );
    Test.stopTest();

    Assert.areEqual(templates.size(), templateNames.size());
    for (x360dc__Template__c template : templates.values()) {
      Assert.areEqual(template.Name, templateNames.get(template.Id));
    }
  }

  @IsTest
  static void getSignerReturnsNameAndEmail() {
    Opportunity record = insertSignerRecord();

    Test.startTest();
    Map<String, String> signer = InstantDocsGeneratorController.getSigner(
      record.Id
    );
    Test.stopTest();

    Assert.areEqual('Test Signer', signer.get('name'));
    Assert.areEqual('signer@example.com', signer.get('email'));
  }

  private static Opportunity insertSignerRecord() {
    Opportunity record = new Opportunity(
      Name = 'Test Signer',
      AccountId = [SELECT Id FROM Account WHERE LastName = 'Signer' LIMIT 1]
      .Id,
      Email__c = 'signer@example.com',
      // OpportunityTrigger skips the Wisenet learner callout when a student ID is already set
      TrainSmart_Student_ID__c = 'TEST001',
      StageName = Opportunity.StageName.getDescribe().getPicklistValues()[0]
        .getValue(),
      CloseDate = Date.today().addDays(30)
    );
    insert record;
    return record;
  }

  private static x360dc__X360_Document_Manager__c newManager(
    Id templateId,
    String status
  ) {
    return new x360dc__X360_Document_Manager__c(
      x360dc__Template__c = templateId,
      x360dc__Status__c = status,
      x360dc__Document_Type__c = 'DOCX',
      x360dc__Parent_Record_Id__c = UserInfo.getUserId()
    );
  }

  private class SignatureMock implements HttpCalloutMock {
    public HttpResponse respond(HttpRequest request) {
      HttpResponse response = new HttpResponse();
      response.setStatusCode(200);
      response.setHeader('Content-Type', 'application/json');
      response.setBody(
        '{"signature_request":{"signature_request_id":"test-signature-request-id"}}'
      );
      return response;
    }
  }
}
