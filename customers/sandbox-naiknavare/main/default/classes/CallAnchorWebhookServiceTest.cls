@IsTest
private class CallAnchorWebhookServiceTest {
  private static final String PHONE = '9988776655';
  private static final String PROJECT = 'Call Anchor Test Project';

  // Lead/Opportunity triggers in this org send SMS and email; answer any callout.
  private class AnyCallout implements HttpCalloutMock {
    public HttpResponse respond(HttpRequest req) {
      HttpResponse res = new HttpResponse();
      res.setStatusCode(200);
      res.setBody('{}');
      return res;
    }
  }

  @TestSetup
  static void setup() {
    // The webhook runs in user mode; the new log fields are granted only through this permission set.
    // Skipped when the running user already has it (System Admin does in this org).
    System.runAs(new User(Id = UserInfo.getUserId())) {
      List<PermissionSet> missing = [
        SELECT Id
        FROM PermissionSet
        WHERE
          Name = 'Call_Anchor_Access'
          AND Id NOT IN (
            SELECT PermissionSetId
            FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId()
          )
      ];
      if (!missing.isEmpty()) {
        insert new PermissionSetAssignment(
          AssigneeId = UserInfo.getUserId(),
          PermissionSetId = missing[0].Id
        );
      }
    }
    insert new Project__c(Name = PROJECT);
    insert new Project__c(Name = 'Other Test Project');
  }

  private static Id projectId(String name) {
    return [SELECT Id FROM Project__c WHERE Name = :name LIMIT 1].Id;
  }

  private static Lead__c makeLead(String projectName) {
    Lead__c lead = new Lead__c(
      Name = 'Existing Lead',
      Mobile_Number__c = PHONE,
      Phone_Country_Code__c = '+91',
      Lead_Source__c = 'CTI Call',
      Project_Name__c = projectName == null ? null : projectId(projectName),
      Lead_Status__c = projectName == null ? 'New' : 'Open'
    );
    insert lead;
    return lead;
  }

  private static Opportunity__c makeOpp(String stage) {
    Opportunity__c opp = new Opportunity__c(
      Name = 'Existing Opp',
      Primary_Contact_Phone__c = PHONE,
      Lead_Source__c = 'CTI Call',
      Project__c = projectId(PROJECT),
      Opportunity_Stage__c = stage
    );
    insert opp;
    return opp;
  }

  private static String payload(String projectValue, String callbackAt) {
    Map<String, Object> fields = new Map<String, Object>{
      'outcome' => 'Interested'
    };
    if (projectValue != null)
      fields.put('project-name', projectValue);
    Map<String, Object> call = new Map<String, Object>{
      'id' => 'CA-1',
      'callType' => 'Outgoing',
      'calleePhone' => '+91 ' + PHONE,
      'calleeName' => 'Test Caller',
      'startedAt' => '2026-11-20T10:00:00Z',
      'durationSeconds' => 42,
      'agentName' => 'Agent',
      'agentNumber' => '+91 9000000001',
      'recordingUrl' => 'https://app.360callanchor.com/api/public/recordings/play?t=abc',
      'dispositionNote' => 'Call back later'
    };
    if (callbackAt != null)
      call.put('dispositionScheduledAt', callbackAt);
    return JSON.serialize(
      new Map<String, Object>{
        'call' => call,
        'disposition' => new Map<String, Object>{ 'fields' => fields }
      }
    );
  }

