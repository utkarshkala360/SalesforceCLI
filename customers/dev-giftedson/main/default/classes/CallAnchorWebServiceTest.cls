@IsTest
private class CallAnchorWebServiceTest {
  private static final String RUNNER_USERNAME_PREFIX = 'ca.webhook.runner.';
  private static final String PERMSET_NAME = 'Call_Anchor_AI_Insights';

  @TestSetup
  static void setup() {
    // New fields have no profile FLS, so tests run as a user holding the feature permset.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Profile adminProfile = [
        SELECT Id
        FROM Profile
        WHERE Name = 'System Administrator'
        LIMIT 1
      ];
      User runner = new User(
        Alias = 'carun',
        Email = 'ca.runner@example.com',
        EmailEncodingKey = 'UTF-8',
        LastName = 'Runner',
        LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US',
        ProfileId = adminProfile.Id,
        TimeZoneSidKey = 'Asia/Kolkata',
        Username = RUNNER_USERNAME_PREFIX +
          System.now().getTime() +
          '@example.com'
      );
      insert runner;

      PermissionSet ps = [
        SELECT Id
        FROM PermissionSet
        WHERE Name = :PERMSET_NAME
        LIMIT 1
      ];
      insert new PermissionSetAssignment(
        AssigneeId = runner.Id,
        PermissionSetId = ps.Id
      );
    }
  }

  private static User runner() {
    return [
      SELECT Id
      FROM User
      WHERE Username LIKE :(RUNNER_USERNAME_PREFIX + '%')
      LIMIT 1
    ];
  }

  private static Map<String, Object> callBlock(
    String callId,
    Boolean withRecording
  ) {
    return new Map<String, Object>{
      'id' => callId,
      'callType' => 'Outgoing',
      'calleePhone' => '+91 98765 43210',
      'calleeName' => 'Aryan',
      'agentName' => 'Nobody Matches',
      'agentNumber' => '+919634687270',
      'startedAt' => '2026-09-21T10:15:00.000Z',
      'durationSeconds' => 125,
      'recordingUrl' => withRecording
        ? 'https://example.com/recording.mp3'
        : null
    };
  }

  private static Map<String, Object> aiInsights() {
    return new Map<String, Object>{
      'status' => 'ready',
      'sentimentScore' => 78,
      'momSummary' => 'Customer is interested and asked for a callback.',
      'nextActions' => new List<Object>{
        new Map<String, Object>{
          'title' => 'Call back with pricing',
          'priority' => 'high'
        },
        new Map<String, Object>{
          'title' => 'Send brochure',
          'priority' => 'low'
        },
        new Map<String, Object>{ 'title' => '  ', 'priority' => 'low' }
      }
    };
  }

  private static Map<String, Object> transcript() {
    // Deliberately out of order to check sorting by seq.
    return new Map<String, Object>{
      'segments' => new List<Object>{
        new Map<String, Object>{
          'seq' => 1,
          'speakerRole' => 'customer',
          'text' => 'Yes, speaking.'
        },
        new Map<String, Object>{
          'seq' => 0,
          'speakerRole' => 'agent',
          'text' => 'Hello, am I speaking with Aryan?'
        },
        new Map<String, Object>{
          'seq' => 2,
          'speakerRole' => 'system',
          'text' => 'On hold'
        }
      }
    };
  }

  private static Map<String, Object> recordingReady(String callId) {
    return new Map<String, Object>{
      'event' => 'recording.ready',
      'hasRecording' => true,
      'call' => callBlock(callId, true),
      'aiInsights' => aiInsights(),
      'transcript' => transcript()
    };
  }

  private static Map<String, Object> callCompleted(String callId) {
    return new Map<String, Object>{
      'event' => 'call.completed',
      'hasRecording' => false,
      'call' => callBlock(callId, false)
    };
  }

  private static Map<String, Object> post(Map<String, Object> payload) {
    RestRequest req = new RestRequest();
    req.requestURI = '/services/apexrest/CallAnchorWebhook';
    req.httpMethod = 'POST';
    req.requestBody = Blob.valueOf(JSON.serialize(payload));
    RestContext.request = req;
    RestContext.response = new RestResponse();

    CallAnchorWebService.handleWebhook();

    return (Map<String, Object>) JSON.deserializeUntyped(
      RestContext.response.responseBody.toString()
    );
  }

  private static Task taskFor(String callId) {
    return [
      SELECT
        Id,
        Description,
        Call_Anchor_MoM__c,
        Call_Anchor_Next_Actions__c,
        Call_Anchor_Sentiment_Score__c
      FROM Task
      WHERE Call_Id__c = :callId
    ];
  }

  @IsTest
  static void recordingReadyStoresAiInsights() {
    System.runAs(runner()) {
      Test.startTest();
      Map<String, Object> res = post(recordingReady('ca_ai_1'));
      Test.stopTest();

      Assert.areEqual(
        true,
        res.get('success'),
        'Webhook should succeed: ' + res
      );

      Task t = taskFor('ca_ai_1');
      Assert.isTrue(
        t.Description.startsWith('Call ID: ca_ai_1'),
        'Existing call details stay first'
      );
      Assert.isTrue(
        t.Description.endsWith(
          CallAnchorWebService.AI_BLOCK_MARKER +
            '\nMoM:\nCustomer is interested and asked for a callback.' +
            '\n\nNext Actions:\nCall back with pricing\nSend brochure' +
            '\n\nCall Transcript:\nAgent: Hello, am I speaking with Aryan?\nUser: Yes, speaking.\nSystem: On hold'
        ),
        t.Description
      );
      Assert.areEqual(
        'Customer is interested and asked for a callback.',
        t.Call_Anchor_MoM__c
      );
      Assert.areEqual(
        'Call back with pricing\nSend brochure',
        t.Call_Anchor_Next_Actions__c
      );
      Assert.areEqual(78, t.Call_Anchor_Sentiment_Score__c);
    }
  }

  @IsTest
  static void laterRecordingReadyUpdatesExistingTask() {
    System.runAs(runner()) {
      Test.startTest();
      Map<String, Object> first = post(callCompleted('ca_ai_2'));
      Map<String, Object> second = post(recordingReady('ca_ai_2'));
      Test.stopTest();

      Assert.areEqual(true, first.get('success'));
      Assert.areEqual(
        true,
        second.get('duplicate'),
        'Same call.id must not create a second Task'
      );
      Assert.areEqual(first.get('taskId'), second.get('taskId'));
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM Task WHERE Call_Id__c = 'ca_ai_2']
      );

      Task t = taskFor('ca_ai_2');
      Assert.areEqual(78, t.Call_Anchor_Sentiment_Score__c);
      Assert.isTrue(t.Description.startsWith('Call ID: ca_ai_2'));
      Assert.isTrue(t.Description.contains('User: Yes, speaking.'));
    }
  }

  @IsTest
  static void callCompletedLeavesInsightFieldsBlank() {
    System.runAs(runner()) {
      Test.startTest();
      post(callCompleted('ca_ai_3'));
      Test.stopTest();

      Task t = taskFor('ca_ai_3');
      Assert.isFalse(
        t.Description.contains(CallAnchorWebService.AI_BLOCK_MARKER)
      );
      Assert.isNull(t.Call_Anchor_MoM__c);
      Assert.isNull(t.Call_Anchor_Next_Actions__c);
      Assert.isNull(t.Call_Anchor_Sentiment_Score__c);
    }
  }

  @IsTest
  static void malformedInsightsAreIgnored() {
    System.runAs(runner()) {
      Map<String, Object> root = new Map<String, Object>{
        'aiInsights' => new Map<String, Object>{
          'sentimentScore' => 'not a number',
          'momSummary' => null,
          'nextActions' => 'not a list'
        },
        'transcript' => new Map<String, Object>{
          'segments' => new List<Object>{
            'not a map',
            new Map<String, Object>{
              'speakerRole' => 'customer',
              'text' => ''
            },
            new Map<String, Object>{ 'text' => 'No role or seq' }
          }
        }
      };

      Task t = new Task();
      Boolean changed = CallAnchorWebService.applyAiInsights(t, root);

      Assert.isTrue(changed, 'The one valid segment should still be stored');
      Assert.areEqual(
        CallAnchorWebService.AI_BLOCK_MARKER +
        '\nCall Transcript:\nUnknown: No role or seq',
        t.Description
      );
      Assert.isNull(t.Call_Anchor_Sentiment_Score__c);
      Assert.isNull(t.Call_Anchor_Next_Actions__c);
      Assert.isNull(t.Call_Anchor_MoM__c);

      Assert.isFalse(
        CallAnchorWebService.applyAiInsights(
          new Task(),
          new Map<String, Object>()
        ),
        'No aiInsights means nothing to apply'
      );
    }
  }

  @IsTest
  static void longTextIsTruncatedAndRetriesDoNotStack() {
    System.runAs(runner()) {
      List<Object> segments = new List<Object>();
      String chunk = 'x'.repeat(1000);
      for (Integer i = 0; i < 40; i++) {
        segments.add(
          new Map<String, Object>{
            'seq' => i,
            'speakerRole' => 'agent',
            'text' => chunk
          }
        );
      }
      Map<String, Object> root = new Map<String, Object>{
        'aiInsights' => new Map<String, Object>{
          'momSummary' => 'm'.repeat(400),
          'nextActions' => new List<Object>{
            new Map<String, Object>{ 'title' => 'a'.repeat(400) }
          }
        },
        'transcript' => new Map<String, Object>{ 'segments' => segments }
      };

      Task t = new Task(Description = 'Call ID: x');
      CallAnchorWebService.applyAiInsights(t, root);

      Assert.areEqual(255, t.Call_Anchor_MoM__c.length());
      Assert.areEqual(255, t.Call_Anchor_Next_Actions__c.length());
      Assert.areEqual(32000, t.Description.length());

      // A retry of the same delivery replaces the block instead of appending a second one.
      Task retry = new Task(
        Description = 'Call ID: x\n\n' +
          CallAnchorWebService.AI_BLOCK_MARKER +
          '\nold'
      );
      CallAnchorWebService.applyAiInsights(
        retry,
        new Map<String, Object>{
          'aiInsights' => new Map<String, Object>{ 'momSummary' => 'new' }
        }
      );
      Assert.areEqual(
        'Call ID: x\n\n' + CallAnchorWebService.AI_BLOCK_MARKER + '\nMoM:\nnew',
        retry.Description
      );
    }
  }

  @IsTest
  static void missingPhoneIsRejected() {
    System.runAs(runner()) {
      Map<String, Object> payload = recordingReady('ca_ai_4');
      ((Map<String, Object>) payload.get('call')).remove('calleePhone');

      Test.startTest();
      Map<String, Object> res = post(payload);
      Test.stopTest();

      Assert.areEqual(false, res.get('success'));
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM Task WHERE Call_Id__c = 'ca_ai_4']
      );
    }
  }
}
