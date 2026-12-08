public with sharing class CallAnchorRecordingController {
  // Files above this are not streamed through Apex (heap limit); the player falls back to the download URL.
  @TestVisible
  static final Integer MAX_STREAM_BYTES = 2000000;

  public class Recording {
    @AuraEnabled
    public Id documentId { get; set; }
    @AuraEnabled
    public Id versionId { get; set; }
    @AuraEnabled
    public String title { get; set; }
    @AuraEnabled
    public Integer size { get; set; }
    @AuraEnabled
    public Boolean streamable { get; set; }
    @AuraEnabled
    public String externalUrl { get; set; }
  }

  // Naiknavare: the player opens from a CallAnchor Log. The Recording URL lives on the log, and
  // Call Anchor attaches .m4a Files to the call Task (Call_Task_Id__c), so Files on both are read.
  @AuraEnabled(cacheable=true)
  public static List<Recording> getRecordings(Id recordId) {
    if (
      recordId == null ||
      recordId.getSObjectType() != CallAnchor_Log__c.SObjectType
    ) {
      throw new AuraHandledException(
        'Open this player from a CallAnchor Log record.'
      );
    }
    try {
      List<CallAnchor_Log__c> logs = (List<CallAnchor_Log__c>) Security.stripInaccessible(
          AccessType.READABLE,
          [
            SELECT Id, Call_Task_Id__c, Call_Anchor_Recording_Url__c
            FROM CallAnchor_Log__c
            WHERE Id = :recordId
            WITH USER_MODE
          ]
        )
        .getRecords();
      if (logs.isEmpty()) {
        throw new AuraHandledException(
          'This CallAnchor Log is unavailable or you do not have access.'
        );
      }
      CallAnchor_Log__c callLog = logs[0];

      Set<Id> linkedIds = new Set<Id>{ recordId };
      Id taskId = taskIdOf(callLog);
      if (taskId != null)
        linkedIds.add(taskId);

      Set<Id> documentIds = new Set<Id>();
      for (ContentDocumentLink link : [
        SELECT ContentDocumentId
        FROM ContentDocumentLink
        WHERE LinkedEntityId IN :linkedIds
        WITH USER_MODE
      ]) {
        documentIds.add(link.ContentDocumentId);
      }
      List<Recording> recordings = new List<Recording>();
      if (!documentIds.isEmpty()) {
        for (ContentVersion version : [
          SELECT Id, ContentDocumentId, Title, ContentSize
          FROM ContentVersion
          WHERE
            ContentDocumentId IN :documentIds
            AND IsLatest = TRUE
            AND FileExtension = 'm4a'
          WITH USER_MODE
          ORDER BY CreatedDate DESC, Id DESC
        ]) {
          Recording recording = new Recording();
          recording.documentId = version.ContentDocumentId;
          recording.versionId = version.Id;
          recording.title = version.Title;
          recording.size = version.ContentSize;
          recording.streamable =
            version.ContentSize != null &&
            version.ContentSize <= MAX_STREAM_BYTES;
          recordings.add(recording);
        }
      }
      // The log holds one Call Anchor link, so only pair it when it cannot be ambiguous.
      String externalUrl = recordingUrlOf(callLog);
      if (externalUrl != null && recordings.size() <= 1) {
        if (recordings.isEmpty()) {
          Recording recording = new Recording();
          recording.title = 'Call Anchor recording';
          recording.streamable = false;
          recordings.add(recording);
        }
        recordings[0].externalUrl = externalUrl;
      }
      return recordings;
    } catch (QueryException ex) {
      throw new AuraHandledException(
        'Unable to read recordings. Ask your administrator to check CallAnchor Log and Salesforce Files access.'
      );
    }
  }

  // Returns the file as base64 so the player can play it without Salesforce's file-domain redirects.
  @AuraEnabled
  public static String getRecordingData(Id versionId) {
    if (
      versionId == null ||
      versionId.getSObjectType() != ContentVersion.SObjectType
    ) {
      throw new AuraHandledException('Recording not found.');
    }
    List<ContentVersion> versions = [
      SELECT ContentSize
      FROM ContentVersion
      WHERE Id = :versionId
      WITH USER_MODE
    ];
    if (versions.isEmpty()) {
      throw new AuraHandledException(
        'This recording is unavailable or you do not have access.'
      );
    }
    if (versions[0].ContentSize > MAX_STREAM_BYTES) {
      throw new AuraHandledException(
        'This recording is too large to stream here. Use Open File.'
      );
    }
    ContentVersion version = [
      SELECT VersionData
      FROM ContentVersion
      WHERE Id = :versionId
      WITH USER_MODE
    ];
    return EncodingUtil.base64Encode(version.VersionData);
  }

  // A field stripped for lack of access is unset; reading it would throw.
  private static Id taskIdOf(CallAnchor_Log__c callLog) {
    if (
      !callLog.isSet('Call_Task_Id__c') ||
      String.isBlank(callLog.Call_Task_Id__c)
    )
      return null;
    try {
      Id taskId = Id.valueOf(callLog.Call_Task_Id__c);
      return taskId.getSObjectType() == Task.SObjectType ? taskId : null;
    } catch (Exception e) {
      return null;
    }
  }

  private static String recordingUrlOf(CallAnchor_Log__c callLog) {
    String url = callLog.isSet('Call_Anchor_Recording_Url__c')
      ? callLog.Call_Anchor_Recording_Url__c
      : null;
    return String.isNotBlank(url) && url.startsWithIgnoreCase('https://')
      ? url
      : null;
  }
}
