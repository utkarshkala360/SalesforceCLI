@RestResource(urlMapping='/CallAnchorWebhook/*')
global with sharing class CallAnchorWebhookService {
  // Naiknavare uses the custom Lead__c and Opportunity__c objects, not the standard ones.
  //   1. Opportunity__c matching the callee phone AND the project picked in the disposition.
  //      A Closed-Lost / Booking_Cancelled match is skipped and the Lead check runs.
  //   2. Lead__c matching phone AND project that is not Closed/Lost.
  //   3. Otherwise a new Lead__c. If the org's Lead_Duplication_Check trigger rejects it,
  //      the call is logged on the duplicate that trigger found.
  // Every call creates a call Task, a CallAnchor_Log__c with the Call Anchor fields, and a
  // follow-up Task when a callback is scheduled.

  // Owner when the agent's mobile matches no active User (System Admin).
  private static final Id FALLBACK_OWNER_ID = '0055g000006vPNaAAM';

  private static final List<String> OPP_PHONE_FIELDS = new List<String>{
    'Primary_Contact_Phone__c',
    'Primary_Account_Phone__c',
    'Alternate_Contact_Number__c'
  };
  private static final List<String> LEAD_PHONE_FIELDS = new List<String>{
    'Mobile_Number__c',
    'Alternate_Mobile_Number__c'
  };

  @TestVisible
  private static final Set<String> CLOSED_OPP_STAGES = new Set<String>{
    'Closed-Lost',
    'Booking_Cancelled'
  };
  @TestVisible
  private static final String CLOSED_LEAD_STATUS = 'Closed/Lost';
  private static final Set<String> INACTIVE_LEAD_STATUSES = new Set<String>{
    'Closed/Lost',
    'Converted'
  };
  private static final Set<String> INACTIVE_OPP_STAGES = new Set<String>{
    'Closed-Lost',
    'Booking Confirmed',
    'Booking_Cancelled'
  };

  // Disposition keys that may carry the project name, tried in order.
  private static final List<String> PROJECT_KEYS = new List<String>{
    'project-name',
    'project',
    'project_name',
    'projectName'
  };

  private static final String NEW_LEAD_SOURCE = 'CTI Call';
  private static final String NEW_LEAD_COUNTRY = '+91';

  private static final String CALL_SUBTYPE = 'Call';

  // Call Task (unchanged from the standard Call Anchor template, minus the Call Anchor fields,
  // which live on CallAnchor_Log__c here).
  private static final Map<String, String> ACTIVITY_FIELDS = new Map<String, String>{
    'Subject' => 'calc.subject',
    'Status' => 'calc.status',
    'TaskSubtype' => 'calc.callSubtype',
    'OwnerId' => 'calc.ownerId',
    'ActivityDate' => 'calc.activityDate',
    'Description' => 'calc.rawPayload'
  };

  // Created only when the call has a callback scheduled (call.dispositionScheduledAt).
  private static final Map<String, String> FOLLOW_UP_FIELDS = new Map<String, String>{
    'Subject' => 'calc.followUpSubject',
    'Status' => 'calc.followUpStatus',
    'OwnerId' => 'calc.ownerId',
    'ActivityDate' => 'calc.followUpDate',
    'IsReminderSet' => 'calc.followUpReminderSet',
    'ReminderDateTime' => 'call.dispositionScheduledAt',
    'Description' => 'call.dispositionNote'
  };

  private static final Map<String, String> LOG_FIELDS = new Map<String, String>{
    'Call_Anchor_Call_Id__c' => 'call.id',
    'Call_Anchor_Call_Type__c' => 'call.callType',
    'Call_Anchor_Call_Started_At__c' => 'call.startedAt',
    'Call_Anchor_Duration_Seconds__c' => 'call.durationSeconds',
    'Call_Anchor_Agent_Name__c' => 'calc.agentName',
    'Call_Anchor_Agent_Mobile__c' => 'call.agentNumber',
    'Call_Anchor_Recording_Url__c' => 'call.recordingUrl',
    'Call_Anchor_Disposition__c' => 'disposition.fields.outcome',
    'Call_Anchor_Disposition_Note__c' => 'call.dispositionNote',
    'Call_Anchor_Callback_Scheduled_At__c' => 'call.dispositionScheduledAt',
    'OwnerId' => 'calc.ownerId'
  };

  private static final Integer RAW_PAYLOAD_MAX = 32000;

  @HttpPost
  global static void doPost() {
    try {
      Map<String, Object> values = readPayload();
      logCall(values);
    } catch (CallException e) {
      send(e.status, errorBody(e.code, e.getMessage()));
    } catch (DmlException e) {
      send(422, errorBody('SAVE_FAILED', e.getDmlMessage(0)));
    } catch (Exception e) {
      System.debug(
        LoggingLevel.ERROR,
        e.getMessage() + '\n' + e.getStackTraceString()
      );
      send(500, errorBody('UNEXPECTED_ERROR', e.getMessage()));
    }
  }

  private static Map<String, Object> readPayload() {
    Blob body = RestContext.request.requestBody;
    if (body == null || body.size() == 0) {
      throw fail(400, 'EMPTY_BODY', 'Request body is empty.');
    }

    Map<String, Object> root;
    Map<String, Object> call;
    Map<String, Object> disposition;
    Map<String, Object> fields;
    try {
      root = (Map<String, Object>) JSON.deserializeUntyped(body.toString());
      call = (Map<String, Object>) root.get('call');
      disposition = (Map<String, Object>) root.get('disposition');
      fields = (disposition == null)
        ? null
        : (Map<String, Object>) disposition.get('fields');
    } catch (Exception e) {
      throw fail(400, 'INVALID_JSON', 'Request body is not valid JSON.');
    }
    if (call == null) {
      throw fail(400, 'MISSING_CALL', '"call" is required.');
    }
    if (fields == null)
      fields = new Map<String, Object>();

    String phone = cleanPhone(text(call.get('calleePhone')));
    if (phone == null) {
      throw fail(
        400,
        'INVALID_PHONE',
        'call.calleePhone is missing or not a valid 10-digit number.'
      );
    }

    String callType = text(call.get('callType'));
    Datetime startedAt = toDatetime(call.get('startedAt'), 'call.startedAt');
    Datetime callbackAt = toDatetime(
      call.get('dispositionScheduledAt'),
      'call.dispositionScheduledAt'
    );

    String calleeName = text(call.get('calleeName'));
    calleeName = String.isBlank(calleeName) ? phone : calleeName.trim();

    String selectedAgent = text(fields.get('select-calling-agent'));
    if (String.isBlank(selectedAgent))
      selectedAgent = text(call.get('agentName'));

    root.put(
      'calc',
      new Map<String, Object>{
        'subject' => String.isBlank(callType)
          ? 'Call Log'
          : 'Call - ' + callType,
        'status' => 'Completed',
        'callSubtype' => CALL_SUBTYPE,
        'activityDate' => startedAt != null ? startedAt.date() : Date.today(),
        'phone' => phone,
        'calleeName' => calleeName,
        'projectName' => projectName(fields),
        'agentName' => String.isBlank(selectedAgent)
          ? null
          : selectedAgent.trim(),
        'ownerId' => ownerFor(text(call.get('agentNumber'))),
        'rawPayload' => body.toString().left(RAW_PAYLOAD_MAX),
        'followUpSubject' => 'Follow-up - ' + calleeName,
        'followUpStatus' => 'Not Started',
        'followUpDate' => callbackAt != null ? callbackAt.date() : null,
        'followUpReminderSet' => callbackAt != null
      }
    );
    return root;
  }

  private static void logCall(Map<String, Object> values) {
    Savepoint sp = Database.setSavepoint();
    try {
      List<String> log = new List<String>();
      String phone = (String) valueAt(values, 'calc.phone');
      String projectName = (String) valueAt(values, 'calc.projectName');
      log.add(
        projectName == null
          ? 'No project in disposition; matching on phone only'
          : 'Project: ' + projectName
      );

      Id recordId = findRecord(phone, projectName, log);
      if (recordId == null) {
        recordId = createLead(values, phone, projectName, log);
      }

      SObject callActivity = createActivity(recordId, ACTIVITY_FIELDS, values);
      log.add('Created call ' + callActivity.Id);

      SObject followUp = null;
      if (valueAt(values, 'calc.followUpDate') == null) {
        log.add('No callback scheduled; no follow-up task created');
      } else {
        followUp = createActivity(recordId, FOLLOW_UP_FIELDS, values);
        log.add('Created follow-up task ' + followUp.Id);
      }

      CallAnchor_Log__c callLog = (CallAnchor_Log__c) buildRecord(
        'CallAnchor_Log__c',
        LOG_FIELDS,
        values
      );
      callLog.Call_Task_Id__c = callActivity.Id;
      if (recordId.getSObjectType() == Opportunity__c.SObjectType) {
        callLog.Opportunity__c = recordId;
      } else {
        callLog.Lead__c = recordId;
      }
      insert as user callLog;
      log.add('Created CallAnchor Log ' + callLog.Id);

      // Task can't be a lookup parent, so the Tasks point to the log instead.
      List<Task> linkedTasks = new List<Task>{
        new Task(Id = callActivity.Id, CallAnchor_Log__c = callLog.Id)
      };
      if (followUp != null)
        linkedTasks.add(
          new Task(Id = followUp.Id, CallAnchor_Log__c = callLog.Id)
        );
      update as user linkedTasks;

      // Call Anchor attaches the recording File to the record returned as "id", so it lands on the log.
      sendSuccess(
        callLog.Id,
        log,
        new Map<String, Object>{
          'callActivityId' => callActivity.Id,
          'followUpTaskId' => (followUp == null) ? null : followUp.Id,
          'callLogId' => callLog.Id,
          'recordId' => recordId
        }
      );
    } catch (Exception e) {
      Database.rollback(sp);
      throw e;
    }
  }

  // Opportunity first, then Lead; both on phone + project.
  @TestVisible
  private static Id findRecord(
    String phone,
    String projectName,
    List<String> log
  ) {
    List<SObject> opps = findByPhone(
      'Opportunity__c',
      'Opportunity_Stage__c',
      OPP_PHONE_FIELDS,
      phone,
      projectName == null ? null : 'Project__r.Name = :projectName',
      projectName
    );
    Boolean closedOppSkipped = false;
    for (SObject opp : opps) {
      if (
        CLOSED_OPP_STAGES.contains((String) opp.get('Opportunity_Stage__c'))
      ) {
        closedOppSkipped = true;
        continue;
      }
      log.add('Matched Opportunity__c ' + opp.Id);
      return opp.Id;
    }
    if (closedOppSkipped) {
      log.add('Matching Opportunity is closed/cancelled; checking Lead');
    }

    List<SObject> leads = findByPhone(
      'Lead__c',
      'Lead_Status__c',
      LEAD_PHONE_FIELDS,
      phone,
      projectName == null ? null : 'Project_Name__r.Name = :projectName',
      projectName
    );
    Boolean closedLeadSkipped = false;
    for (SObject lead : leads) {
      if ((String) lead.get('Lead_Status__c') == CLOSED_LEAD_STATUS) {
        closedLeadSkipped = true;
        continue;
      }
      log.add('Matched Lead__c ' + lead.Id);
      return lead.Id;
    }
    if (closedLeadSkipped) {
      log.add('Matching Lead is Closed/Lost; creating a new Lead');
    }
    return null;
  }

  private static List<SObject> findByPhone(
    String objectName,
    String statusField,
    List<String> phoneFields,
    String phone,
    String filter,
    String projectName
  ) {
    List<String> conditions = new List<String>();
    for (String field : phoneFields) {
      conditions.add(field + ' LIKE :phoneLike');
    }
    String whereClause = '(' + String.join(conditions, ' OR ') + ')';
    if (String.isNotBlank(filter)) {
      whereClause += ' AND ' + filter;
    }
    String query =
      'SELECT Id, ' +
      statusField +
      ' FROM ' +
      objectName +
      ' WHERE ' +
      whereClause +
      ' ORDER BY LastModifiedDate DESC LIMIT 50';

    Map<String, Object> binds = new Map<String, Object>{
      'phoneLike' => '%' +
      phone +
      '%'
    };
    if (String.isNotBlank(filter))
      binds.put('projectName', projectName);
    return Database.queryWithBinds(query, binds, AccessLevel.USER_MODE);
  }

  private static Id createLead(
    Map<String, Object> values,
    String phone,
    String projectName,
    List<String> log
  ) {
    Id projectId = findProjectId(projectName);
    if (projectName != null && projectId == null) {
      log.add(
        'No Project__c named "' + projectName + '"; new Lead has no project'
      );
    }

    Lead__c lead = new Lead__c(
      Name = ((String) valueAt(values, 'calc.calleeName')).left(80),
      Mobile_Number__c = phone,
      Phone_Country_Code__c = NEW_LEAD_COUNTRY,
      Lead_Source__c = NEW_LEAD_SOURCE,
      Project_Name__c = projectId,
      // The org's validation rules require Open with a project and New without one.
      Lead_Status__c = projectId == null ? 'New' : 'Open',
      OwnerId = (Id) valueAt(values, 'calc.ownerId')
    );
    Database.SaveResult result = Database.insert(
      lead,
      false,
      AccessLevel.USER_MODE
    );
    if (result.isSuccess()) {
      log.add('Created Lead__c ' + lead.Id);
      return lead.Id;
    }

    String message = result.getErrors()[0].getMessage();
    // Lead_Duplication_Check's messages all say "Duplicate ..." or "... already exists ...".
    Boolean duplicateError =
      message.containsIgnoreCase('duplicate') ||
      message.containsIgnoreCase('already exist');
    Id duplicateId = duplicateError ? findDuplicate(phone, projectName) : null;
    if (duplicateId == null) {
      throw fail(422, 'SAVE_FAILED', message);
    }
    log.add(
      'New Lead rejected by duplicate check ("' +
        message +
        '"); logged on ' +
        duplicateId.getSObjectType() +
        ' ' +
        duplicateId
    );
    return duplicateId;
  }

  // The record Lead_Duplication_Check objected to: an open Lead, then an open Opportunity, with the
  // same phone (same project preferred), then any Opportunity with the same phone and project.
  @TestVisible
  private static Id findDuplicate(String phone, String projectName) {
    List<Lead__c> leads = new List<Lead__c>();
    for (
      SObject record : findByPhone(
        'Lead__c',
        'Lead_Status__c, Project_Name__r.Name',
        LEAD_PHONE_FIELDS,
        phone,
        null,
        null
      )
    ) {
      if (
        !INACTIVE_LEAD_STATUSES.contains((String) record.get('Lead_Status__c'))
      )
        leads.add((Lead__c) record);
    }
    for (Lead__c lead : leads) {
      if (
        projectName != null &&
        projectName.equalsIgnoreCase(lead.Project_Name__r?.Name)
      )
        return lead.Id;
    }

    List<Opportunity__c> opps = new List<Opportunity__c>();
    List<Opportunity__c> allOpps = (List<Opportunity__c>) findByPhone(
      'Opportunity__c',
      'Opportunity_Stage__c, Project__r.Name',
      OPP_PHONE_FIELDS,
      phone,
      null,
      null
    );
    for (Opportunity__c opp : allOpps) {
      if (!INACTIVE_OPP_STAGES.contains(opp.Opportunity_Stage__c))
        opps.add(opp);
    }
    for (Opportunity__c opp : opps) {
      if (
        projectName != null &&
        projectName.equalsIgnoreCase(opp.Project__r?.Name)
      )
        return opp.Id;
    }
    if (!leads.isEmpty())
      return leads[0].Id;
    if (!opps.isEmpty())
      return opps[0].Id;
    for (Opportunity__c opp : allOpps) {
      if (
        projectName != null &&
        projectName.equalsIgnoreCase(opp.Project__r?.Name)
      )
        return opp.Id;
    }
    return null;
  }

  // Two projects can share a name (e.g. "Aranya"); the oldest one is the one records use.
  private static Id findProjectId(String projectName) {
    if (projectName == null)
      return null;
    List<Project__c> projects = [
      SELECT Id
      FROM Project__c
      WHERE Name = :projectName
      WITH USER_MODE
      ORDER BY CreatedDate ASC
      LIMIT 1
    ];
    return projects.isEmpty() ? null : projects[0].Id;
  }

  // Disposition values arrive slug-style ("kutumb-woods"); Project names use spaces. SOQL "=" is
  // case-insensitive, so only the hyphens need undoing — unless the name itself has a hyphen.
  @TestVisible
  private static String projectName(Map<String, Object> fields) {
    String raw = null;
    for (String key : PROJECT_KEYS) {
      raw = text(fields.get(key));
      if (String.isNotBlank(raw))
        break;
    }
    if (String.isBlank(raw))
      return null;
    raw = raw.trim();

    List<Project__c> exact = [
      SELECT Name
      FROM Project__c
      WHERE Name = :raw
      WITH USER_MODE
      LIMIT 1
    ];
    if (!exact.isEmpty())
      return exact[0].Name;
    String spaced = raw.replace('-', ' ').replace('_', ' ').normalizeSpace();
    List<Project__c> loose = [
      SELECT Name
      FROM Project__c
      WHERE Name = :spaced
      WITH USER_MODE
      LIMIT 1
    ];
    return loose.isEmpty() ? spaced : loose[0].Name;
  }

  // The agent's User, matched on mobile/phone (stored as "9876543210" or "+91 9876543210").
  @TestVisible
  private static Id ownerFor(String agentNumber) {
    String agentPhone = cleanPhone(agentNumber);
    if (agentPhone != null) {
      String phoneLike = '%' + agentPhone;
      List<User> users = [
        SELECT Id
        FROM User
        WHERE
          IsActive = TRUE
          AND UserType = 'Standard'
          AND (MobilePhone LIKE :phoneLike
          OR Phone LIKE :phoneLike)
        ORDER BY LastLoginDate DESC NULLS LAST
        LIMIT 1
      ];
      if (!users.isEmpty())
        return users[0].Id;
    }
    List<User> fallback = [
      SELECT Id
      FROM User
      WHERE Id = :FALLBACK_OWNER_ID AND IsActive = TRUE
    ];
    return fallback.isEmpty() ? UserInfo.getUserId() : fallback[0].Id;
  }

  private static SObject createActivity(
    Id recordId,
    Map<String, String> fieldMap,
    Map<String, Object> values
  ) {
    SObject activity = buildRecord('Task', fieldMap, values);
    activity.put('WhatId', recordId);
    insert as user activity;
    return activity;
  }

  public static String cleanPhone(String phone) {
    if (String.isBlank(phone)) {
      return null;
    }
    String digits = phone.replaceAll('[^0-9]', '');

    if (digits.length() < 10 || digits.length() > 14) {
      return null;
    }
    return digits.right(10);
  }

  public static Object valueAt(Map<String, Object> data, String path) {
    Object current = data;
    for (String key : path.split('\\.')) {
      if (!(current instanceof Map<String, Object>)) {
        return null;
      }
      current = ((Map<String, Object>) current).get(key);
    }
    return current;
  }

  private static SObject buildRecord(
    String objectName,
    Map<String, String> fieldMap,
    Map<String, Object> values
  ) {
    Schema.SObjectType objectType = Schema.getGlobalDescribe().get(objectName);
    Map<String, Schema.SObjectField> objectFields = objectType.getDescribe()
      .fields.getMap();
    SObject record = objectType.newSObject();

    for (String field : fieldMap.keySet()) {
      Object value = valueAt(values, fieldMap.get(field));
      if (value == null || String.isBlank(String.valueOf(value))) {
        continue;
      }
      if (!objectFields.containsKey(field)) {
        throw fail(
          500,
          'CONFIG_ERROR',
          objectName + '.' + field + ' does not exist.'
        );
      }
      Schema.DescribeFieldResult describe = objectFields.get(field)
        .getDescribe();
      Object converted = convert(
        value,
        describe.getType(),
        fieldMap.get(field)
      );
      if (converted instanceof String && describe.getLength() > 0) {
        converted = ((String) converted).left(describe.getLength());
      }
      record.put(field, converted);
    }
    return record;
  }

  private static Object convert(
    Object value,
    Schema.DisplayType fieldType,
    String key
  ) {
    String textValue = String.valueOf(value).trim();
    Object result = textValue;
    try {
      switch on fieldType {
        when DATE {
          result = (value instanceof Date)
            ? value
            : toDatetime(textValue, key).date();
        }
        when DATETIME {
          result = toDatetime(textValue, key);
        }
        when INTEGER {
          result = Decimal.valueOf(textValue).intValue();
        }
        when DOUBLE, CURRENCY, PERCENT {
          result = Decimal.valueOf(textValue);
        }
        when BOOLEAN {
          result = Boolean.valueOf(textValue);
        }
        when REFERENCE, ID {
          result = value;
        }
      }
    } catch (CallException e) {
      throw e;
    } catch (Exception e) {
      throw fail(
        400,
        'INVALID_VALUE',
        '"' + textValue + '" (' + key + ') is not a valid ' + fieldType + '.'
      );
    }
    return result;
  }

  public class CallException extends Exception {
    public Integer status;
    public String code;
  }

  private static CallException fail(
    Integer status,
    String code,
    String message
  ) {
    CallException e = new CallException(message);
    e.status = status;
    e.code = code;
    return e;
  }

  private static Map<String, Object> errorBody(String code, String message) {
    return new Map<String, Object>{
      'success' => false,
      'error' => new Map<String, Object>{ 'code' => code, 'message' => message }
    };
  }

  // JSON.serialize does not keep Map key order, so the success body is written key by key.
  private static final List<String> RECORD_KEY_ORDER = new List<String>{
    'callActivityId',
    'followUpTaskId',
    'callLogId',
    'recordId'
  };

  private static void sendSuccess(
    Id id,
    List<String> log,
    Map<String, Object> records
  ) {
    JSONGenerator gen = JSON.createGenerator(false);
    gen.writeStartObject();
    gen.writeObjectField('id', id);
    gen.writeObjectField('log', log);
    gen.writeFieldName('records');
    gen.writeStartObject();
    for (String key : RECORD_KEY_ORDER) {
      Object value = records.get(key);
      if (value == null) {
        gen.writeNullField(key);
      } else {
        gen.writeObjectField(key, value);
      }
    }
    gen.writeEndObject();
    gen.writeBooleanField('success', true);
    gen.writeEndObject();
    writeResponse(201, gen.getAsString());
  }

  private static void send(Integer status, Map<String, Object> body) {
    writeResponse(status, JSON.serialize(body));
  }

  private static void writeResponse(Integer status, String json) {
    RestResponse res = RestContext.response;
    res.statusCode = status;
    res.addHeader('Content-Type', 'application/json');
    res.responseBody = Blob.valueOf(json);
  }

  private static String text(Object value) {
    return value == null ? null : String.valueOf(value);
  }

  private static Datetime toDatetime(Object value, String fieldName) {
    if (value == null || String.isBlank(String.valueOf(value))) {
      return null;
    }
    try {
      return (Datetime) JSON.deserialize('"' + value + '"', Datetime.class);
    } catch (Exception e) {
      throw fail(
        400,
        'INVALID_DATE',
        fieldName + ' must be an ISO-8601 date/time.'
      );
    }
  }
}
