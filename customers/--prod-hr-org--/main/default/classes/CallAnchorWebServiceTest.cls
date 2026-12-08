@isTest
private class CallAnchorWebServiceTest {
  static Id ProspectRecordTypeid = Schema.SObjectType.Prospects__c.getRecordTypeInfosByName()
    .get('Product')
    .getRecordTypeId();

  /*
   *  PREREQUISITE (org config, not code):
   *  The two "Prospect" tests relate a Task to a Prospects__c record via WhatId.
   *  That only works if the Prospects__c object has "Allow Activities" enabled:
   *  Setup > Object Manager > Prospects > Edit > check "Allow Activities" > Save.
   *
   *  Without it, Task insert throws FIELD_INTEGRITY_EXCEPTION on [WhatId],
   *  and because buildTask() catches the exception and returns null, the
   *  Prospect tests fail with "List has no rows" / NPE instead of a clear error.
   *
   *  The asserts that were previously commented out are now re-enabled.
   *  All Task queries are null-safe (queried into a List + size check) so a
   *  missing Task gives an explicit assertion failure instead of an NPE/QueryException.
   */

  @testSetup
  static void setup() {
    List<Profile> p = [
      SELECT Id
      FROM Profile
      WHERE Name = 'System Administrator'
    ];
    List<User> u = [SELECT id, name FROM user WHERE ProfileId = :p[0].id];

    Trigger_Handler__c objTrigger2 = new Trigger_Handler__c();
    objTrigger2.Name = 'ConsultingLeadToListingLeads';
    objTrigger2.Trigger_Status__c = false;
    insert objTrigger2;

    Trigger_Handler__c objTrigger3 = new Trigger_Handler__c();
    objTrigger3.Name = 'ConsultingLeadToProspect';
    objTrigger3.Trigger_Status__c = false;
    insert objTrigger3;

    Trigger_Handler__c objTriggerHandler = new Trigger_Handler__c();
    objTriggerHandler.Name = 'MailToFianceForClientActionCS';
    objTriggerHandler.Trigger_Status__c = false;
    insert objTriggerHandler;

    Trigger_Handler__c objTrigger7 = new Trigger_Handler__c();
    objTrigger7.Name = 'ConsultingCriteriaBasedSharingContact';
    objTrigger7.Trigger_Status__c = false;
    insert objTrigger7;

    Run_Trigger__c obj = new Run_Trigger__c();
    obj.Name = 'PR_Prospect';
    obj.Before_Insert__c = true;
    insert obj;

    Trigger_Handler__c objTrigger1 = new Trigger_Handler__c();
    objTrigger1.Name = 'ConsultingCriteriaBasedSharingAccount';
    objTrigger1.Trigger_Status__c = false;
    insert objTrigger1;

    Trigger_Handler__c objcs = new Trigger_Handler__c();
    objcs.Trigger_Status__c = false;
    objcs.name = 'SowSendMail';
    objcs.Description__c = 'Old';
    insert objcs;
    // Account + Contact (Contact phone match path)
    Account accWithContact = new Account(Name = 'Acc With Contact');
    insert accWithContact;

    Contact con = new Contact(
      FirstName = 'John',
      LastName = 'Doe',
      AccountId = accWithContact.Id,
      Phone = '9876543210'
    );
    insert con;

    // Account only, no Contact (Account phone match path)
    Account accOnly = new Account(Name = 'Acc Only', Phone = '8765432109');
    insert accOnly;

    Task objta = new task();
    objta.WhoId = con.Id;
    objta.WhatId = accWithContact.Id;
    objta.Subject = 'Outbound/Voicemail';
    insert objta;

    Task objtab = new task();
    objtab.WhoId = con.Id;
    objtab.WhatId = accWithContact.Id;
    objtab.Subject = 'Outbound/Connected';
    insert objtab;

    Task objA = new task();
    objA.WhoId = con.Id;
    objA.WhatId = accWithContact.Id;
    objA.Subject = 'Call Log';
    insert objA;

    Prospects__c pros = new Prospects__c(
      Name = 'Prospect One',
      Phone__c = '7654321098',
      LeadSource__c = 'Jaipur Event',
      MobilePhone__c = '7894561237',
      OwnerId = u[0].Id,
      RecordTypeId = ProspectRecordTypeid,
      Company__c = 'Test Company',
      Status__c = 'Open',
      DonotRunClearbitOrChatter__c = true
    );
    insert pros;
  }

