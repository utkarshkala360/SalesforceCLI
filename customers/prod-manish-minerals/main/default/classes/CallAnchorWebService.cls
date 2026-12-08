/**
 * Manish Minerals & Chemicals - Call Anchor Rest Class.
 */
@RestResource(urlMapping='/CallAnchorWebhook/*')
global with sharing class CallAnchorWebService {
  private static final String NEW_ENQUIRY_RECORD_TYPE = 'New_Customer';
  private static final Integer CANDIDATE_LIMIT = 500;
  private static final String FOLLOW_UP_SUFFIX = '-followup';
  private static final String OPEN_STATUS = 'Open';
  // Account (Company) fields searched for the callee phone.
  private static final List<String> COMPANY_PHONE_FIELDS = new List<String>{
    'Phone',
    'Phone_2__c',
    'Mobile__c',
    'Mobile_Whatsapp__c'
  };
  // Contact fields searched for the callee phone: every Phone-type field except Fax.
  // A match relates the call to the Contact's Company.
  private static final List<String> CONTACT_PHONE_FIELDS = new List<String>{
    'MobilePhone',
    'Phone',
    'HomePhone',
    'OtherPhone',
    'AssistantPhone',
    'Whatsapp_Mobile__c'
  };
  // Enquiry__c fields searched for the callee phone. IM_Mobile__c is the IndiaMART
  // lead's mobile, often the only number on IndiaMART Enquiries. The Company_* and
  // Contact_* fields are formulas copying the related Company/Contact numbers.
  // Team_Member_Mobile__c is the agent's number, so it is not searched.
  private static final List<String> ENQUIRY_PHONE_FIELDS = new List<String>{
    'Phone__c',
    'Mobile__c',
    'Phone_2__c',
    'Whatsapp_Mobile__c',
    'IM_Mobile__c',
    'Company_Phone__c',
    'Contact_Phone__c',
    'Company_Mobile_Whatsapp__c',
    'Contact_Whatsapp_Mobile__c',
    'Company_Mobile__c',
    'Contact_Mobile__c'
  };
  // Call Anchor callType (lower case) -> label stored in Call_Anchor_Call_Type__c and
  // used in the Subject. Missed and Rejected calls are logged too, as asked by the business.
  private static final Map<String, String> CALL_TYPE_LABELS = new Map<String, String>{
    'incoming' => 'Incoming',
    'outgoing' => 'Outgoing',
    'missed' => 'Missed',
    'rejected' => 'Rejected'
  };
  // Call Anchor callType -> Task.CallType. A missed call was dialled by the customer;
  // a rejected call was dialled by the agent and declined by the customer.
  private static final Map<String, String> TASK_CALL_TYPES = new Map<String, String>{
    'incoming' => 'Inbound',
    'outgoing' => 'Outbound',
    'missed' => 'Inbound',
    'rejected' => 'Outbound'
  };
  // Agent mobile (normalized: country code + number, digits only) -> Team_Member__c
  // on the Enquiry and the Task.
  // Agents not listed here leave Team_Member__c blank.
  private static final Map<String, String> TEAM_MEMBER_BY_AGENT_MOBILE = new Map<String, String>{
    '918291936833' => 'Vaishnavi Prabhu',
    '918657490344' => 'Megha Haria',
    '919319300765' => 'Pooja Chavan', // earlier number, kept for older calls
    '918657471239' => 'Pooja Chavan',
    '919664980208' => 'Sweta Nevatia'
  };
  // Agent mobile (normalized) -> Username of the user who owns the new Enquiry, call Task
  // and follow-up Task created for that agent's calls. Applied on create only, so a
  // record reassigned by hand is never taken back by a retry. For unlisted agents, or a
  // missing or inactive user, Tasks fall back to taskOwnerFor (the related record's owner)
  // and new Enquiries stay with the integration user.
  // Manish Nevatia, Vaishali and Jayesh map to md@indiammc.com, not to their own user
  // (accounts@indiammc.com), which has an Identity licence and cannot own records.
  @TestVisible
  private static final Map<String, String> OWNER_USERNAME_BY_AGENT_MOBILE = new Map<String, String>{
    '918291936833' => 'sales@indiammc.com', // Vaishnavi Prabhu
    '918657490344' => 'sales@indiammc.com', // Megha
    '918657471239' => 'sales@indiammc.com', // Pooja Chavan
    '919664980208' => 'md@indiammc.com', // Sweta Nevatia
    '919821145689' => 'md@indiammc.com', // Manish Nevatia
    '918291195744' => 'md@indiammc.com', // Vaishali
    '918291276744' => 'md@indiammc.com' // Jayesh
  };
  private static Map<String, Id> ownerIdByUsername = new Map<String, Id>();

  private class RequestException extends Exception {
  }
  private class MatchConflictException extends Exception {
  }
  private class ConfigurationException extends Exception {
  }

  private class CallData {
    public String id;
    public String callType;
    public String agentName;
    public String agentNumber;
    public Datetime startedAt;
    public String calleeName;
    public String calleePhone;
    public String recordingUrl;
    public String dispositionNote;
    public Integer durationSeconds;
    public String dispositionLabel;
    public Datetime dispositionScheduledAt;
  }

  // Fixed response contract: every field is always present (null when not applicable),
  // so Call Anchor can parse success and error responses with one schema.
  @TestVisible
  private class WebhookResponse {
    public Boolean success; // true for 2xx, false otherwise
    public Integer statusCode; // mirrors the HTTP status code
    public String code; // TASK_CREATED | TASK_UPDATED | EVENT_IGNORED | error code
    public String action; // created | updated | ignored | failed
    public String message; // human readable summary
    public Boolean retryable; // true when the same request may succeed if resent later
    public String event; // event name received in the payload
    public String callId; // call.id received in the payload
    public Id taskId; // Task created/updated
    public Id followUpTaskId; // open follow-up Task created/updated for Call_Anchor_Callback_Scheduled_At__c
    public Id relatedRecordId; // Account or Enquiry__c the Task is related to
    public String relatedObject; // Account | Enquiry__c
    public Boolean createdEnquiry; // true when a new Enquiry__c was created for the caller
    public List<String> warnings = new List<String>();
    public String requestId; // Salesforce request id, for log correlation
    public String processedAt; // ISO-8601 UTC timestamp
  }

  @HttpPost
  global static void receiveCall() {
    Savepoint checkpoint;
    WebhookResponse result = new WebhookResponse();
    List<String> warnings = result.warnings;
    try {
      if (
        RestContext.request == null ||
        RestContext.request.requestBody == null
      ) {
        throw new RequestException('A JSON request body is required.');
      }
      Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
        RestContext.request.requestBody.toString()
      );
      if (body == null)
        throw new RequestException('The JSON body must be an object.');
      String eventName = stringValue(body.get('event'));
      result.event = eventName;
      if (String.isBlank(eventName))
        throw new RequestException('event is required.');
      // if (eventName != 'recording.ready') {
      //   result.code = 'EVENT_IGNORED';
      //   result.action = 'ignored';
      //   result.message =
      //     'Event "' +
      //     eventName +
      //     '" is not processed; only recording.ready is handled.';
      //   respond(200, result);
      //   return;
      // }
      if (!(body.get('call') instanceof Map<String, Object>)) {
        throw new RequestException('call must be a JSON object.');
      }
      CallData callData = (CallData) JSON.deserialize(
        JSON.serialize(body.get('call')),
        CallData.class
      );
      if (callData != null)
        result.callId = callData.id;
      validateCall(callData);
      Map<String, Object> dispositionFields = new Map<String, Object>();
      if (body.get('disposition') != null) {
        Map<String, Object> disposition = (Map<String, Object>) body.get(
          'disposition'
        );
        if (disposition.get('fields') != null) {
          dispositionFields = (Map<String, Object>) disposition.get('fields');
        }
      }
      String outcome = firstNonblank(
        stringValue(dispositionFields.get('outcome')),
        callData.dispositionLabel
      );
      String note = firstNonblank(
        stringValue(dispositionFields.get('note')),
        callData.dispositionNote
      );
      String dispositionLabel = firstNonblank(
        callData.dispositionLabel,
        outcome
      );

      // Bind values, never concatenate payload data into a query.
      List<SObject> existingTasks = Database.queryWithBinds(
        'SELECT Id, WhatId, Call_Anchor_Callee_Phone__c FROM Task ' +
        'WHERE Call_Anchor_Call_Id__c = :callId LIMIT 2 FOR UPDATE',
        new Map<String, Object>{ 'callId' => callData.id },
        AccessLevel.USER_MODE
      );
      if (existingTasks.size() > 1) {
        throw new MatchConflictException(
          'Multiple Tasks already have this Call_Anchor_Call_Id__c. Resolve duplicates first.'
        );
      }
      Boolean isNewTask = existingTasks.isEmpty();
      Id parentId;
      Boolean createdEnquiry = false;
      Task activity;

      // Roll back both records if later field mapping or DML fails.
      checkpoint = Database.setSavepoint();
      if (isNewTask) {
        parentId = matchCompany(callData.calleePhone, warnings);
        if (parentId == null)
          parentId = matchEnquiry(callData.calleePhone, warnings);
        if (parentId == null) {
          parentId = createEnquiry(
            callData.calleePhone,
            callData.calleeName,
            callData.agentNumber,
            warnings
          );
          createdEnquiry = true;
        }
        activity = new Task(
          WhatId = parentId,
          OwnerId = taskOwnerFor(parentId, callData.agentNumber, warnings)
        );
        List<TaskStatus> closedStatuses = [
          SELECT ApiName
          FROM TaskStatus
          WHERE IsClosed = TRUE
          ORDER BY SortOrder
          LIMIT 1
        ];
        if (closedStatuses.isEmpty()) {
          throw new ConfigurationException(
            'Configure at least one closed Task status.'
          );
        }
        activity.Status = closedStatuses[0].ApiName;
        activity.TaskSubtype = 'Call';
        // Do not set WhoId: this activity belongs to the Company/Enquiry.
      } else {
        SObject previous = existingTasks[0];
        String previousPhone = stringValue(
          previous.get('Call_Anchor_Callee_Phone__c')
        );
        if (
          !String.isBlank(previousPhone) &&
          normalizePhone(previousPhone) != normalizePhone(callData.calleePhone)
        ) {
          throw new MatchConflictException(
            'This call ID is already associated with a different customer phone.'
          );
        }
        parentId = (Id) previous.get('WhatId');
        if (
          parentId == null ||
          (parentId.getSObjectType().getDescribe().getName() != 'Account' &&
          parentId.getSObjectType().getDescribe().getName() != 'Enquiry__c')
        ) {
          throw new MatchConflictException(
            'The existing Task must be related to an Account or Enquiry__c.'
          );
        }
        activity = new Task(Id = (Id) previous.get('Id'));
      }

      String callTypeKey = callData.callType.trim().toLowerCase();
      String callType = CALL_TYPE_LABELS.get(callTypeKey);
      String taskCallType = TASK_CALL_TYPES.get(callTypeKey);
      String direction = taskCallType == 'Inbound' ? 'Incoming' : 'Outgoing';
      String customer = firstNonblank(
        callData.calleeName,
        callData.calleePhone
      );
      activity.Subject = clip(
        callType + ' call - ' + customer,
        Task.Subject.getDescribe().getLength()
      );
      activity.ActivityDate = callData.startedAt.dateGmt();
      activity.CallType = taskCallType;
      if (callData.durationSeconds != null) {
        activity.CallDurationInSeconds = callData.durationSeconds;
      }

      putValue(activity, 'Call_Anchor_Call_Id__c', callData.id, true, warnings);
      putValue(
        activity,
        'Call_Anchor_Agent_Name__c',
        callData.agentName,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Agent_Mobile__c',
        callData.agentNumber,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Callee_Name__c',
        callData.calleeName,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Callee_Phone__c',
        callData.calleePhone,
        true,
        warnings
      );
      putValue(activity, 'Call_Anchor_Call_Type__c', callType, true, warnings);
      putValue(
        activity,
        'Call_Anchor_Call_Started_At__c',
        callData.startedAt,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Duration_Seconds__c',
        callData.durationSeconds,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Recording_Url__c',
        callData.recordingUrl,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Recording_Link__c',
        callData.recordingUrl,
        false,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Disposition__c',
        dispositionLabel,
        true,
        warnings
      );
      putValue(activity, 'Call_Anchor_Outcome__c', outcome, true, warnings);
      putValue(
        activity,
        'Call_Anchor_Disposition_Note__c',
        note,
        true,
        warnings
      );
      putValue(
        activity,
        'Call_Anchor_Callback_Scheduled_At__c',
        callData.dispositionScheduledAt,
        true,
        warnings
      );
      putTeamMember(activity, teamMemberFor(callData.agentNumber), warnings);
      setRelatedType(activity, parentId, warnings);
      activity.Description = clip(
        callSummary(callData, callType, direction, customer, outcome, note),
        Task.Description.getDescribe().getLength()
      );

      if (isNewTask) {
        insert as user activity;
      } else {
        update as user activity;
      }
      Task followUp = upsertFollowUp(
        callData,
        parentId,
        callType,
        customer,
        dispositionLabel,
        outcome,
        note,
        warnings
      );
      String relatedObject = parentId.getSObjectType().getDescribe().getName();
      result.code = isNewTask ? 'TASK_CREATED' : 'TASK_UPDATED';
      result.action = isNewTask ? 'created' : 'updated';
      result.taskId = activity.Id;
      result.followUpTaskId = followUp == null ? null : followUp.Id;
      result.relatedRecordId = parentId;
      result.relatedObject = relatedObject;
      result.createdEnquiry = createdEnquiry;
      result.message =
        (isNewTask ? 'Call Task created' : 'Call Task updated') +
        ' and related to ' +
        (createdEnquiry ? 'a new ' : 'existing ') +
        relatedObject +
        '.' +
        (followUp == null
          ? ''
          : ' Follow-up Task scheduled for ' +
            readable(callData.dispositionScheduledAt) +
            '.');
      respond(isNewTask ? 201 : 200, result);
    } catch (MatchConflictException e) {
      fail(checkpoint, result, 409, 'MATCH_CONFLICT', e.getMessage(), false);
    } catch (RequestException e) {
      fail(checkpoint, result, 400, 'INVALID_REQUEST', e.getMessage(), false);
    } catch (ConfigurationException e) {
      fail(
        checkpoint,
        result,
        400,
        'CONFIGURATION_ERROR',
        e.getMessage(),
        false
      );
    } catch (System.JSONException e) {
      fail(
        checkpoint,
        result,
        400,
        'INVALID_JSON',
        'Check JSON structure, ISO-8601 timestamps and integer durationSeconds.',
        false
      );
    } catch (System.TypeException e) {
      fail(
        checkpoint,
        result,
        400,
        'INVALID_TYPE',
        'Check call/disposition objects and the mapped Salesforce field types.',
        false
      );
    } catch (DmlException e) {
      Boolean locked =
        e.getNumDml() > 0 &&
        e.getDmlStatusCode(0) == 'UNABLE_TO_LOCK_ROW';
      fail(
        checkpoint,
        result,
        locked ? 503 : 400,
        locked ? 'RETRY_LATER' : 'DML_ERROR',
        e.getNumDml() > 0 ? e.getDmlMessage(0) : e.getMessage(),
        locked
      );
    } catch (QueryException e) {
      fail(
        checkpoint,
        result,
        503,
        'QUERY_ERROR',
        'Query failed. Check field names, read permissions and record locks. ' +
        e.getMessage(),
        true
      );
    } catch (Exception e) {
      fail(
        checkpoint,
        result,
        500,
        'INTERNAL_ERROR',
        'Webhook processing failed: ' + e.getMessage(),
        true
      );
    }
  }

  private static void validateCall(CallData c) {
    if (
      c == null ||
      String.isBlank(c.id) ||
      String.isBlank(c.calleePhone) ||
      c.startedAt == null ||
      String.isBlank(c.agentName) ||
      String.isBlank(c.agentNumber)
    ) {
      throw new RequestException(
        'call.id, calleePhone, startedAt, agentName and agentNumber are required.'
      );
    }
    if (
      String.isBlank(c.callType) ||
      !CALL_TYPE_LABELS.containsKey(c.callType.trim().toLowerCase())
    ) {
      throw new RequestException(
        'call.callType must be Incoming, Outgoing, Missed or Rejected.'
      );
    }
    normalizePhone(c.calleePhone);
    normalizePhone(c.agentNumber);
    if (c.durationSeconds != null && c.durationSeconds < 0) {
      throw new RequestException('durationSeconds cannot be negative.');
    }
  }

  private static Id matchCompany(String phone, List<String> warnings) {
    // Companies whose own phone fields match outrank Companies matched only via a Contact.
    Set<Id> direct = new Set<Id>();
    Set<Id> viaContact = new Set<Id>();
    for (
      SObject row : phoneCandidates(
        'Account',
        COMPANY_PHONE_FIELDS,
        phone,
        false
      )
    ) {
      for (String field : COMPANY_PHONE_FIELDS) {
        if (samePhone(row.get(field), phone)) {
          direct.add((Id) row.get('Id'));
          break;
        }
      }
    }
    for (
      SObject row : phoneCandidates(
        'Contact',
        CONTACT_PHONE_FIELDS,
        phone,
        true
      )
    ) {
      Boolean matched = false;
      for (String field : CONTACT_PHONE_FIELDS) {
        if (samePhone(row.get(field), phone)) {
          matched = true;
          break;
        }
      }
      if (!matched)
        continue;
      if (row.get('AccountId') != null) {
        viaContact.add((Id) row.get('AccountId'));
      } else {
        warnings.add(
          'A matching Contact has no Account; Enquiry matching was used instead.'
        );
      }
    }
    Set<Id> preferred = direct.isEmpty() ? viaContact : direct;
    if (preferred.isEmpty())
      return null;
    // Several matches: use the most recently modified Company and report the rest.
    List<SObject> accessible = Database.queryWithBinds(
      'SELECT Id FROM Account WHERE Id IN :ids ORDER BY LastModifiedDate DESC, Id DESC',
      new Map<String, Object>{ 'ids' => preferred },
      AccessLevel.USER_MODE
    );
    if (accessible.isEmpty()) {
      throw new ConfigurationException(
        'The integration user cannot access the matched Contact\'s Company.'
      );
    }
    Id accountId = (Id) accessible[0].get('Id');
    Set<Id> others = new Set<Id>(direct);
    others.addAll(viaContact);
    others.remove(accountId);
    if (!others.isEmpty()) {
      List<Id> otherIds = new List<Id>(others);
      warnings.add(
        'Customer phone matches more than one Company; related to ' +
          accountId +
          '. Other matches: ' +
          String.join(otherIds, ', ') +
          '. Resolve the company/contact phone duplicates.'
      );
    }
    return accountId;
  }

  private static Id matchEnquiry(String phone, List<String> warnings) {
    Set<Id> enquiries = new Set<Id>();
    for (
      SObject row : phoneCandidates(
        'Enquiry__c',
        ENQUIRY_PHONE_FIELDS,
        phone,
        false
      )
    ) {
      for (String field : ENQUIRY_PHONE_FIELDS) {
        if (samePhone(row.get(field), phone)) {
          enquiries.add((Id) row.get('Id'));
          break;
        }
      }
    }
    if (enquiries.size() <= 1)
      return enquiries.isEmpty() ? null : new List<Id>(enquiries)[0];
    // Several Enquiries share the phone: use the latest one (most recently created).
    List<SObject> latest = Database.queryWithBinds(
      'SELECT Id FROM Enquiry__c WHERE Id IN :ids ORDER BY CreatedDate DESC, Id DESC',
      new Map<String, Object>{ 'ids' => enquiries },
      AccessLevel.USER_MODE
    );
    Id enquiryId = (Id) latest[0].get('Id');
    warnings.add(
      'Customer phone matches ' +
        enquiries.size() +
        ' Enquiries; related to the latest one, ' +
        enquiryId +
        '.'
    );
    return enquiryId;
  }

  private static List<SObject> phoneCandidates(
    String objectName,
    String fieldName,
    String phone,
    Boolean includeAccount
  ) {
    return phoneCandidates(
      objectName,
      new List<String>{ fieldName },
      phone,
      includeAccount
    );
  }

  // One query across all phone fields: a row is a candidate when any field looks like the phone.
  private static List<SObject> phoneCandidates(
    String objectName,
    List<String> fieldNames,
    String phone,
    Boolean includeAccount
  ) {
    String normalized = normalizePhone(phone);
    String searchDigits = normalized.length() == 12 &&
      normalized.startsWith('91')
      ? normalized.substring(2)
      : normalized;
    String pattern = '%';
    for (Integer i = 0; i < searchDigits.length(); i++) {
      pattern += searchDigits.substring(i, i + 1) + '%';
    }
    // Names are internal constants. Bounded candidate query tolerates punctuation;
    // full normalized equality below is required before a record can be matched.
    List<SObject> rows = Database.queryWithBinds(
      'SELECT Id, ' +
        String.join(fieldNames, ', ') +
        (includeAccount ? ', AccountId' : '') +
        ' FROM ' +
        objectName +
        ' WHERE ' +
        String.join(fieldNames, ' LIKE :pattern OR ') +
        ' LIKE :pattern LIMIT 501',
      new Map<String, Object>{ 'pattern' => pattern },
      AccessLevel.USER_MODE
    );
    if (rows.size() > CANDIDATE_LIMIT) {
      throw new MatchConflictException(
        'Phone search exceeds 500 candidates on ' +
          objectName +
          '. Configure normalized phone fields before retrying.'
      );
    }
    return rows;
  }

  private static Id createEnquiry(
    String phone,
    String calleeName,
    String agentNumber,
    List<String> warnings
  ) {
    Schema.SObjectType objectType = Schema.getGlobalDescribe()
      .get('Enquiry__c');
    if (objectType == null)
      throw new ConfigurationException('Enquiry__c does not exist.');
    Schema.RecordTypeInfo recordType = objectType.getDescribe()
      .getRecordTypeInfosByDeveloperName()
      .get(NEW_ENQUIRY_RECORD_TYPE);
    if (
      recordType == null ||
      !recordType.isActive() ||
      !recordType.isAvailable()
    ) {
      throw new ConfigurationException(
        'New_Customer Enquiry record type must be active and available to the integration user.'
      );
    }
    SObject enquiry = objectType.newSObject();
    enquiry.put('RecordTypeId', recordType.getRecordTypeId());
    putValue(enquiry, 'Phone__c', phone, true, warnings);
    // Same number in IndiaMART's format, so users searching IM Mobile find call-created Enquiries too.
    putValue(enquiry, 'IM_Mobile__c', imMobileFormat(phone), false, warnings);
    putValue(enquiry, 'First_Name__c', calleeName, true, warnings);
    putTeamMember(enquiry, teamMemberFor(agentNumber), warnings);
    Id agentOwner = agentOwnerFor(agentNumber, warnings);
    if (agentOwner != null)
      enquiry.put('OwnerId', agentOwner);
    insert as user enquiry;
    return (Id) enquiry.get('Id');
  }

  private static void putTeamMember(
    SObject record,
    String teamMember,
    List<String> warnings
  ) {
    if (String.isBlank(teamMember))
      return;
    try {
      putValue(record, 'Team_Member__c', teamMember, true, warnings);
    } catch (ConfigurationException e) {
      // e.g. the agent's name is not a value of a restricted picklist: keep the call, flag it.
      warnings.add(
        record.getSObjectType().getDescribe().getName() +
          '.Team_Member__c could not be set to "' +
          teamMember +
          '" (' +
          e.getMessage() +
          '); it was left blank.'
      );
    }
  }

  // Creates or updates the open follow-up Task due at Call_Anchor_Callback_Scheduled_At__c. Keyed by
  // Call_Anchor_Call_Id__c = <callId>-followup so webhook retries never create duplicates.
  private static Task upsertFollowUp(
    CallData callData,
    Id parentId,
    String callType,
    String customer,
    String dispositionLabel,
    String outcome,
    String note,
    List<String> warnings
  ) {
    Datetime scheduledAt = callData.dispositionScheduledAt;
    if (scheduledAt == null)
      return null;
    String followUpCallId = callData.id + FOLLOW_UP_SUFFIX;
    List<SObject> existing = Database.queryWithBinds(
      'SELECT Id, IsClosed FROM Task ' +
      'WHERE Call_Anchor_Call_Id__c = :followUpCallId LIMIT 2 FOR UPDATE',
      new Map<String, Object>{ 'followUpCallId' => followUpCallId },
      AccessLevel.USER_MODE
    );
    if (existing.size() > 1) {
      throw new MatchConflictException(
        'Multiple follow-up Tasks already have Call_Anchor_Call_Id__c ' +
          followUpCallId +
          '. Resolve duplicates first.'
      );
    }
    Task followUp;
    if (existing.isEmpty()) {
      followUp = new Task(
        WhatId = parentId,
        OwnerId = taskOwnerFor(parentId, callData.agentNumber, warnings),
        Status = openStatus(),
        TaskSubtype = 'Call'
      );
    } else if ((Boolean) existing[0].get('IsClosed')) {
      // Already worked on: never reopen or reschedule a completed follow-up.
      warnings.add(
        'Follow-up Task ' +
          existing[0].get('Id') +
          ' is already closed and was left unchanged.'
      );
      return null;
    } else {
      followUp = new Task(Id = (Id) existing[0].get('Id'));
    }
    followUp.Subject = clip(
      'Follow-up: ' + callType + ' call - ' + customer,
      Task.Subject.getDescribe().getLength()
    );
    followUp.ActivityDate = scheduledAt.date();
    followUp.IsReminderSet = scheduledAt > Datetime.now();
    followUp.ReminderDateTime = followUp.IsReminderSet ? scheduledAt : null;
    followUp.Description = clip(
      'Follow-up scheduled on call ' +
        callData.id +
        ' for ' +
        readable(scheduledAt) +
        '.' +
        (String.isBlank(note) ? '' : '\nNote: ' + note),
      Task.Description.getDescribe().getLength()
    );
    putValue(
      followUp,
      'Call_Anchor_Call_Id__c',
      followUpCallId,
      true,
      warnings
    );
    putValue(
      followUp,
      'Call_Anchor_Callback_Scheduled_At__c',
      scheduledAt,
      true,
      warnings
    );
    putValue(
      followUp,
      'Call_Anchor_Disposition__c',
      dispositionLabel,
      true,
      warnings
    );
    putValue(followUp, 'Call_Anchor_Outcome__c', outcome, true, warnings);
    putValue(followUp, 'Call_Anchor_Disposition_Note__c', note, true, warnings);
    putValue(
      followUp,
      'Call_Anchor_Agent_Name__c',
      callData.agentName,
      true,
      warnings
    );
    putValue(
      followUp,
      'Call_Anchor_Agent_Mobile__c',
      callData.agentNumber,
      true,
      warnings
    );
    putValue(
      followUp,
      'Call_Anchor_Callee_Name__c',
      callData.calleeName,
      true,
      warnings
    );
    putValue(
      followUp,
      'Call_Anchor_Callee_Phone__c',
      callData.calleePhone,
      true,
      warnings
    );
    putTeamMember(followUp, teamMemberFor(callData.agentNumber), warnings);
    if (followUp.Id == null) {
      setRelatedType(followUp, parentId, warnings);
      insert as user followUp;
    } else {
      update as user followUp;
    }
    return followUp;
  }

  // "Open" if present, otherwise the org's default open status, otherwise the first open one.
  private static String openStatus() {
    List<TaskStatus> statuses = [
      SELECT ApiName, MasterLabel, IsDefault
      FROM TaskStatus
      WHERE IsClosed = FALSE
      ORDER BY SortOrder
    ];
    if (statuses.isEmpty()) {
      throw new ConfigurationException(
        'Configure at least one open Task status.'
      );
    }
    TaskStatus defaultStatus;
    for (TaskStatus option : statuses) {
      if (
        option.ApiName.equalsIgnoreCase(OPEN_STATUS) ||
        option.MasterLabel.equalsIgnoreCase(OPEN_STATUS)
      )
        return option.ApiName;
      if (option.IsDefault && defaultStatus == null)
        defaultStatus = option;
    }
    return (defaultStatus == null ? statuses[0] : defaultStatus).ApiName;
  }

  private static String callSummary(
    CallData callData,
    String callType,
    String direction,
    String customer,
    String outcome,
    String note
  ) {
    List<String> lines = new List<String>();
    addLine(lines, 'Call ID', callData.id);
    addLine(lines, 'Call Type', callType);
    addLine(lines, 'Direction', direction);
    addLine(
      lines,
      'Customer',
      customer == callData.calleePhone
        ? customer
        : customer + ' (' + callData.calleePhone + ')'
    );
    addLine(
      lines,
      'Agent',
      callData.agentName + ' (' + callData.agentNumber + ')'
    );
    addLine(lines, 'Started', readable(callData.startedAt));
    addLine(lines, 'Duration', duration(callData.durationSeconds));
    addLine(lines, 'Disposition', callData.dispositionLabel);
    addLine(lines, 'Outcome', outcome);
    addLine(lines, 'Note', note);
    addLine(lines, 'Follow-up', readable(callData.dispositionScheduledAt));
    addLine(lines, 'Recording', callData.recordingUrl);
    return String.join(lines, '\n');
  }

  private static void addLine(List<String> lines, String label, String value) {
    if (!String.isBlank(value))
      lines.add(label + ': ' + value);
  }

  private static String duration(Integer seconds) {
    if (seconds == null)
      return null;
    Integer minutes = seconds / 60;
    Integer remainder = Math.mod(seconds, 60);
    return (minutes > 0 ? minutes + 'm ' : '') + remainder + 's';
  }

  // Shown in the integration user's time zone, e.g. "09 Oct 2026, 03:30 PM IST".
  private static String readable(Datetime value) {
    return value == null ? null : value.format('dd MMM yyyy, hh:mm a z');
  }

  // New Tasks are owned by the related Company/Enquiry owner so that user can edit them
  // (activities owned by a user above them in the role hierarchy are read-only to them).
  // Falls back to the integration user for queue-owned parents or inactive owners.
  // Existing Tasks keep their owner on update.
  @TestVisible
  private static Id taskOwnerFor(Id parentId) {
    List<SObject> parents = Database.queryWithBinds(
      'SELECT OwnerId FROM ' +
        parentId.getSObjectType().getDescribe().getName() +
        ' WHERE Id = :parentId',
      new Map<String, Object>{ 'parentId' => parentId },
      AccessLevel.USER_MODE
    );
    Id ownerId = parents.isEmpty() ? null : (Id) parents[0].get('OwnerId');
    if (
      ownerId != null &&
      ownerId.getSObjectType() == User.SObjectType &&
      [SELECT COUNT() FROM User WHERE Id = :ownerId AND IsActive = TRUE] == 1
    ) {
      return ownerId;
    }
    return UserInfo.getUserId();
  }

  // The agent's mapped user wins; otherwise the existing related-record owner rule applies.
  private static Id taskOwnerFor(
    Id parentId,
    String agentNumber,
    List<String> warnings
  ) {
    Id agentOwner = agentOwnerFor(agentNumber, warnings);
    return agentOwner != null ? agentOwner : taskOwnerFor(parentId);
  }

  // Null when the agent is not mapped, or the mapped user is missing or inactive.
  @TestVisible
  private static Id agentOwnerFor(String agentNumber, List<String> warnings) {
    String username = OWNER_USERNAME_BY_AGENT_MOBILE.get(
      normalizePhone(agentNumber)
    );
    if (username == null)
      return null;
    // Cached: one webhook call can create an Enquiry, a call Task and a follow-up.
    if (!ownerIdByUsername.containsKey(username)) {
      List<User> users = [
        SELECT Id
        FROM User
        WHERE Username = :username AND IsActive = TRUE
        WITH USER_MODE
        LIMIT 1
      ];
      ownerIdByUsername.put(username, users.isEmpty() ? null : users[0].Id);
    }
    Id ownerId = ownerIdByUsername.get(username);
    String warning =
      'Owner ' +
      username +
      ' is missing or inactive; the default owner was used.';
    if (ownerId == null && !warnings.contains(warning))
      warnings.add(warning);
    return ownerId;
  }

  @TestVisible
  private static String teamMemberFor(String agentNumber) {
    return TEAM_MEMBER_BY_AGENT_MOBILE.get(normalizePhone(agentNumber));
  }

  private static void setRelatedType(
    Task activity,
    Id parentId,
    List<String> warnings
  ) {
    Schema.SObjectField field = Task.SObjectType.getDescribe()
      .fields.getMap()
      .get('Related_To_Type__c');
    if (field == null || field.getDescribe().isCalculated())
      return;
    Boolean isCompany =
      parentId.getSObjectType().getDescribe().getName() == 'Account';
    List<String> candidates = isCompany
      ? new List<String>{ 'Company', 'Companies', 'Account' }
      : new List<String>{ 'Enquiry', 'Inquiry', 'Enquiry__c' };
    Schema.DescribeFieldResult info = field.getDescribe();
    if (info.getType() == Schema.DisplayType.Picklist) {
      for (String candidate : candidates) {
        String choice = picklistValue(info, candidate);
        if (choice != null) {
          putValue(activity, 'Related_To_Type__c', choice, false, warnings);
          return;
        }
      }
      warnings.add(
        'Related_To_Type__c was not set: no matching Company/Enquiry picklist value.'
      );
    } else {
      putValue(activity, 'Related_To_Type__c', candidates[0], false, warnings);
    }
  }

  // Describe-based assignment supports the supplied fields as text, numeric,
  // Date/DateTime or picklist without guessing their undisclosed data types.
  private static void putValue(
    SObject record,
    String fieldName,
    Object value,
    Boolean requiredMapping,
    List<String> warnings
  ) {
    if (value == null)
      return;
    Schema.SObjectField field = record.getSObjectType()
      .getDescribe()
      .fields.getMap()
      .get(fieldName);
    String qualifiedName =
      record.getSObjectType().getDescribe().getName() +
      '.' +
      fieldName;
    if (field == null) {
      if (requiredMapping)
        throw new ConfigurationException('Missing field: ' + qualifiedName);
      warnings.add('Optional field missing: ' + qualifiedName);
      return;
    }
    Schema.DescribeFieldResult info = field.getDescribe();
    Boolean writable = record.get('Id') == null
      ? info.isCreateable()
      : info.isUpdateable();
    if (info.isCalculated() || !writable) {
      if (requiredMapping)
        throw new ConfigurationException(
          'Field must be writable: ' + qualifiedName
        );
      warnings.add(
        'Optional formula/read-only field not written: ' + qualifiedName
      );
      return;
    }
    String kind = String.valueOf(info.getType()).toLowerCase();
    String textValue = value instanceof Datetime
      ? iso((Datetime) value)
      : String.valueOf(value);
    if (kind == 'datetime') {
      if (!(value instanceof Datetime))
        throw new ConfigurationException(
          qualifiedName + ' expects a DateTime.'
        );
      record.put(fieldName, value);
    } else if (kind == 'date') {
      if (!(value instanceof Datetime))
        throw new ConfigurationException(
          qualifiedName + ' expects a date value.'
        );
      record.put(fieldName, ((Datetime) value).dateGmt());
      warnings.add(
        qualifiedName +
        ' is Date-only; only the UTC date is stored. Use a DateTime field to retain time.'
      );
    } else if (kind == 'integer') {
      record.put(fieldName, Integer.valueOf(textValue));
    } else if (kind == 'double' || kind == 'currency' || kind == 'percent') {
      record.put(fieldName, Decimal.valueOf(textValue));
    } else if (kind == 'picklist') {
      String choice = picklistValue(info, textValue);
      if (choice == null && info.isRestrictedPicklist()) {
        throw new ConfigurationException(
          qualifiedName + ' does not accept value: ' + textValue
        );
      }
      record.put(fieldName, choice == null ? textValue : choice);
    } else if (
      new Set<String>{ 'string', 'textarea', 'phone', 'url', 'email' }
        .contains(kind)
    ) {
      if (info.getLength() > 0 && textValue.length() > info.getLength()) {
        throw new ConfigurationException(
          qualifiedName +
            ' is too short. Needed characters: ' +
            textValue.length()
        );
      }
      record.put(fieldName, textValue);
    } else {
      throw new ConfigurationException(
        'Unsupported mapping type for ' + qualifiedName + ': ' + kind
      );
    }
  }

  private static String picklistValue(
    Schema.DescribeFieldResult info,
    String textValue
  ) {
    // API value first, then label. Record-type restrictions still apply at setup/DML.
    for (Schema.PicklistEntry entry : info.getPicklistValues()) {
      if (entry.isActive() && entry.getValue().equalsIgnoreCase(textValue))
        return entry.getValue();
    }
    for (Schema.PicklistEntry entry : info.getPicklistValues()) {
      if (entry.isActive() && entry.getLabel().equalsIgnoreCase(textValue))
        return entry.getValue();
    }
    return null;
  }

  @TestVisible
  private static String normalizePhone(String raw) {
    if (
      String.isBlank(raw) || !Pattern.matches('[+]?[0-9() .-]+', raw.trim())
    ) {
      throw new RequestException(
        'Phone must contain one number without extension text.'
      );
    }
    String phoneDigits = raw.replaceAll('[^0-9]', '');
    Boolean international =
      raw.trim().startsWith('+') || phoneDigits.startsWith('00');
    if (phoneDigits.startsWith('00'))
      phoneDigits = phoneDigits.substring(2);
    if (
      !international &&
      phoneDigits.length() == 11 &&
      phoneDigits.startsWith('0')
    )
      phoneDigits = phoneDigits.substring(1);
    if (!international && phoneDigits.length() == 10)
      phoneDigits = '91' + phoneDigits;
    if (phoneDigits.length() < 7 || phoneDigits.length() > 15) {
      throw new RequestException(
        'Phone must contain 7 to 15 digits after normalization.'
      );
    }
    return phoneDigits;
  }

  // IndiaMART writes IM_Mobile__c as +91-9876543210; other countries get +<digits>.
  @TestVisible
  private static String imMobileFormat(String phone) {
    String digits = normalizePhone(phone);
    return digits.length() == 12 && digits.startsWith('91')
      ? '+91-' + digits.substring(2)
      : '+' + digits;
  }

  private static Boolean samePhone(Object storedValue, String incomingPhone) {
    if (storedValue == null)
      return false;
    try {
      return normalizePhone(String.valueOf(storedValue)) ==
        normalizePhone(incomingPhone);
    } catch (RequestException e) {
      return false;
    }
  }
  private static String firstNonblank(String first, String second) {
    return String.isBlank(first) ? second : first;
  }
  private static String stringValue(Object value) {
    return value == null ? null : String.valueOf(value);
  }
  private static String printable(Object value) {
    if (value == null)
      return '';
    return value instanceof Datetime
      ? iso((Datetime) value)
      : String.valueOf(value);
  }
  private static String iso(Datetime value) {
    return value.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
  }
  private static String clip(String value, Integer maxLength) {
    return value.length() > maxLength ? value.substring(0, maxLength) : value;
  }
  private static void fail(
    Savepoint checkpoint,
    WebhookResponse result,
    Integer status,
    String code,
    String message,
    Boolean retryable
  ) {
    if (checkpoint != null)
      Database.rollback(checkpoint);
    // Rolled back: no record ids from this request are valid any more.
    result.code = code;
    result.action = 'failed';
    result.message = message;
    result.retryable = retryable;
    result.taskId = null;
    result.followUpTaskId = null;
    result.relatedRecordId = null;
    result.relatedObject = null;
    result.createdEnquiry = false;
    respond(status, result);
  }
  private static void respond(Integer status, WebhookResponse result) {
    result.statusCode = status;
    result.success = status < 400;
    if (result.retryable == null)
      result.retryable = false;
    if (result.createdEnquiry == null)
      result.createdEnquiry = false;
    result.requestId = Request.getCurrent().getRequestId();
    result.processedAt = iso(Datetime.now());
    if (RestContext.response == null)
      RestContext.response = new RestResponse();
    RestContext.response.statusCode = status;
    RestContext.response.addHeader('Content-Type', 'application/json');
    RestContext.response.responseBody = Blob.valueOf(JSON.serialize(result));
  }
}
