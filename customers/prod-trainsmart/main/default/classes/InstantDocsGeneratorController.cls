public with sharing class InstantDocsGeneratorController {
  private static final String DOC_TYPE = 'DOCX';
  private static final String SIGNER2_NAME = 'Jessica Rossi';
  private static final String SIGNER2_EMAIL = System.Label.DrobBox_Sign_Signer2;

  @AuraEnabled(cacheable=true)
  public static Map<String, List<Option>> getTemplatesByGroup() {
    Map<String, List<Option>> templatesByGroup = new Map<String, List<Option>>();
    // GroupList__c is a long text area, so it cannot be filtered in SOQL
    for (x360dc__Template__c template : [
      SELECT Id, Name, GroupList__c
      FROM x360dc__Template__c
      ORDER BY Name
    ]) {
      if (String.isBlank(template.GroupList__c)) {
        continue;
      }
      for (String groupName : template.GroupList__c.split(',')) {
        groupName = groupName.trim();
        if (String.isBlank(groupName)) {
          continue;
        }
        if (!templatesByGroup.containsKey(groupName)) {
          templatesByGroup.put(groupName, new List<Option>());
        }
        templatesByGroup.get(groupName)
          .add(new Option(template.Name, template.Id));
      }
    }
    return templatesByGroup;
  }

  @AuraEnabled
  public static List<Doc> generateDocuments(Id recordId, List<Id> templateIds) {
    String objectApiName = getObjectApiName(recordId);
    Map<Id, String> templateNames = getTemplateNames(templateIds);

    List<x360dc.DocumentGeneration.CreateDocManagerInput> inputs = new List<x360dc.DocumentGeneration.CreateDocManagerInput>();
    for (Id templateId : templateIds) {
      x360dc.DocumentGeneration.CreateDocManagerInput input = new x360dc.DocumentGeneration.CreateDocManagerInput();
      input.templateId = templateId;
      input.parentRecordId = recordId;
      input.parentObjectName = objectApiName;
      input.documentType = DOC_TYPE;
      inputs.add(input);
    }

    List<x360dc.DocumentGeneration.CreateDocManagerOutput> outputs;
    try {
      outputs = x360dc.DocumentGeneration.createDocumentManagers(inputs);
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }

    // Outputs are returned in the same order as the inputs
    List<Doc> docs = new List<Doc>();
    for (Integer i = 0; i < outputs.size(); i++) {
      Doc doc = new Doc(templateIds[i], templateNames.get(templateIds[i]));
      if (outputs[i].isSuccess) {
        doc.documentManagerId = outputs[i].documentManagerId;
        doc.status = 'Draft';
      } else {
        doc.status = 'Failed';
        doc.error = outputs[i].errorMessage;
      }
      docs.add(doc);
    }
    return docs;
  }

  @AuraEnabled
  public static List<Doc> getDocumentStatuses(List<Id> documentManagerIds) {
    List<x360dc__X360_Document_Manager__c> managers = [
      SELECT
        Id,
        x360dc__Status__c,
        x360dc__Fail_Reason__c,
        x360dc__Document_Version_Id__c,
        x360dc__Template__c,
        x360dc__Template__r.Name
      FROM x360dc__X360_Document_Manager__c
      WHERE Id IN :documentManagerIds
    ];

    Set<Id> versionIds = new Set<Id>();
    for (x360dc__X360_Document_Manager__c manager : managers) {
      if (String.isNotBlank(manager.x360dc__Document_Version_Id__c)) {
        versionIds.add(Id.valueOf(manager.x360dc__Document_Version_Id__c));
      }
    }
    Map<Id, Id> documentIdByVersionId = new Map<Id, Id>();
    for (ContentVersion version : [
      SELECT Id, ContentDocumentId
      FROM ContentVersion
      WHERE Id IN :versionIds AND IsLatest = TRUE
      ORDER BY CreatedDate
    ]) {
      documentIdByVersionId.put(version.Id, version.ContentDocumentId);
    }

    List<Doc> docs = new List<Doc>();
    for (x360dc__X360_Document_Manager__c manager : managers) {
      Doc doc = new Doc(
        manager.x360dc__Template__c,
        manager.x360dc__Template__r.Name
      );
      doc.documentManagerId = manager.Id;
      doc.status = manager.x360dc__Status__c;
      doc.error = manager.x360dc__Status__c == 'Failed'
        ? manager.x360dc__Fail_Reason__c
        : null;
      if (String.isNotBlank(manager.x360dc__Document_Version_Id__c)) {
        doc.contentDocumentId = documentIdByVersionId.get(
          Id.valueOf(manager.x360dc__Document_Version_Id__c)
        );
      }
      docs.add(doc);
    }
    return docs;
  }

  @AuraEnabled
  public static String sendForSignature(
    Id recordId,
    List<Id> contentDocumentIds,
    String signerName,
    String signerEmail
  ) {
    HelloSign.HelloSignDocumentService.Signer signer = new HelloSign.HelloSignDocumentService.Signer();
    signer.name = signerName;
    signer.email = signerEmail;
    signer.order = 1;

    // Signer 2 receives the request only after signer 1 has signed
    HelloSign.HelloSignDocumentService.Signer signer2 = new HelloSign.HelloSignDocumentService.Signer();
    signer2.name = SIGNER2_NAME;
    signer2.email = SIGNER2_EMAIL;
    signer2.order = 2;

    List<HelloSign.HelloSignDocumentService.Document> documents = new List<HelloSign.HelloSignDocumentService.Document>();
    // Documents are sent in the order their content versions were generated
    for (Id contentDocumentId : contentDocumentIds) {
      HelloSign.HelloSignDocumentService.Document document = new HelloSign.HelloSignDocumentService.Document();
      document.recordId = contentDocumentId;
      documents.add(document);
    }

    HelloSign.HelloSignDocumentService.SignatureRequest request = new HelloSign.HelloSignDocumentService.SignatureRequest();
    request.subject = 'Please Sign Your Agreements';
    request.message = 'Please review and sign the attached documents.';
    request.testMode = false;
    request.signers = new List<HelloSign.HelloSignDocumentService.Signer>{
      signer,
      signer2
    };
    request.useTextTags = true;

    HelloSign.HelloSignDocumentService.SendSignatureResponse response;
    try {
      response = HelloSign.HelloSignDocumentService.sendSignature(
        recordId,
        documents,
        request
      );
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
    if (
      response == null ||
      response.errorOccurred == true ||
      String.isNotBlank(response.error)
    ) {
      throw new AuraHandledException(
        response != null && String.isNotBlank(response.error)
          ? response.error
          : 'Dropbox Sign did not return a signature request. See the HelloSign Log records for details.'
      );
    }
    return response.signatureRequestId;
  }

  @AuraEnabled
  public static Map<String, String> getSigner(Id recordId) {
    SObject record = Database.query(
      'SELECT Name, Email__c FROM ' +
        getObjectApiName(recordId) +
        ' WHERE Id = :recordId'
    );
    return new Map<String, String>{
      'name' => (String) record.get('Name'),
      'email' => (String) record.get('Email__c')
    };
  }

  @TestVisible
  private static String getObjectApiName(Id recordId) {
    return recordId.getSObjectType().getDescribe().getName();
  }

  @TestVisible
  private static Map<Id, String> getTemplateNames(List<Id> templateIds) {
    Map<Id, String> templateNames = new Map<Id, String>();
    for (x360dc__Template__c template : [
      SELECT Id, Name
      FROM x360dc__Template__c
      WHERE Id IN :templateIds
    ]) {
      templateNames.put(template.Id, template.Name);
    }
    return templateNames;
  }

  public class Option {
    @AuraEnabled
    public String label;
    @AuraEnabled
    public String value;

    Option(String label, String value) {
      this.label = label;
      this.value = value;
    }
  }

  public class Doc {
    @AuraEnabled
    public Id templateId;
    @AuraEnabled
    public String templateName;
    @AuraEnabled
    public Id documentManagerId;
    @AuraEnabled
    public String status;
    @AuraEnabled
    public String error;
    @AuraEnabled
    public Id contentDocumentId;

    Doc(Id templateId, String templateName) {
      this.templateId = templateId;
      this.templateName = templateName;
    }
  }
}