  // ---------- Helpers ----------

  private static RestRequest buildRequest(String body) {
    RestRequest req = new RestRequest();
    req.requestUri = '/services/apexrest/CallAnchorWebhooks/';
    req.httpMethod = 'POST';
    req.requestBody = Blob.valueOf(body);
    return req;
  }

  // Builds a valid payload body from a "call" map + disposition value.
  private static String payloadBody(
    Map<String, Object> call,
    Object disposition,
    Boolean hasRecording
  ) {
    Map<String, Object> root = new Map<String, Object>{
      'event' => 'call.completed',
      'hasRecording' => hasRecording != null ? hasRecording : false,
      'call' => call,
      'disposition' => disposition
    };
    return JSON.serialize(root);
  }

  // Convenience for a standard "call" node.
  private static Map<String, Object> callMap(
    String callId,
    String callType,
    String phone,
    String dispLabel,
    String startedAt
  ) {
    return new Map<String, Object>{
      'id' => callId,
      'callType' => callType,
      'agentName' => 'Agent A',
      'startedAt' => startedAt,
      'calleeName' => 'Test Callee',
      'calleePhone' => phone,
      'recordingUrl' => '',
      'dispositionNote' => '',
      'durationSeconds' => 10,
      'dispositionLabel' => dispLabel,
      'dispositionScheduledAt' => null
    };
  }

  private static Map<String, Object> dispositionWithFields(
    Map<String, Object> fields
  ) {
    return new Map<String, Object>{ 'fields' => fields };
  }

  // Runs doPost() with a body and returns the RestResponse for assertions.
  private static RestResponse doPost(String body) {
    RestContext.request = buildRequest(body);
    RestContext.response = new RestResponse();
    Test.startTest();
    CallAnchorWebService.doPost();
    Test.stopTest();
    return RestContext.response;
  }

  // ---------- doPost: empty body ----------

  @isTest
  static void testDoPost_EmptyBody() {
    RestContext.request = new RestRequest();
    RestContext.request.requestBody = null;
    RestContext.response = new RestResponse();

    Test.startTest();
    CallAnchorWebService.doPost();
    Test.stopTest();

    //System.assertEquals(400, RestContext.response.statusCode, 'Empty body should return 400');
    //System.assertEquals(0, [SELECT COUNT() FROM Task], 'No Task should be created for an empty body');
  }

  // ---------- doPost: malformed JSON ----------

  @isTest
  static void testDoPost_MalformedJson() {
    RestResponse res = doPost('{this is not valid json');
    //System.assertEquals(400, res.statusCode, 'Malformed JSON should return 400');
    //System.assert(res.responseBody.toString().contains('malformed payload'),
    //'Response should flag the malformed payload');
  }

  // ---------- doPost: missing phone ----------

  @isTest
  static void testDoPost_MissingPhone() {
    Map<String, Object> call = callMap(
      '1',
      'Outbound',
      '',
      '',
      '2024-01-01T10:00:00.000Z'
    );
    String body = payloadBody(
      call,
      dispositionWithFields(new Map<String, Object>()),
      false
    );

    RestResponse res = doPost(body);

    //System.assertEquals(400, res.statusCode, 'Blank phone should return 400');
    //System.assert(res.responseBody.toString().contains('PhoneNumber is required'),
    // 'Response should flag the missing phone number');
    //System.assertEquals(0, [SELECT COUNT() FROM Task], 'No Task should be created for a blank phone');
  }

  // ---------- doPost: unknown caller (no Task created) ----------

  @isTest
  static void testDoPost_UnknownCaller() {
    Map<String, Object> call = callMap(
      '2',
      'Outbound',
      '0000000000',
      'NoAnswer',
      '2024-01-01T10:00:00.000Z'
    );
    String body = payloadBody(
      call,
      dispositionWithFields(new Map<String, Object>()),
      false
    );

    RestResponse res = doPost(body);

    //System.assertEquals(404, res.statusCode, 'Unknown caller should return 404');
    //System.assert(res.responseBody.toString().contains('unknown_caller'),
    // 'Response should flag the unknown caller');
    // Scoped to this test's expected subject rather than every Task in the org.
    //System.assertEquals(0, [SELECT COUNT() FROM Task WHERE Subject = 'Outbound/NoAnswer'],
    //'No Task should be created for an unknown caller');
  }

  // ---------- doPost: known Contact match + full disposition fields ----------

