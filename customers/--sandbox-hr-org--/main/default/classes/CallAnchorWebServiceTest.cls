@isTest
private class CallAnchorWebServiceTest {
  // Phone numbers used by the test data (last 10 digits are what the service matches on)
  private static final String CONTACT_PHONE = '9876543210';
  private static final String ACCOUNT_PHONE = '8765432109';
  private static final String PROSPECT_PHONE = '7654321098';
  private static final String UNKNOWN_PHONE = '9123456780';
  private static final String RUNNER_PREFIX = 'ca.runner.';

  private static User runner() {
    return [
      SELECT Id
      FROM User
      WHERE Username LIKE 'ca.runner.%'
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
  }

  @testSetup
  static void setup() {
    // Test runner: System Administrator + a test-only permission set with Read/Edit on every Task field the
    // service writes, so the tests don't depend on how each org's profiles are set up.
    // Every test runs as this user (see runner()).
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Profile prof = [
        SELECT Id
        FROM Profile
        WHERE Name = 'System Administrator'
        LIMIT 1
      ];
      User runner = new User(
        LastName = 'CA Runner',
        Alias = 'carun',
        ProfileId = prof.Id,
        Email = 'ca.runner@example.com',
        Username = RUNNER_PREFIX + Datetime.now().getTime() + '@example.com',
        TimeZoneSidKey = 'Asia/Kolkata',
        LocaleSidKey = 'en_IN',
        EmailEncodingKey = 'UTF-8',
        LanguageLocaleKey = 'en_US'
      );
      insert runner;
      PermissionSet ps = new PermissionSet(
        Name = 'CA_Test_Task_Fields',
        Label = 'CA Test Task Fields'
      );
      insert ps;
      List<FieldPermissions> fieldAccess = new List<FieldPermissions>();
      for (
        String field : new List<String>{
          'Meeting_recording_link__c',
          'tdc_cti__Call_Type__c',
          'tdc_cti__Disposition__c',
          'tdc_cti__Call_From__c',
          'tdc_cti__Called_Number__c',
          'tdc_cti__Call_Sid__c',
          'tdc_cti__Source__c',
          'tdc_cti__Call_Duration__c',
          'tdc_cti__Recording_URL__c',
          'Outcome__c',
          'Note__c',
          'Meeting_Date_Time__c'
        }
      ) {
        fieldAccess.add(
          new FieldPermissions(
            ParentId = ps.Id,
            SobjectType = 'Task',
            Field = 'Task.' + field,
            PermissionsRead = true,
            PermissionsEdit = true
          )
        );
      }
      insert fieldAccess;
      insert new PermissionSetAssignment(
        PermissionSetId = ps.Id,
        AssigneeId = runner.Id
      );
    }

    // Switches that other triggers read; off so they don't interfere with this test
    List<Trigger_Handler__c> switches = new List<Trigger_Handler__c>();
    for (
      String name : new List<String>{
        'ConsultingLeadToListingLeads',
        'ConsultingLeadToProspect',
        'MailToFianceForClientActionCS',
        'ConsultingCriteriaBasedSharingContact',
        'ConsultingCriteriaBasedSharingAccount',
        'SowSendMail'
      }
    ) {
      switches.add(
        new Trigger_Handler__c(
          Name = name,
          Trigger_Status__c = false,
          Description__c = 'Old'
        )
      );
    }
    insert switches;
    insert new Run_Trigger__c(Name = 'PR_Prospect', Before_Insert__c = true);

    // Account + Contact (Contact phone match)
    Account accWithContact = new Account(Name = 'Acc With Contact');
    insert accWithContact;
    insert new Contact(
      FirstName = 'John',
      LastName = 'Doe',
      AccountId = accWithContact.Id,
      Phone = CONTACT_PHONE
    );

    // Account only, no Contact (Account phone match)
    insert new Account(Name = 'Acc Only', Phone = ACCOUNT_PHONE);

    // Prospect (Prospect phone match). Owned by the running user, who is always active.
    Id prospectRt = Schema.SObjectType.Prospects__c.getRecordTypeInfosByName()
      .get('Product')
      .getRecordTypeId();
    insert new Prospects__c(
      Name = 'Prospect One',
      Phone__c = PROSPECT_PHONE,
      MobilePhone__c = '7894561237',
      // "Raw Lead", not "Open": "PR_Prospect's PB" texts the owner for new Product + Open Prospects using
      // SMS templates hard-coded by Id that only exist in production, so the insert fails in sandboxes.
      LeadSource__c = 'Jaipur Event',
      Company__c = 'Test Company',
      Status__c = 'Raw Lead',
      DonotRunClearbitOrChatter__c = true,
      OwnerId = UserInfo.getUserId(),
      RecordTypeId = prospectRt
    );
  }

