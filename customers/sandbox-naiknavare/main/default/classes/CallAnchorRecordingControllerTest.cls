@IsTest
private class CallAnchorRecordingControllerTest {
  private static final String URL = 'https://app.360callanchor.com/api/public/recordings/play?t=abc';

  @TestSetup
  static void grantAccess() {
    // Log fields are granted only through the Call Anchor permission sets.
    // Skip sets the running user already has (the org assigns them to admins and users).
    List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
    for (PermissionSet permissionSet : [
      SELECT Id
      FROM PermissionSet
      WHERE
        Name IN ('Call_Anchor_Access', 'Call_Anchor_Recording_Player')
        AND Id NOT IN (
          SELECT PermissionSetId
          FROM PermissionSetAssignment
          WHERE AssigneeId = :UserInfo.getUserId()
        )
    ]) {
      assignments.add(
        new PermissionSetAssignment(
          AssigneeId = UserInfo.getUserId(),
          PermissionSetId = permissionSet.Id
        )
      );
    }
    insert assignments;
  }

  // runAs makes the permission sets assigned in setup take effect.
  private static List<CallAnchorRecordingController.Recording> recordingsFor(
    Id recordId
  ) {
    List<CallAnchorRecordingController.Recording> results;
    System.runAs(new User(Id = UserInfo.getUserId())) {
      results = CallAnchorRecordingController.getRecordings(recordId);
    }
    return results;
  }
  private static String dataFor(Id versionId) {
    String data;
    System.runAs(new User(Id = UserInfo.getUserId())) {
      data = CallAnchorRecordingController.getRecordingData(versionId);
    }
    return data;
  }

  private static CallAnchor_Log__c makeLog(String taskId, String url) {
    CallAnchor_Log__c record = new CallAnchor_Log__c(
      Call_Task_Id__c = taskId,
      Call_Anchor_Recording_Url__c = url
    );
    insert record;
    return record;
  }
  private static Task makeTask() {
    Task record = new Task(Subject = 'Recording player test');
    insert record;
    return record;
  }
  private static ContentVersion addFile(
    Id parentId,
    String title,
    String extension
  ) {
    ContentVersion version = new ContentVersion(
      Title = title,
      PathOnClient = title + '.' + extension,
      VersionData = Blob.valueOf('Synthetic test data, not playable audio'),
      FirstPublishLocationId = parentId
    );
    insert version;
    return [
      SELECT Id, ContentDocumentId
      FROM ContentVersion
      WHERE Id = :version.Id
    ];
  }

  @IsTest
  static void readsM4aFromCallTaskAndLog() {
    Task callTask = makeTask();
    CallAnchor_Log__c target = makeLog(callTask.Id, null);
    addFile(callTask.Id, 'Call on task', 'm4a');
    addFile(target.Id, 'Call on log', 'm4a');
    addFile(target.Id, 'Notes', 'txt');
    addFile(makeTask().Id, 'Other task call', 'm4a');
    List<CallAnchorRecordingController.Recording> results = recordingsFor(
      target.Id
    );
    System.assertEquals(2, results.size());
    for (CallAnchorRecordingController.Recording recording : results) {
      System.assert(recording.streamable);
      System.assertEquals(null, recording.externalUrl);
    }
  }
  @IsTest
  static void returnsLatestVersionOnly() {
    CallAnchor_Log__c target = makeLog(null, null);
    ContentVersion original = addFile(target.Id, 'Call one', 'm4a');
    ContentVersion latest = new ContentVersion(
      Title = 'Call one revised',
      PathOnClient = 'revised.m4a',
      VersionData = Blob.valueOf('New synthetic version'),
      ContentDocumentId = original.ContentDocumentId
    );
    insert latest;
    List<CallAnchorRecordingController.Recording> results = recordingsFor(
      target.Id
    );
    System.assertEquals(1, results.size());
    System.assertEquals(latest.Id, results[0].versionId);
    System.assertEquals('Call one revised', results[0].title);
  }
  @IsTest
  static void pairsUrlWithSingleRecording() {
    Task callTask = makeTask();
    CallAnchor_Log__c record = makeLog(callTask.Id, URL);
    addFile(callTask.Id, 'Call', 'm4a');
    List<CallAnchorRecordingController.Recording> results = recordingsFor(
      record.Id
    );
    System.assertEquals(1, results.size());
    System.assertEquals(URL, results[0].externalUrl);
  }
  @IsTest
  static void urlOnlyLogStillGetsAPlayer() {
    CallAnchor_Log__c record = makeLog('not-an-id', URL);
    List<CallAnchorRecordingController.Recording> results = recordingsFor(
      record.Id
    );
    System.assertEquals(1, results.size());
    System.assertEquals(null, results[0].versionId);
    System.assertEquals(URL, results[0].externalUrl);
  }
  @IsTest
  static void urlNotPairedWhenSeveralRecordings() {
    CallAnchor_Log__c record = makeLog(null, URL);
    addFile(record.Id, 'Call A', 'm4a');
    addFile(record.Id, 'Call B', 'm4a');
    for (
      CallAnchorRecordingController.Recording recording : recordingsFor(
        record.Id
      )
    ) {
      System.assertEquals(null, recording.externalUrl);
    }
  }
  @IsTest
  static void nonHttpsUrlIgnoredAndNoFilesEmpty() {
    CallAnchor_Log__c record = makeLog(
      UserInfo.getUserId(),
      'http://insecure.example.com/x'
    );
    System.assertEquals(0, recordingsFor(record.Id).size());
  }
  @IsTest
  static void streamsRecordingData() {
    ContentVersion version = addFile(makeLog(null, null).Id, 'Call', 'm4a');
    String data = dataFor(version.Id);
    System.assertEquals(
      'Synthetic test data, not playable audio',
      EncodingUtil.base64Decode(data).toString()
    );
  }
  @IsTest
  static void streamRejectsBadIds() {
    ContentVersion removed = addFile(makeLog(null, null).Id, 'Gone', 'm4a');
    delete new ContentDocument(Id = removed.ContentDocumentId);
    for (
      Id invalidId : new List<Id>{ null, UserInfo.getUserId(), removed.Id }
    ) {
      Boolean rejected = false;
      try {
        dataFor(invalidId);
      } catch (AuraHandledException ex) {
        rejected = true;
      }
      System.assert(
        rejected,
        'Must reject missing, wrong-type and deleted IDs'
      );
    }
  }
  @IsTest
  static void rejectsMissingWrongTypeAndDeletedIds() {
    CallAnchor_Log__c removed = makeLog(null, null);
    delete removed;
    for (
      Id invalidId : new List<Id>{ null, UserInfo.getUserId(), removed.Id }
    ) {
      Boolean rejected = false;
      try {
        recordingsFor(invalidId);
      } catch (AuraHandledException ex) {
        rejected = true;
      }
      System.assert(rejected, 'Must reject missing, non-log and deleted IDs');
    }
  }
}