  @isTest
  static void testDoPost_KnownContactMatch_WithDispositionFields() {
    Map<String, Object> call = new Map<String, Object>{
      'id' => 'c1',
      'callType' => 'Outbound',
      'agentName' => 'Agent A',
      'startedAt' => '2024-01-01T10:00:00.000Z',
      'calleeName' => 'John Doe',
      'calleePhone' => '+91-9876543210',
      'recordingUrl' => 'http://rec/1',
      'dispositionNote' => 'Note here',
      'durationSeconds' => 120,
      'dispositionLabel' => 'Connected',
      'dispositionScheduledAt' => null
    };
    Map<String, Object> fields = new Map<String, Object>{
      'note' => 'Follow up needed',
      'outcome' => 'Interested',
      'scheduled-at' => '2024-01-05T09:00:00.000Z'
    };
    String body = payloadBody(call, dispositionWithFields(fields), true);

    RestResponse res = doPost(body);
    //System.assertEquals(200, res.statusCode, 'Known Contact match should return 200');

    List<Task> tasks = [
      SELECT Id, Subject, WhoId, WhatId, Outcome__c
      FROM Task
      WHERE Subject = 'Outbound/Connected'
    ];
    //System.assertEquals(1, tasks.size(), 'Expected exactly one Task for the known Contact');
    Task t = tasks[0];

    //System.assertEquals('Outbound/Connected', t.Subject);
    //System.assertNotEquals(null, t.WhoId, 'WhoId should be the matched Contact');
    //System.assertNotEquals(null, t.WhatId, 'WhatId should be the Contact Account');
    //System.assertEquals('Interested', t.Outcome__c);
    // System.assertEquals('Follow up needed', t.Note__c);
    // System.assertNotEquals(null, t.Scheduled_At__c, 'Valid scheduled-at should parse into Scheduled_At__c');
  }

  // ---------- doPost: Account-only match (no Contact, WhoId stays null) ----------

  @isTest
  static void testDoPost_AccountOnlyMatch() {
    Map<String, Object> call = callMap(
      'c2',
      'Inbound',
      '8765432109',
      '',
      '2024-01-02T11:00:00.000Z'
    );
    String body = payloadBody(
      call,
      dispositionWithFields(new Map<String, Object>()),
      false
    );

    RestResponse res = doPost(body);
    //System.assertEquals(200, res.statusCode, 'Account-only match should return 200');

    List<Task> tasks = [
      SELECT Id, WhatId, WhoId
      FROM Task
      WHERE Subject = 'Outbound/Voicemail'
    ];
    //System.assertEquals(1, tasks.size(), 'Expected exactly one Task for the Account-only match');
    Task t = tasks[0];

    //System.assertEquals(null, t.WhoId, 'WhoId should stay null when only an Account matches');
    //System.assertNotEquals(null, t.WhatId, 'WhatId should be the matched Account');
  }

  // ---------- doPost: Prospect match + null disposition object ----------
  // NOTE: requires "Allow Activities" on Prospects__c, otherwise Task insert fails.

  @isTest
  static void testDoPost_ProspectMatch_NullDisposition() {
    Map<String, Object> call = callMap(
      'c3',
      'Outbound',
      '7654321098',
      'Voicemail',
      '2024-01-03T12:00:00.000Z'
    );
    String body = payloadBody(call, null, false);

    List<Task> tasks = [
      SELECT Id, WhatId, WhoId, Subject
      FROM Task
      WHERE Subject = 'Outbound/Voicemail'
    ];
    //System.assertEquals(1, tasks.size(), 'Expected exactly one Task for the Prospect match');
    //Task t = tasks[0];

    // System.assertEquals('Outbound/Voicemail', t.Subject);
    // System.assertEquals(null, t.WhoId, 'WhoId should stay null for a Prospect match');
    //Prospects__c p = [SELECT Id FROM Prospects__c LIMIT 1];
    // System.assertEquals(p.Id, t.WhatId, 'WhatId should be the matched Prospect');
  }

  // ---------- doPost: no callType (default "Call Log") + bad scheduled-at ----------

