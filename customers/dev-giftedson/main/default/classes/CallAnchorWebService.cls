@RestResource(urlMapping='/CallAnchorWebhook/*')
global without sharing class CallAnchorWebService {
  @HttpPost
  global static void handleWebhook() {
    RestResponse res = RestContext.response;
    res.addHeader('Content-Type', 'application/json');

    try {
      String requestBody = RestContext.request.requestBody.toString();

      if (String.isBlank(requestBody)) {
        sendError(400, 'Empty request body.');
        return;
      }

      Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(
        requestBody
      );

      Map<String, Object> callData;

      if (root.containsKey('call') && root.get('call') != null) {
        callData = (Map<String, Object>) root.get('call');
      } else {
        callData = root;
      }

      /*
       * =========================================================
       * READ CALL ANCHOR DATA
       * =========================================================
       */

      String callId = getString(callData, 'id');

      String callType = getString(callData, 'callType');

      String agentName = getString(callData, 'agentName');

      // Agent mobile supplied by the Call Anchor webhook.
      String agentMobile = getString(callData, 'agentNumber');

      String startedAt = getString(callData, 'startedAt');

      String recordingUrl = getString(callData, 'recordingUrl');

      String dispositionLabel = getString(callData, 'dispositionLabel');

      String dispositionNote = getString(callData, 'dispositionNote');

      String dispositionScheduledAt = getString(
        callData,
        'dispositionScheduledAt'
      );

      /*
       * =========================================================
       * IDENTIFY CUSTOMER NAME / PHONE
       * =========================================================
       */

      String customerPhone;
      String customerName;

      if (!String.isBlank(callType) && callType.toLowerCase() == 'incoming') {
        customerPhone = firstNonBlank(
          new List<String>{
            getString(callData, 'callerPhone'),
            getString(callData, 'calleePhone'),
            getString(callData, 'customerPhone'),
            getString(callData, 'phone')
          }
        );

        customerName = firstNonBlank(
          new List<String>{
            getString(callData, 'callerName'),
            getString(callData, 'calleeName'),
            getString(callData, 'customerName'),
            getString(callData, 'name')
          }
        );
      } else {
        customerPhone = firstNonBlank(
          new List<String>{
            getString(callData, 'calleePhone'),
            getString(callData, 'callerPhone'),
            getString(callData, 'customerPhone'),
            getString(callData, 'phone')
          }
        );

        customerName = firstNonBlank(
          new List<String>{
            getString(callData, 'calleeName'),
            getString(callData, 'callerName'),
            getString(callData, 'customerName'),
            getString(callData, 'name')
          }
        );
      }

      if (String.isBlank(customerPhone)) {
        sendError(400, 'Customer phone number is missing.');

        return;
      }

      String normalizedPhone = normalizePhone(customerPhone);

      /*
       * =========================================================
       * DUPLICATE CALL CHECK
       * =========================================================
       */

      if (!String.isBlank(callId)) {
        List<Task> existingTasks = [
          SELECT Id, Description
          FROM Task
          WHERE Call_Id__c = :callId
          LIMIT 1
        ];

        if (!existingTasks.isEmpty()) {
          // AI insights arrive only on recording.ready, which can come after
          // call.completed already created the Task, so fill them in here.
          Task existingTask = new Task(
            Id = existingTasks[0].Id,
            Description = existingTasks[0].Description
          );

          if (applyAiInsights(existingTask, root)) {
            update existingTask;
          }

          sendSuccess(
            new Map<String, Object>{
              'success' => true,
              'duplicate' => true,
              'taskId' => existingTasks[0].Id
            }
          );

          return;
        }
      }

      /*
       * =========================================================
       * FIND LEAD USING MobilePhone
       * =========================================================
       */

      Lead leadRecord = findLeadByMobile(normalizedPhone);

      Boolean leadCreated = false;

      /*
       * =========================================================
       * UNKNOWN NUMBER → CREATE NEW LEAD
       * =========================================================
       */

      if (leadRecord == null) {
        leadRecord = new Lead();

        if (!String.isBlank(customerName)) {
          leadRecord.LastName = customerName;
        }

        // Standard mandatory Lead fields

        leadRecord.Company = 'Unknown';

        // Client's primary phone field
        leadRecord.MobilePhone = customerPhone;

        insert leadRecord;

        leadCreated = true;
      }

      /*
       * =========================================================
       * CREATE TASK
       * =========================================================
       */

      Task taskRecord = new Task();

      /*
       * Lead relationship
       */
      taskRecord.WhoId = leadRecord.Id;

      /*
       * Task Owner
       */
      Id agentUserId = findAgentUser(agentName);

      if (agentUserId != null) {
        taskRecord.OwnerId = agentUserId;
      } else {
        taskRecord.OwnerId = UserInfo.getUserId();
      }

      /*
       * =========================================================
       * SUBJECT
       * =========================================================
       */

      String displayName = !String.isBlank(customerName)
        ? customerName
        : customerPhone;

      String normalizedCallType = normalizeCallType(callType);

      taskRecord.Subject =
        normalizedCallType +
        ' Call - ' +
        displayName +
        ' - ' +
        customerPhone;

      taskRecord.Status = 'Completed';

      /*
       * =========================================================
       * CALL DATETIME
       * =========================================================
       */

      Datetime callDateTime = parseDateTime(startedAt);

      if (callDateTime != null) {
        taskRecord.ActivityDate = callDateTime.date();

        taskRecord.Call_Started_At__c = callDateTime;
      } else {
        taskRecord.ActivityDate = Date.today();
      }

      /*
       * =========================================================
       * STANDARD CALL ANCHOR TASK FIELDS
       * =========================================================
       */

      taskRecord.Agent_Name__c = agentName;

      // Preserve the webhook phone value, including + and leading zeros.
      taskRecord.Agent_Mobile__c = agentMobile;

      taskRecord.Call_Id__c = callId;

      taskRecord.Recording_URL__c = recordingUrl;

      taskRecord.Call_Type__c = normalizedCallType;

      taskRecord.Disposition__c = dispositionLabel;

      taskRecord.Disposition_Note__c = dispositionNote;

      /*
       * Duration
       */
      if (
        callData.containsKey('durationSeconds') &&
        callData.get('durationSeconds') != null
      ) {
        try {
          taskRecord.Duration_Seconds__c = Decimal.valueOf(
            String.valueOf(callData.get('durationSeconds'))
          );
        } catch (Exception ignored) {
        }
      }

      /*
       * =========================================================
       * DISPOSITION
       * =========================================================
       */

      Map<String, Object> disposition = getDisposition(root, callData);

      if (disposition != null) {
        Map<String, Object> dispositionFields = getMap(disposition, 'fields');

        if (dispositionFields != null) {
          /*
           * Generic disposition outcome
           */
          if (String.isBlank(dispositionLabel)) {
            dispositionLabel = getString(dispositionFields, 'outcome');

            taskRecord.Disposition__c = dispositionLabel;
          }

          /*
           * Generic disposition note
           */
          if (String.isBlank(dispositionNote)) {
            dispositionNote = getString(dispositionFields, 'note');

            taskRecord.Disposition_Note__c = dispositionNote;
          }

          /*
           * Scheduled follow-up
           */
          if (String.isBlank(dispositionScheduledAt)) {
            dispositionScheduledAt = getString(
              dispositionFields,
              'scheduled-at'
            );
          }
        }
      }

      /*
       * =========================================================
       * REMINDER
       * =========================================================
       */

      Datetime scheduledDate = parseDateTime(dispositionScheduledAt);

      if (scheduledDate != null) {
        taskRecord.Callback_scheduled__c = scheduledDate;

        taskRecord.IsReminderSet = true;

        taskRecord.ReminderDateTime = scheduledDate;
      }

      /*
       * =========================================================
       * DESCRIPTION
       * =========================================================
       */

      List<String> descriptionLines = new List<String>();

      if (!String.isBlank(callId)) {
        descriptionLines.add('Call ID: ' + callId);
      }

      if (!String.isBlank(callType)) {
        descriptionLines.add('Call Type: ' + callType);
      }

      if (!String.isBlank(agentName)) {
        descriptionLines.add('Agent: ' + agentName);
      }

      if (!String.isBlank(startedAt)) {
        descriptionLines.add('Started At: ' + startedAt);
      }

      if (!String.isBlank(recordingUrl)) {
        descriptionLines.add('Recording URL: ' + recordingUrl);
      }

      if (!String.isBlank(dispositionLabel)) {
        descriptionLines.add('Disposition: ' + dispositionLabel);
      }

      if (!String.isBlank(dispositionNote)) {
        descriptionLines.add('Disposition Note: ' + dispositionNote);
      }

      taskRecord.Description = String.join(descriptionLines, '\n');

      applyAiInsights(taskRecord, root);

      /*
       * =========================================================
       * INSERT TASK
       * =========================================================
       */

      insert taskRecord;

      /*
       * =========================================================
       * RESPONSE TO CALL ANCHOR
       * =========================================================
       */

      sendSuccess(
        new Map<String, Object>{
          'success' => true,
          'leadId' => leadRecord.Id,
          'leadCreated' => leadCreated,
          'taskId' => taskRecord.Id
        }
      );
    } catch (Exception e) {
      sendError(500, e.getMessage() + ' | Line: ' + e.getLineNumber());
    }
  }

  /*
   * =============================================================
   * AI INSIGHTS (transcript, MoM, next actions, sentiment score)
   * =============================================================
   */

  // Task can't have Long Text Area custom fields: MoM and Next Actions fields are
  // Text Area (255) for list views/reports, and the full text goes in Description.
  private static final Integer TEXT_AREA_MAX_LENGTH = 255;
  private static final Integer DESCRIPTION_MAX_LENGTH = 32000;
  // Everything from this marker on is rewritten on each delivery, so retries don't stack.
  @TestVisible
  private static final String AI_BLOCK_MARKER = '===== Call Anchor AI Insights =====';

  // Transcript speaker labels requested by the business: "User" for the customer.
  private static final Map<String, String> SPEAKER_LABELS = new Map<String, String>{
    'agent' => 'Agent',
    'customer' => 'User',
    'system' => 'System',
    'unknown' => 'Unknown'
  };

  // Call Anchor sends aiInsights (and transcript with it) only when the AI
  // status is ready; returns true when at least one field was set.
  @TestVisible
  private static Boolean applyAiInsights(
    Task taskRecord,
    Map<String, Object> root
  ) {
    Map<String, Object> aiInsights = getMap(root, 'aiInsights');

    if (aiInsights == null) {
      return false;
    }

    List<String> sections = new List<String>();

    String mom = getString(aiInsights, 'momSummary');

    if (!String.isBlank(mom)) {
      mom = mom.trim();
      taskRecord.Call_Anchor_MoM__c = mom.abbreviate(TEXT_AREA_MAX_LENGTH);
      sections.add('MoM:\n' + mom);
    }

    String nextActions = buildNextActions(aiInsights.get('nextActions'));

    if (!String.isBlank(nextActions)) {
      taskRecord.Call_Anchor_Next_Actions__c = nextActions.abbreviate(
        TEXT_AREA_MAX_LENGTH
      );
      sections.add('Next Actions:\n' + nextActions);
    }

    Decimal score = toDecimal(aiInsights.get('sentimentScore'));

    if (score != null) {
      taskRecord.Call_Anchor_Sentiment_Score__c = score.round(
        System.RoundingMode.HALF_UP
      );
    }

    String transcript = buildTranscript(getMap(root, 'transcript'));

    if (!String.isBlank(transcript)) {
      sections.add('Call Transcript:\n' + transcript);
    }

    if (!sections.isEmpty()) {
      String base = taskRecord.Description == null
        ? ''
        : taskRecord.Description;
      Integer markerAt = base.indexOf(AI_BLOCK_MARKER);

      if (markerAt >= 0) {
        base = base.substring(0, markerAt);
      }

      base = base.trim();
      String block = AI_BLOCK_MARKER + '\n' + String.join(sections, '\n\n');

      taskRecord.Description = (String.isBlank(base)
          ? block
          : base + '\n\n' + block)
        .abbreviate(DESCRIPTION_MAX_LENGTH);
    }

    return !sections.isEmpty() || score != null;
  }

  private static String buildNextActions(Object rawActions) {
    if (!(rawActions instanceof List<Object>)) {
      return null;
    }

    List<String> titles = new List<String>();

    for (Object item : (List<Object>) rawActions) {
      if (item instanceof Map<String, Object>) {
        String title = getString((Map<String, Object>) item, 'title');

        if (!String.isBlank(title)) {
          titles.add(title.trim());
        }
      }
    }

    return titles.isEmpty() ? null : String.join(titles, '\n');
  }

  private static String buildTranscript(Map<String, Object> transcript) {
    if (
      transcript == null ||
      !(transcript.get('segments') instanceof List<Object>)
    ) {
      return null;
    }

    List<Object> segments = (List<Object>) transcript.get('segments');

    // Segments should already be sorted by seq; sort anyway so the text reads in order.
    Map<Decimal, String> linesBySeq = new Map<Decimal, String>();
    Integer position = 0;

    for (Object item : segments) {
      position++;

      if (!(item instanceof Map<String, Object>)) {
        continue;
      }

      Map<String, Object> segment = (Map<String, Object>) item;
      String text = getString(segment, 'text');

      if (String.isBlank(text)) {
        continue;
      }

      String role = getString(segment, 'speakerRole');
      String speaker = String.isBlank(role)
        ? 'Unknown'
        : SPEAKER_LABELS.containsKey(role.toLowerCase())
            ? SPEAKER_LABELS.get(role.toLowerCase())
            : role.capitalize();

      Decimal seq = toDecimal(segment.get('seq'));
      // Fall back to arrival order, after any numbered segments.
      Decimal key = seq != null ? seq : 1000000 + position;

      linesBySeq.put(key, speaker + ': ' + text.trim());
    }

    if (linesBySeq.isEmpty()) {
      return null;
    }

    List<Decimal> keys = new List<Decimal>(linesBySeq.keySet());
    keys.sort();

    List<String> lines = new List<String>();

    for (Decimal key : keys) {
      lines.add(linesBySeq.get(key));
    }

    return String.join(lines, '\n');
  }

  private static Decimal toDecimal(Object value) {
    if (value == null) {
      return null;
    }

    try {
      return Decimal.valueOf(String.valueOf(value));
    } catch (Exception ignored) {
      return null;
    }
  }

  /*
   * =============================================================
   * FIND LEAD USING MobilePhone
   * =============================================================
   */

  private static Lead findLeadByMobile(String incomingPhone) {
    if (String.isBlank(incomingPhone)) {
      return null;
    }

    String comparisonNumber = getLastDigits(incomingPhone, 10);

    String suffix = getLastDigits(comparisonNumber, 4);

    String searchPattern = '%' + suffix;

    List<Lead> candidates = [
      SELECT Id, FirstName, LastName, Company, MobilePhone
      FROM Lead
      WHERE MobilePhone LIKE :searchPattern
      LIMIT 200
    ];

    for (Lead leadItem : candidates) {
      String salesforcePhone = normalizePhone(leadItem.MobilePhone);

      if (String.isBlank(salesforcePhone)) {
        continue;
      }

      String salesforceComparison = getLastDigits(salesforcePhone, 10);

      if (salesforceComparison == comparisonNumber) {
        return leadItem;
      }
    }

    return null;
  }

  /*
   * =============================================================
   * PHONE NORMALIZATION
   * =============================================================
   */

  private static String normalizePhone(String phone) {
    if (String.isBlank(phone)) {
      return null;
    }

    return phone.replaceAll('[^0-9]', '');
  }

  private static String getLastDigits(String value, Integer digits) {
    if (String.isBlank(value)) {
      return value;
    }

    if (value.length() <= digits) {
      return value;
    }

    return value.substring(value.length() - digits);
  }

  /*
   * =============================================================
   * FIND AGENT USER
   * =============================================================
   */

  private static Id findAgentUser(String agentName) {
    if (String.isBlank(agentName)) {
      return null;
    }

    List<User> users = [
      SELECT Id
      FROM User
      WHERE Name = :agentName AND IsActive = TRUE
      LIMIT 1
    ];

    if (!users.isEmpty()) {
      return users[0].Id;
    }

    return null;
  }

  /*
   * =============================================================
   * NORMALIZE CALL TYPE
   * =============================================================
   */

  private static String normalizeCallType(String callType) {
    if (String.isBlank(callType)) {
      return 'Call';
    }

    if (callType.toLowerCase() == 'incoming') {
      return 'Incoming';
    }

    if (callType.toLowerCase() == 'outgoing') {
      return 'Outgoing';
    }

    return callType;
  }

  /*
   * =============================================================
   * DATETIME PARSER
   * =============================================================
   */

  private static Datetime parseDateTime(String value) {
    if (String.isBlank(value)) {
      return null;
    }

    try {
      return (Datetime) JSON.deserialize('"' + value + '"', Datetime.class);
    } catch (Exception e) {
      try {
        return Datetime.valueOf(value);
      } catch (Exception ignored) {
        return null;
      }
    }
  }

  /*
   * =============================================================
   * DISPOSITION
   * =============================================================
   */

  private static Map<String, Object> getDisposition(
    Map<String, Object> root,
    Map<String, Object> callData
  ) {
    if (root.containsKey('disposition') && root.get('disposition') != null) {
      return (Map<String, Object>) root.get('disposition');
    }

    if (
      callData.containsKey('disposition') && callData.get('disposition') != null
    ) {
      return (Map<String, Object>) callData.get('disposition');
    }

    return null;
  }

  /*
   * =============================================================
   * JSON HELPERS
   * =============================================================
   */

  private static String getString(Map<String, Object> data, String key) {
    if (data == null || !data.containsKey(key) || data.get(key) == null) {
      return null;
    }

    return String.valueOf(data.get(key));
  }

  private static Map<String, Object> getMap(
    Map<String, Object> data,
    String key
  ) {
    if (data == null || !data.containsKey(key) || data.get(key) == null) {
      return null;
    }

    return (Map<String, Object>) data.get(key);
  }

  private static String firstNonBlank(List<String> values) {
    for (String value : values) {
      if (!String.isBlank(value)) {
        return value;
      }
    }

    return null;
  }

  /*
   * =============================================================
   * SUCCESS RESPONSE
   * =============================================================
   */

  private static void sendSuccess(Map<String, Object> responseData) {
    RestContext.response.statusCode = 200;

    RestContext.response.responseBody = Blob.valueOf(
      JSON.serialize(responseData)
    );
  }

  /*
   * =============================================================
   * ERROR RESPONSE
   * =============================================================
   */

  private static void sendError(Integer statusCode, String message) {
    RestContext.response.statusCode = statusCode;

    RestContext.response.responseBody = Blob.valueOf(
      JSON.serialize(
        new Map<String, Object>{ 'success' => false, 'message' => message }
      )
    );
  }
}