  private static Map<String, Object> post(String body) {
    Test.setMock(HttpCalloutMock.class, new AnyCallout());
    RestRequest req = new RestRequest();
    req.requestURI = '/services/apexrest/CallAnchorWebhook';
    req.httpMethod = 'POST';
    req.requestBody = body == null ? null : Blob.valueOf(body);
    RestContext.request = req;
    RestContext.response = new RestResponse();
    // runAs makes the permission set assigned in setup take effect.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      CallAnchorWebhookService.doPost();
    }
    Map<String, Object> result = (Map<String, Object>) JSON.deserializeUntyped(
      RestContext.response.responseBody.toString()
    );
    result.put('statusCode', RestContext.response.statusCode);
    return result;
  }

  private static Id recordIdOf(Map<String, Object> result) {
    System.assertEquals(201, result.get('statusCode'), JSON.serialize(result));
    return (Id) (String) ((Map<String, Object>) result.get('records'))
      .get('recordId');
  }

  @IsTest
  static void matchesOpenOpportunityFirst() {
    makeLead(PROJECT);
    Opportunity__c opp = makeOpp('Open');

    Test.startTest();
    Map<String, Object> result = post(payload(PROJECT, null));
    Test.stopTest();

    System.assertEquals(opp.Id, recordIdOf(result));
    System.assertEquals(
      [SELECT Id FROM CallAnchor_Log__c].Id,
      (Id) (String) result.get('id'),
      'Recording File must attach to the log'
    );
    CallAnchor_Log__c callLog = [
      SELECT
        Opportunity__c,
        Lead__c,
        Call_Task_Id__c,
        Call_Anchor_Call_Id__c,
        Call_Anchor_Duration_Seconds__c,
        Call_Anchor_Recording_Url__c,
        Call_Anchor_Disposition__c
      FROM CallAnchor_Log__c
    ];
    System.assertEquals(opp.Id, callLog.Opportunity__c);
    System.assertEquals(null, callLog.Lead__c);
    System.assertEquals('CA-1', callLog.Call_Anchor_Call_Id__c);
    System.assertEquals(42, callLog.Call_Anchor_Duration_Seconds__c);
    System.assertEquals('Interested', callLog.Call_Anchor_Disposition__c);
    Task callTask = [
      SELECT WhatId, Status, Subject, CallAnchor_Log__c
      FROM Task
      WHERE Id = :callLog.Call_Task_Id__c
    ];
    System.assertEquals(opp.Id, callTask.WhatId);
    System.assertEquals(callLog.Id, callTask.CallAnchor_Log__c);
    System.assertEquals('Completed', callTask.Status);
  }

  @IsTest
  static void closedOpportunityFallsBackToOpenLead() {
    Lead__c lead = makeLead(PROJECT);
    makeOpp('Closed-Lost');

    Test.startTest();
    Map<String, Object> result = post(payload(PROJECT, null));
    Test.stopTest();

    System.assertEquals(lead.Id, recordIdOf(result));
    System.assertEquals(
      lead.Id,
      [SELECT Lead__c FROM CallAnchor_Log__c].Lead__c
    );
  }

  @IsTest
  static void projectFromSlugMatchesLead() {
    Lead__c lead = makeLead(PROJECT);
    Test.startTest();
    Map<String, Object> result = post(
      payload('call-anchor-test-project', null)
    );
    Test.stopTest();
    System.assertEquals(lead.Id, recordIdOf(result));
  }

  @IsTest
  static void closedLeadCreatesNewLead() {
    Lead__c lead = makeLead(PROJECT);
    String reason = Lead__c.Lost_Reason__c.getDescribe().getPicklistValues()[0]
      .getValue();
    lead.Lead_Status__c = CallAnchorWebhookService.CLOSED_LEAD_STATUS;
    lead.Lost_Reason__c = reason;
    update lead;

    Test.startTest();
    Map<String, Object> result = post(payload(PROJECT, null));
    Test.stopTest();

    Id newId = recordIdOf(result);
    System.assertNotEquals(lead.Id, newId);
    Lead__c created = [
      SELECT Mobile_Number__c, Project_Name__r.Name, Lead_Status__c
      FROM Lead__c
      WHERE Id = :newId
    ];
    System.assertEquals(PHONE, created.Mobile_Number__c);
    System.assertEquals(PROJECT, created.Project_Name__r.Name);
  }

  @IsTest
  static void noMatchCreatesLeadWithProjectAndFollowUp() {
    Test.startTest();
    Map<String, Object> result = post(payload(PROJECT, '2099-01-05T09:30:00Z'));
    Test.stopTest();

    Id newId = recordIdOf(result);
    Lead__c created = [
      SELECT Name, Lead_Status__c, Project_Name__r.Name, Lead_Source__c
      FROM Lead__c
      WHERE Id = :newId
    ];
    System.assertEquals('Test Caller', created.Name);
    System.assertEquals(PROJECT, created.Project_Name__r.Name);
    System.assertEquals(2, [SELECT COUNT() FROM Task WHERE WhatId = :newId]);
    Task followUp = [
      SELECT Status, ActivityDate, IsReminderSet, CallAnchor_Log__c
      FROM Task
      WHERE WhatId = :newId AND Status = 'Not Started'
    ];
    System.assertEquals(
      [SELECT Id FROM CallAnchor_Log__c].Id,
      followUp.CallAnchor_Log__c
    );
    System.assertEquals(Date.newInstance(2099, 1, 5), followUp.ActivityDate);
    System.assert(followUp.IsReminderSet);
  }

  @IsTest
  static void noProjectCreatesNewStatusLead() {
    Test.startTest();
    Map<String, Object> result = post(payload(null, null));
    Test.stopTest();
    Lead__c created = [
      SELECT Project_Name__c
      FROM Lead__c
      WHERE Id = :recordIdOf(result)
    ];
    System.assertEquals(null, created.Project_Name__c);
  }

  @IsTest
  static void duplicateCheckRejectionLogsOnExistingLead() {
    // An open lead with this phone but no project: the org's duplicate check rejects a new lead
    // for any project, so the call must land on this lead instead.
    Lead__c lead = makeLead(null);
    Test.startTest();
    Map<String, Object> result = post(payload('Other Test Project', null));
    Test.stopTest();
    System.assertEquals(lead.Id, recordIdOf(result));
  }

  @IsTest
  static void findDuplicatePrefersSameProject() {
    Lead__c lead = makeLead(PROJECT);
    System.assertEquals(
      lead.Id,
      CallAnchorWebhookService.findDuplicate(PHONE, PROJECT)
    );
    System.assertEquals(
      lead.Id,
      CallAnchorWebhookService.findDuplicate(PHONE, null)
    );
    System.assertEquals(
      null,
      CallAnchorWebhookService.findDuplicate('9000000099', PROJECT)
    );
  }

  @IsTest
  static void ownerIsAgentByMobileElseFallback() {
    User me = [
      SELECT Id, MobilePhone
      FROM User
      WHERE Id = :UserInfo.getUserId()
    ];
    String mobile = CallAnchorWebhookService.cleanPhone(me.MobilePhone);
    if (mobile != null) {
      Id owner = CallAnchorWebhookService.ownerFor('+91' + mobile);
      System.assertNotEquals(null, owner);
    }
    System.assertNotEquals(null, CallAnchorWebhookService.ownerFor(null));
    System.assertNotEquals(null, CallAnchorWebhookService.ownerFor('123'));
  }

  @IsTest
  static void rejectsBadRequests() {
    System.assertEquals(400, post(null).get('statusCode'));
    System.assertEquals(400, post('not json').get('statusCode'));
    System.assertEquals(400, post('{"disposition":{}}').get('statusCode'));
    System.assertEquals(
      400,
      post('{"call":{"calleePhone":"12"}}').get('statusCode')
    );
    System.assertEquals(
      400,
      post('{"call":{"calleePhone":"9988776655","startedAt":"yesterday"}}')
        .get('statusCode')
    );
  }

  @IsTest
  static void cleanPhoneAndValueAt() {
    System.assertEquals(
      '9988776655',
      CallAnchorWebhookService.cleanPhone('+91 99887-76655')
    );
    System.assertEquals(null, CallAnchorWebhookService.cleanPhone(''));
    Map<String, Object> data = new Map<String, Object>{
      'a' => new Map<String, Object>{ 'b' => 1 }
    };
    System.assertEquals(1, CallAnchorWebhookService.valueAt(data, 'a.b'));
    System.assertEquals(null, CallAnchorWebhookService.valueAt(data, 'a.b.c'));
  }
}