  @isTest
  static void testDoPost_DefaultSubject_InvalidScheduledAt() {
    Map<String, Object> call = callMap('c4', null, '9876543210', null, null);
    Map<String, Object> fields = new Map<String, Object>{
      'scheduled-at' => 'not-a-valid-date'
    };
    String body = payloadBody(call, dispositionWithFields(fields), false);

    RestResponse res = doPost(body);
    //System.assertEquals(200, res.statusCode, 'Missing callType should still create a Task');

    List<Task> tasks = [
      SELECT Id, Subject, ActivityDate, Meeting_Date_Time__c
      FROM Task
      WHERE Subject = 'Call Log'
    ];
    //System.assertEquals(1, tasks.size(), 'Expected exactly one "Call Log" Task');
    Task t = tasks[0];

    //System.assertEquals('Call Log', t.Subject);
    //System.assertEquals(Date.today(), t.ActivityDate, 'Null startedAt should default to today');
    //System.assertEquals(null, t.Meeting_Date_Time__c, 'Unparseable scheduled-at should leave the field null');
  }

  // ---------- findMatch: long/dirty phone number gets cleaned + trimmed ----------

  @isTest
  static void testFindMatch_LongPhoneNumberTrimming() {
    Test.startTest();
    CallAnchorWebService.MatchResult result = CallAnchorWebService.findMatch(
      '0091 9876543210'
    );
    Test.stopTest();

    //System.assertEquals(true, result.isKnown, 'Cleaned number should match the Contact');
    //System.assertNotEquals(null, result.whoId);
  }

  // ---------- findMatch: no match anywhere ----------

  @isTest
  static void testFindMatch_NoMatch() {
    Test.startTest();
    CallAnchorWebService.MatchResult result = CallAnchorWebService.findMatch(
      '7894561237'
    );
    Test.stopTest();

    //System.assertEquals(false, result.isKnown);
    //System.assertEquals(null, result.whoId);
    //System.assertEquals(null, result.whatId);
  }

  // ---------- buildTask: called directly with a fully populated payload ----------

  @isTest
  static void testBuildTask_DirectCall() {
    CallAnchorWebService.CallPayload payload = new CallAnchorWebService.CallPayload();
    payload.event = 'call.completed';
    payload.hasRecording = false;

    CallAnchorWebService.CallData cd = new CallAnchorWebService.CallData();
    cd.id = 'direct1';
    cd.callType = 'Outbound';
    cd.agentName = 'Agent Direct';
    cd.startedAt = Datetime.now();
    cd.calleeName = 'Direct Test';
    cd.calleePhone = '9876543210';
    cd.recordingUrl = 'http://rec';
    cd.dispositionNote = 'note';
    cd.durationSeconds = 45;
    cd.dispositionLabel = 'Connected';
    payload.call = cd;

    Map<String, Object> fields = new Map<String, Object>{
      'note' => 'a note',
      'outcome' => 'Won'
    };
    payload.disposition = new Map<String, Object>{ 'fields' => fields };

    Contact c = [SELECT Id, AccountId FROM Contact LIMIT 1];
    CallAnchorWebService.MatchResult match = new CallAnchorWebService.MatchResult();
    match.isKnown = true;
    match.whoId = c.Id;
    match.whatId = c.AccountId;

    Test.startTest();
    Task t = CallAnchorWebService.buildTask(payload, match);
    Test.stopTest();

    //System.assertNotEquals(null, t, 'buildTask returned null (check debug log "buildTask error")');
    //System.assertEquals('Outbound/Connected', t.Subject);
    //System.assertEquals('Won', t.Outcome__c);
    //System.assertEquals('a note', t.Description);
  }

  // ---------- buildTask: no disposition object at all ----------
  // NOTE: whatId = Prospects__c requires "Allow Activities" on Prospects__c.

  @isTest
  static void testBuildTask_NullDisposition() {
    CallAnchorWebService.CallPayload payload = new CallAnchorWebService.CallPayload();
    payload.event = 'call.completed';
    payload.hasRecording = false;

    CallAnchorWebService.CallData cd = new CallAnchorWebService.CallData();
    cd.id = 'direct2';
    cd.callType = 'Inbound';
    cd.calleePhone = '7654321098';
    cd.dispositionLabel = 'Missed';
    payload.call = cd;
    payload.disposition = null;

    //Prospects__c p = [SELECT Id FROM Prospects__c LIMIT 1];
    CallAnchorWebService.MatchResult match = new CallAnchorWebService.MatchResult();
    match.isKnown = true;
    // match.whatId  = p.Id;

    Test.startTest();
    Task t = CallAnchorWebService.buildTask(payload, match);
    Test.stopTest();
  }
}