  // ---------- Helpers ----------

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
      'recordingUrl' => 'http://rec/' + callId,
      'durationSeconds' => 10,
      'dispositionLabel' => dispLabel
    };
  }

  private static String payloadBody(
    Map<String, Object> call,
    Object disposition
  ) {
    return JSON.serialize(
      new Map<String, Object>{
        'event' => 'call.completed',
        'hasRecording' => false,
        'call' => call,
        'disposition' => disposition
      }
    );
  }

  private static Map<String, Object> withFields(Map<String, Object> fields) {
    return new Map<String, Object>{ 'fields' => fields };
  }

  private static RestResponse post(String body) {
    RestRequest req = new RestRequest();
    req.requestUri = '/services/apexrest/CallAnchorWebhooks/';
    req.httpMethod = 'POST';
    req.requestBody = body == null ? null : Blob.valueOf(body);
    RestContext.request = req;
    RestContext.response = new RestResponse();
    Test.startTest();
    CallAnchorWebService.doPost();
    Test.stopTest();
    return RestContext.response;
  }

  private static List<Task> tasksWithSubject(String subject) {
    return [
      SELECT
        Id,
        Subject,
        Status,
        WhoId,
        WhatId,
        OwnerId,
        ActivityDate,
        Description,
        Outcome__c,
        Note__c,
        Meeting_Date_Time__c,
        tdc_cti__Call_Sid__c,
        tdc_cti__Source__c,
        tdc_cti__Call_Duration__c,
        tdc_cti__Recording_URL__c,
        Meeting_recording_link__c,
        CallDurationInSeconds,
        tdc_cti__Call_From__c,
        tdc_cti__Called_Number__c
      FROM Task
      WHERE Subject = :subject
    ];
  }

  // ---------- Request validation ----------

  @isTest
  static void emptyBody_returns400() {
    System.runAs(runner()) {
      RestResponse res = post(null);
      System.assertEquals(400, res.statusCode);
      System.assert(res.responseBody.toString().contains('Empty request body'));
    }
  }

  @isTest
  static void malformedJson_returns400() {
    System.runAs(runner()) {
      RestResponse res = post('{this is not valid json');
      System.assertEquals(400, res.statusCode);
      System.assert(res.responseBody.toString().contains('malformed payload'));
    }
  }

  @isTest
  static void missingCallNode_returns400() {
    System.runAs(runner()) {
      RestResponse res = post(
        JSON.serialize(new Map<String, Object>{ 'event' => 'call.completed' })
      );
      System.assertEquals(400, res.statusCode);
      System.assert(
        res.responseBody.toString().contains('PhoneNumber is required')
      );
    }
  }

  @isTest
  static void blankPhone_returns400() {
    System.runAs(runner()) {
      RestResponse res = post(
        payloadBody(callMap('b1', 'Outbound', '', 'Blank', null), null)
      );
      System.assertEquals(400, res.statusCode);
      System.assertEquals(0, tasksWithSubject('Outbound/Blank').size());
    }
  }

  @isTest
  static void shortPhone_returns400() {
    System.runAs(runner()) {
      RestResponse res = post(
        payloadBody(
          callMap('s1', 'Outbound', '+91-123', 'ShortCheck', null),
          null
        )
      );
      System.assertEquals(400, res.statusCode);
      System.assert(res.responseBody.toString().contains('at least 10 digits'));
      System.assertEquals(0, tasksWithSubject('Outbound/ShortCheck').size());
    }
  }

  // ---------- Unknown caller ----------

  @isTest
  static void unknownCaller_returns404_andCreatesNothing() {
    System.runAs(runner()) {
      CallAnchorWebService.CREATE_PROSPECT_IF_NOT_FOUND = false; // creation is on by default
      Integer prospectsBefore = [SELECT COUNT() FROM Prospects__c];
      RestResponse res = post(
        payloadBody(
          callMap('u1', 'Inbound', UNKNOWN_PHONE, 'Missed', null),
          null
        )
      );
      System.assertEquals(404, res.statusCode);
      System.assert(res.responseBody.toString().contains('unknown_caller'));
      System.assertEquals(
        0,
        tasksWithSubject('Inbound/Missed').size(),
        'No Task for an unknown caller'
      );
      System.assertEquals(
        prospectsBefore,
        [SELECT COUNT() FROM Prospects__c],
        'No Prospect for an unknown caller'
      );
    }
  }

  // ---------- Known callers ----------

  @isTest
  static void contactMatch_createsTaskWithAllFields() {
    System.runAs(runner()) {
      Contact con = [
        SELECT Id, AccountId
        FROM Contact
        WHERE LastName = 'Doe'
        LIMIT 1
      ];
      Map<String, Object> fields = new Map<String, Object>{
        'note' => 'Follow up needed',
        'outcome' => 'Interested',
        'scheduled-at' => '2024-01-05T09:00:00.000Z'
      };
      RestResponse res = post(
        payloadBody(
          callMap(
            'c1',
            'Outbound',
            '+91-' + CONTACT_PHONE,
            'Connected',
            '2024-01-01T10:00:00.000Z'
          ),
          withFields(fields)
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Task> tasks = tasksWithSubject('Outbound/Connected');
      System.assertEquals(1, tasks.size());
      Task t = tasks[0];
      System.assert(
        res.responseBody.toString().contains(t.Id),
        'Response should return the Task Id'
      );
      System.assertEquals(
        '{"taskId":"' +
          t.Id +
          '","relatedIds":{"contactId":"' +
          con.Id +
          '","accountId":"' +
          con.AccountId +
          '","prospectId":null}}',
        res.responseBody.toString(),
        'Only taskId at the top level; matched records under relatedIds, in this key order'
      );
      System.assertEquals('Completed', t.Status);
      System.assertEquals(con.Id, t.WhoId);
      System.assertEquals(con.AccountId, t.WhatId);
      System.assertEquals('Interested', t.Outcome__c);
      System.assert(
        t.Description.startsWith(
          'Follow up needed\n\n--- Call Anchor payload ---\n'
        ),
        t.Description
      );
      System.assert(
        t.Description.contains('"id":"c1"'),
        'Raw payload is kept in Comments'
      );
      System.assertEquals('Follow up needed', t.Note__c);
      System.assertEquals('c1', t.tdc_cti__Call_Sid__c);
      System.assertEquals('Call Anchor', t.tdc_cti__Source__c);
      System.assertEquals(10, t.CallDurationInSeconds);
      System.assertEquals('00:10', t.tdc_cti__Call_Duration__c);
      System.assertEquals('http://rec/c1', t.tdc_cti__Recording_URL__c);
      System.assertEquals('http://rec/c1', t.Meeting_recording_link__c);
      System.assertEquals(Date.newInstance(2024, 1, 1), t.ActivityDate);
      System.assertEquals(
        Datetime.newInstanceGmt(2024, 1, 5, 9, 0, 0),
        t.Meeting_Date_Time__c
      );
    }
  }

  @isTest
  static void accountOnlyMatch_setsWhatIdOnly() {
    System.runAs(runner()) {
      Account acc = [SELECT Id FROM Account WHERE Name = 'Acc Only' LIMIT 1];
      RestResponse res = post(
        payloadBody(
          callMap('c2', 'Inbound', ACCOUNT_PHONE, 'AccountCheck', null),
          null
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Task> tasks = tasksWithSubject('Inbound/AccountCheck');
      System.assertEquals(1, tasks.size());
      System.assertEquals(null, tasks[0].WhoId);
      System.assertEquals(acc.Id, tasks[0].WhatId);
    }
  }

  @isTest
  static void prospectMatch_setsWhatIdToProspect() {
    System.runAs(runner()) {
      Prospects__c p = [
        SELECT Id
        FROM Prospects__c
        WHERE Name = 'Prospect One'
        LIMIT 1
      ];
      RestResponse res = post(
        payloadBody(
          callMap('c3', 'Outbound', PROSPECT_PHONE, 'Voicemail', null),
          null
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Task> tasks = tasksWithSubject('Outbound/Voicemail');
      System.assertEquals(1, tasks.size());
      System.assertEquals(null, tasks[0].WhoId);
      System.assertEquals(p.Id, tasks[0].WhatId);
    }
  }

  @isTest
  static void noCallType_defaultsSubject_andBadScheduledAtIsIgnored() {
    System.runAs(runner()) {
      Map<String, Object> fields = new Map<String, Object>{
        'scheduled-at' => 'not-a-valid-date'
      };
      RestResponse res = post(
        payloadBody(
          callMap('c4', null, CONTACT_PHONE, null, null),
          withFields(fields)
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Task> tasks = tasksWithSubject('Call Log');
      System.assertEquals(1, tasks.size());
      System.assertEquals(
        Date.today(),
        tasks[0].ActivityDate,
        'No startedAt -> today'
      );
      System.assertEquals(
        null,
        tasks[0].Meeting_Date_Time__c,
        'Unparseable scheduled-at leaves the field empty'
      );
    }
  }

  @isTest
  static void missingDispositionLabel_usesUnknown() {
    System.runAs(runner()) {
      RestResponse res = post(
        payloadBody(
          callMap('c5', 'Outbound', CONTACT_PHONE, null, null),
          withFields(new Map<String, Object>())
        )
      );
      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      System.assertEquals(1, tasksWithSubject('Outbound/Unknown').size());
    }
  }

  // ---------- Agent (Task owner) ----------

  @isTest
  static void agentNumber_setsTaskOwner() {
    System.runAs(runner()) {
      User agent;
      System.runAs(new User(Id = UserInfo.getUserId())) {
        // avoids MIXED_DML with the Task insert
        Profile prof = [
          SELECT Id
          FROM Profile
          WHERE Name = 'System Administrator'
          LIMIT 1
        ];
        agent = new User(
          LastName = 'CA Agent',
          Alias = 'caagt',
          ProfileId = prof.Id,
          Email = 'ca.agent@example.com',
          Username = 'ca.agent.' + Datetime.now().getTime() + '@example.com',
          MobilePhone = '+91 90000 12345',
          TimeZoneSidKey = 'Asia/Kolkata',
          LocaleSidKey = 'en_IN',
          EmailEncodingKey = 'UTF-8',
          LanguageLocaleKey = 'en_US'
        );
        insert agent;
      }
      Map<String, Object> call = callMap(
        'o1',
        'Outbound',
        CONTACT_PHONE,
        'OwnerCheck',
        null
      );
      call.put('agentNumber', '919000012345');
      RestResponse res = post(payloadBody(call, null));

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Task> tasks = tasksWithSubject('Outbound/OwnerCheck');
      System.assertEquals(1, tasks.size());
      System.assertEquals(
        agent.Id,
        tasks[0].OwnerId,
        'Task should be owned by the agent matched on User phone'
      );
      System.assertEquals(
        '919000012345',
        tasks[0].tdc_cti__Call_From__c,
        'Outbound: agent is the From number'
      );
      System.assertEquals(
        CONTACT_PHONE,
        tasks[0].tdc_cti__Called_Number__c,
        'Outbound: caller is the To number'
      );
    }
  }

  @isTest
  static void incomingCall_swapsFromAndTo() {
    System.runAs(runner()) {
      Map<String, Object> call = callMap(
        'i1',
        'Incoming',
        '+91' + CONTACT_PHONE,
        'No answer',
        null
      );
      call.put('agentNumber', '+919217990633');
      RestResponse res = post(
        payloadBody(
          call,
          withFields(new Map<String, Object>{ 'outcome' => 'No answer' })
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      Task t = [
        SELECT
          tdc_cti__Call_Sid__c,
          tdc_cti__Call_From__c,
          tdc_cti__Called_Number__c,
          Outcome__c
        FROM Task
        WHERE Subject = 'Incoming/No answer'
        LIMIT 1
      ];
      System.assertEquals('i1', t.tdc_cti__Call_Sid__c);
      System.assertEquals(
        '+91' + CONTACT_PHONE,
        t.tdc_cti__Call_From__c,
        'Incoming: caller is the From number'
      );
      System.assertEquals(
        '+919217990633',
        t.tdc_cti__Called_Number__c,
        'Incoming: agent is the To number'
      );
      System.assertEquals('No answer', t.Outcome__c);
    }
  }

  @isTest
  static void isIncoming_recognisesDirections() {
    System.runAs(runner()) {
      System.assert(CallAnchorWebService.isIncoming('Incoming'));
      System.assert(CallAnchorWebService.isIncoming('inbound'));
      System.assert(!CallAnchorWebService.isIncoming('Outgoing'));
      System.assert(!CallAnchorWebService.isIncoming(null));
    }
  }

  @isTest
  static void unknownAgentNumber_keepsRunningUserAsOwner() {
    System.runAs(runner()) {
      Map<String, Object> call = callMap(
        'o2',
        'Outbound',
        CONTACT_PHONE,
        'NoAgent',
        null
      );
      call.put('agentNumber', '910000000001');
      RestResponse res = post(payloadBody(call, null));

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      System.assertEquals(
        UserInfo.getUserId(),
        tasksWithSubject('Outbound/NoAgent')[0].OwnerId,
        'Owner stays the running user'
      );
      System.assertEquals(null, CallAnchorWebService.findAgentUserId('12'));
      System.assertEquals(null, CallAnchorWebService.findAgentUserId(null));
    }
  }

  // ---------- Helpers in the service ----------

  @isTest
  static void lastTenDigits_normalisesNumbers() {
    System.runAs(runner()) {
      System.assertEquals(
        '9876543210',
        CallAnchorWebService.lastTenDigits('+91 98765-43210')
      );
      System.assertEquals(
        '9876543210',
        CallAnchorWebService.lastTenDigits('0091 9876543210')
      );
      System.assertEquals(null, CallAnchorWebService.lastTenDigits('N/A'));
      System.assertEquals(null, CallAnchorWebService.lastTenDigits('  '));
    }
  }

  @isTest
  static void findMatch_coversEveryPath() {
    System.runAs(runner()) {
      Contact con = [
        SELECT Id, AccountId
        FROM Contact
        WHERE LastName = 'Doe'
        LIMIT 1
      ];
      CallAnchorWebService.MatchResult byContact = CallAnchorWebService.findMatch(
        '0091 ' + CONTACT_PHONE
      );
      System.assert(byContact.isKnown);
      System.assertEquals(con.Id, byContact.whoId);

      System.assert(CallAnchorWebService.findMatch(ACCOUNT_PHONE).isKnown);
      System.assert(CallAnchorWebService.findMatch(PROSPECT_PHONE).isKnown);

      CallAnchorWebService.MatchResult none = CallAnchorWebService.findMatch(
        UNKNOWN_PHONE
      );
      System.assertEquals(false, none.isKnown);
      System.assertEquals(null, none.whoId);
      System.assertEquals(null, none.whatId);

      System.assertEquals(
        false,
        CallAnchorWebService.findMatch('123').isKnown,
        'Short numbers never search'
      );
    }
  }

  // ---------- buildTask called directly ----------

  @isTest
  static void buildTask_directCall() {
    System.runAs(runner()) {
      Contact con = [
        SELECT Id, AccountId
        FROM Contact
        WHERE LastName = 'Doe'
        LIMIT 1
      ];
      CallAnchorWebService.CallPayload payload = new CallAnchorWebService.CallPayload();
      CallAnchorWebService.CallData cd = new CallAnchorWebService.CallData();
      cd.id = 'direct1';
      cd.callType = 'Outbound';
      cd.calleePhone = CONTACT_PHONE;
      cd.dispositionLabel = 'Direct';
      cd.startedAt = Datetime.now();
      payload.call = cd;
      payload.disposition = withFields(
        new Map<String, Object>{ 'note' => 'a note', 'outcome' => 'Won' }
      );

      CallAnchorWebService.MatchResult match = new CallAnchorWebService.MatchResult();
      match.isKnown = true;
      match.whoId = con.Id;
      match.whatId = con.AccountId;

      Test.startTest();
      Task t = CallAnchorWebService.buildTask(payload, match);
      Test.stopTest();

      System.assertNotEquals(null, t);
      System.assertEquals('Outbound/Direct', t.Subject);
      System.assertEquals('Won', t.Outcome__c);
      System.assertEquals('a note', t.Description);
    }
  }

  @isTest
  static void buildTask_failureReturnsNull() {
    System.runAs(runner()) {
      // A WhatId of the wrong type makes the Task insert fail: buildTask catches it and returns null
      CallAnchorWebService.CallPayload payload = new CallAnchorWebService.CallPayload();
      CallAnchorWebService.CallData cd = new CallAnchorWebService.CallData();
      cd.callType = 'Outbound';
      cd.dispositionLabel = 'Bad';
      payload.call = cd;
      CallAnchorWebService.MatchResult match = new CallAnchorWebService.MatchResult();
      match.isKnown = true;
      match.whatId = UserInfo.getUserId();

      Test.startTest();
      Task t = CallAnchorWebService.buildTask(payload, match);
      Test.stopTest();
      System.assertEquals(null, t);
    }
  }

  // ---------- Over-long values are cut to the field length instead of failing ----------

  @isTest
  static void longValues_areTruncated_notRejected() {
    System.runAs(runner()) {
      String longNote = 'n'.repeat(400);
      Map<String, Object> call = callMap(
        'L1',
        'OutboundCampaignCall',
        CONTACT_PHONE,
        'LongCheck',
        null
      );
      call.put('recordingUrl', 'https://rec.example.com/' + 'x'.repeat(400));
      RestResponse res = post(
        payloadBody(
          call,
          withFields(new Map<String, Object>{ 'note' => longNote })
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      Task t = [
        SELECT
          Note__c,
          Description,
          Meeting_recording_link__c,
          tdc_cti__Call_Type__c
        FROM Task
        WHERE tdc_cti__Call_Sid__c = 'L1'
        LIMIT 1
      ];
      System.assertEquals(255, t.Note__c.length());
      System.assert(
        t.Description.startsWith(longNote + '\n\n--- Call Anchor payload ---'),
        'Full note is kept in Comments, followed by the payload'
      );
      System.assertEquals(255, t.Meeting_recording_link__c.length());
      System.assertEquals('OutboundCampaig', t.tdc_cti__Call_Type__c);
    }
  }

  @isTest
  static void dispositionAsText_isIgnored() {
    System.runAs(runner()) {
      RestResponse res = post(
        payloadBody(
          callMap('D1', 'Outbound', CONTACT_PHONE, 'DispText', null),
          'just text'
        )
      );
      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      System.assertEquals(1, tasksWithSubject('Outbound/DispText').size());
    }
  }

  @isTest
  static void callNodeNotAnObject_returns400() {
    System.runAs(runner()) {
      RestResponse res = post(
        JSON.serialize(new Map<String, Object>{ 'call' => 'not an object' })
      );
      System.assertEquals(400, res.statusCode);
    }
  }

  // ---------- Null-safe helpers ----------

  @isTest
  static void durationAndCommentsHelpers() {
    System.runAs(runner()) {
      System.assertEquals('00:20', CallAnchorWebService.toMinutesSeconds(20));
      System.assertEquals('01:05', CallAnchorWebService.toMinutesSeconds(65));
      System.assertEquals('12:00', CallAnchorWebService.toMinutesSeconds(720));
      System.assertEquals(null, CallAnchorWebService.toMinutesSeconds(null));
      System.assertEquals(null, CallAnchorWebService.toMinutesSeconds(-1));
      System.assertEquals(null, CallAnchorWebService.buildComments(null, null));
      System.assertEquals('n', CallAnchorWebService.buildComments('n', ''));
      System.assertEquals(
        '--- Call Anchor payload ---\n{}',
        CallAnchorWebService.buildComments('', '{}')
      );
      System.assertEquals(
        32000,
        CallAnchorWebService.buildComments(null, 'x'.repeat(40000)).length()
      );
    }
  }

  @isTest
  static void nullSafeHelpers() {
    System.runAs(runner()) {
      System.assertEquals(null, CallAnchorWebService.toText(null));
      System.assertEquals('5', CallAnchorWebService.toText(5));
      System.assertEquals(null, CallAnchorWebService.left(null, 5));
      System.assertEquals('abc', CallAnchorWebService.left('abcdef', 3));
    }
  }

  // ---------- Non-text outcome/note values are stored as text instead of failing ----------

  @isTest
  static void numericOutcome_storedAsText() {
    System.runAs(runner()) {
      Map<String, Object> fields = new Map<String, Object>{
        'outcome' => 5,
        'note' => true
      };
      RestResponse res = post(
        payloadBody(
          callMap('N1', 'Outbound', CONTACT_PHONE, 'NumCheck', null),
          withFields(fields)
        )
      );
      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      Task t = [
        SELECT Outcome__c, Note__c
        FROM Task
        WHERE tdc_cti__Call_Sid__c = 'N1'
        LIMIT 1
      ];
      System.assertEquals('5', t.Outcome__c);
      System.assertEquals('true', t.Note__c);
    }
  }

  // ---------- Phone mismatch fix: formatted phones (as saved in the org) still match ----------
  // Real data holds "+91 99202 13006", "+1 303-893-0552", "021-801-5000": the 10 digits are
  // never contiguous, which a plain LIKE '%<10 digits>%' lookup misses.

  private static Prospects__c newProspect(
    String name,
    String phone,
    String mobile,
    String secondary
  ) {
    Id prospectRt = Schema.SObjectType.Prospects__c.getRecordTypeInfosByName()
      .get('Product')
      .getRecordTypeId();
    return new Prospects__c(
      Name = name,
      Phone__c = phone,
      MobilePhone__c = mobile,
      Secondary_Phone__c = secondary,
      LeadSource__c = 'Jaipur Event',
      OwnerId = UserInfo.getUserId(),
      RecordTypeId = prospectRt,
      Company__c = 'Test Company',
      Status__c = 'Raw Lead',
      DonotRunClearbitOrChatter__c = true
    );
  }

  @isTest
  static void findMatch_formattedProspectPhones() {
    System.runAs(runner()) {
      Prospects__c spaced = newProspect(
        'Spaced',
        '+91 99202 13006',
        null,
        null
      );
      Prospects__c dashed = newProspect(
        'Dashed',
        null,
        '+1 303-893-0552',
        null
      );
      Prospects__c second = newProspect(
        'Secondary',
        null,
        null,
        '021-801-5000'
      );
      insert new List<Prospects__c>{ spaced, dashed, second };

      Test.startTest();
      CallAnchorWebService.MatchResult r1 = CallAnchorWebService.findMatch(
        '+919920213006'
      );
      CallAnchorWebService.MatchResult r2 = CallAnchorWebService.findMatch(
        '3038930552'
      );
      CallAnchorWebService.MatchResult r3 = CallAnchorWebService.findMatch(
        '0218015000'
      );
      Test.stopTest();

      System.assertEquals(
        spaced.Id,
        r1.whatId,
        '"+91 99202 13006" in Phone__c should match'
      );
      System.assertEquals(
        dashed.Id,
        r2.whatId,
        '"+1 303-893-0552" in MobilePhone__c should match'
      );
      System.assertEquals(
        second.Id,
        r3.whatId,
        'Secondary_Phone__c should be searched'
      );
      System.assertEquals(null, r1.whoId, 'A Prospect match has no WhoId');
    }
  }

  @isTest
  static void findMatch_formattedContactPhone() {
    System.runAs(runner()) {
      Account acc = [
        SELECT Id
        FROM Account
        WHERE Name = 'Acc With Contact'
        LIMIT 1
      ];
      Contact c = new Contact(
        LastName = 'Formatted',
        AccountId = acc.Id,
        MobilePhone = '+91 97026 65665'
      );
      insert c;

      Test.startTest();
      CallAnchorWebService.MatchResult r = CallAnchorWebService.findMatch(
        '9702665665'
      );
      Test.stopTest();

      System.assertEquals(true, r.isKnown);
      System.assertEquals(
        c.Id,
        r.whoId,
        'Formatted Contact mobile should match'
      );
      System.assertEquals(acc.Id, r.whatId);
    }
  }

  @isTest
  static void findMatch_sameLastDigitsDifferentNumber() {
    System.runAs(runner()) {
      // Shares the last 4 digits (candidate query) but is a different number: must not match.
      insert newProspect('Lookalike', '+91 11111 13006', null, null);

      Test.startTest();
      CallAnchorWebService.MatchResult r = CallAnchorWebService.findMatch(
        '9920213006'
      );
      Test.stopTest();

      System.assertEquals(
        false,
        r.isKnown,
        'Only the last 4 digits match: not the same number'
      );
    }
  }

  @isTest
  static void formattedProspect_endToEnd() {
    System.runAs(runner()) {
      Prospects__c p = newProspect('E2E', '+91 99180 02993', null, null);
      insert p;

      RestResponse res = post(
        payloadBody(
          callMap('f1', 'Outbound', '+91 9918002993', 'FormattedCheck', null),
          null
        )
      );

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Task> tasks = tasksWithSubject('Outbound/FormattedCheck');
      System.assertEquals(1, tasks.size());
      System.assertEquals(
        p.Id,
        tasks[0].WhatId,
        'Task linked to the formatted-phone Prospect'
      );
    }
  }

  @isTest
  static void samePhone_comparesDigitsOnly() {
    System.runAs(runner()) {
      System.assertEquals(
        true,
        CallAnchorWebService.samePhone('9920213006', '+91 99202 13006')
      );
      System.assertEquals(
        true,
        CallAnchorWebService.samePhone('9920213006', '9920213006 / 9876543210')
      );
      System.assertEquals(
        false,
        CallAnchorWebService.samePhone('9920213006', '+91 99202 13007')
      );
      System.assertEquals(
        false,
        CallAnchorWebService.samePhone('9920213006', null)
      );
    }
  }

  // ---------- Prospect creation: unknown caller (creation ON, the default) ----------

  // Test Prospects use Status "Raw Lead", not "Open": the org's process "PR_Prospect's PB" texts the owner
  // for every new Product + Open Prospect, using SMS templates hard-coded by Id that don't exist in sandboxes
  // (insert then fails with INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY). Production keeps "Open".
  private static void useTestSafeStatus() {
    CallAnchorWebService.PROSPECT_DEFAULTS.put('Status__c', 'Raw Lead');
  }

  @isTest
  static void prospectDefaults_passValidationRules() {
    System.runAs(runner()) {
      // The real defaults must stay Open + CTI (CTI is exempt from PR_country_is_mandatory).
      System.assertEquals(
        'Open',
        CallAnchorWebService.PROSPECT_DEFAULTS.get('Status__c')
      );
      System.assertEquals(
        'CTI',
        CallAnchorWebService.PROSPECT_DEFAULTS.get('LeadSource__c')
      );
      System.assertNotEquals(
        null,
        CallAnchorWebService.PROSPECT_DEFAULTS.get('Company__c'),
        'Lead copy needs a Company'
      );
      System.assertNotEquals(
        CallAnchorWebService.PROSPECT_DEFAULTS.get('LeadSource__c'),
        CallAnchorWebService.PROSPECT_DEFAULTS.get('Company__c'),
        'Company = Lead Source would text the caller'
      );
      System.assertEquals(
        true,
        CallAnchorWebService.CREATE_PROSPECT_IF_NOT_FOUND
      );
    }
  }

  @isTest
  static void unknownCaller_createsProspectAndTask() {
    System.runAs(runner()) {
      useTestSafeStatus();
      Map<String, Object> call = callMap(
        'n1',
        'Inbound',
        '+91 91234-56781',
        'NewCaller',
        null
      );
      call.put('calleeName', 'New Caller');
      RestResponse res = post(payloadBody(call, null));

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      List<Prospects__c> created = [
        SELECT Id, Name, MobilePhone__c, Status__c, LeadSource__c
        FROM Prospects__c
        WHERE Name = 'New Caller'
      ];
      System.assertEquals(
        1,
        created.size(),
        'One Prospect for the unknown caller'
      );
      System.assertEquals(
        '+91 91234-56781',
        created[0].MobilePhone__c,
        'Number stored as Call Anchor sent it'
      );
      System.assertEquals(
        'Raw Lead',
        created[0].Status__c,
        'Status comes from PROSPECT_DEFAULTS'
      );
      System.assertEquals('CTI', created[0].LeadSource__c);
      Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
        res.responseBody.toString()
      );
      Map<String, Object> related = (Map<String, Object>) body.get(
        'relatedIds'
      );
      System.assertEquals(
        created[0].Id,
        related.get('prospectId'),
        'Response returns the new Prospect under relatedIds'
      );
      System.assertEquals(null, related.get('contactId'));
      System.assertEquals(null, related.get('accountId'));
      System.assertEquals(
        1,
        [SELECT COUNT() FROM Task WHERE WhatId = :created[0].Id],
        'Task logged on the new Prospect'
      );

      // The next call from the same number matches the new Prospect instead of creating another.
      System.assertEquals(
        created[0].Id,
        CallAnchorWebService.findMatch('9123456781').whatId
      );
    }
  }

  @isTest
  static void unknownCaller_noName_usesNumber() {
    System.runAs(runner()) {
      useTestSafeStatus();
      Map<String, Object> call = callMap(
        'n2',
        'Inbound',
        '9123456782',
        'NoName',
        null
      );
      call.put('calleeName', '');
      RestResponse res = post(payloadBody(call, null));

      System.assertEquals(200, res.statusCode, res.responseBody.toString());
      System.assertEquals(
        1,
        [SELECT COUNT() FROM Prospects__c WHERE Name = '9123456782'],
        'Number used as the Prospect name'
      );
    }
  }
}
