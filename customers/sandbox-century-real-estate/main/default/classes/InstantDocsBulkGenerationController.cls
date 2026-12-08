/**
 * Controller for the instantDocsBulkGeneration component.
 * Lists the InstantDocs templates of a tower and the reports of an object, then starts
 * an InstantDocs bulk generation for the records a report returns.
 */
public with sharing class InstantDocsBulkGenerationController {
  private static final String CREATED_FROM = 'Report - All Records';
  private static final String DEFAULT_DOCUMENT_TYPE = 'PDF';

  @AuraEnabled(cacheable=true)
  public static List<X360_InstantDocs_Document_Template__c> getDocumentTemplates(
    Id towerId
  ) {
    return [
      SELECT
        Id,
        Document_Type__c,
        Annexure__c,
        Template__c,
        Template__r.Name,
        Template__r.x360dc__Document_Name__c,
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
        SELECT ContentDocument.Title, ContentDocument.LatestPublishedVersionId
        FROM ContentDocumentLink
        WHERE
          LinkedEntityId = :towerId
          AND ContentDocument.Title LIKE '%annexure%'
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
      if (
        report.ReportTypeApiName != null &&
        report.ReportTypeApiName.containsIgnoreCase(keyword)
      ) {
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
      String keyPrefix = Schema.describeSObjects(
          new List<String>{ objectName }
        )[0]
        .getKeyPrefix();

      // A report run returns at most 2,000 detail rows.
      Reports.ReportResults results = Reports.ReportManager.runReport(
        reportId,
        true
      );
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
        for (
          Reports.ReportDetailRow row : ((Reports.ReportFactWithDetails) fact)
            .getRows()
        ) {
          for (Reports.ReportDataCell cell : row.getDataCells()) {
            Object value = cell.getValue();
            if (
              value instanceof Id && String.valueOf(value).startsWith(keyPrefix)
            ) {
              recordIds.add(Id.valueOf(String.valueOf(value)));
            }
          }
        }
      }
      if (recordIds.isEmpty()) {
        throw new IllegalArgumentException(
          'No ' +
            objectName +
            ' records were found in the report. Add the record name or Id as a report column.'
        );
      }
      return new List<Id>(recordIds);
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static Map<String, Object> generateDocuments(
    Id templateId,
    List<Id> recordIds
  ) {
    try {
      x360dc__Template__c template = [
        SELECT x360dc__SObject_Name__c, x360dc__Document_Type__c
        FROM x360dc__Template__c
        WHERE Id = :templateId
        WITH USER_MODE
      ];
      String objectName = template.x360dc__SObject_Name__c;

      String documentType = template.x360dc__Document_Type__c;
      if (String.isBlank(documentType) || documentType == 'Any') {
        documentType = DEFAULT_DOCUMENT_TYPE;
      }
      String soql =
        'SELECT Id FROM ' +
        objectName +
        ' WHERE Id IN (\'' +
        String.join(recordIds, '\',\'') +
        '\')';

      // dispatch returns the Id of the batch job it starts. InstantDocs writes the same Id to
      // x360dc__Batch_Job_Id__c on every document of the run, so it identifies this run exactly.
      String jobId = x360dc.DocumentGeneration.dispatch(
        soql,
        objectName,
        templateId,
        documentType,
        CREATED_FROM
      );

      return new Map<String, Object>{
        'jobId' => jobId,
        'total' => recordIds.size()
      };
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
    return new Map<String, Object>{
      'failed' => failed,
      'versionIds' => versionIds
    };
  }
}
