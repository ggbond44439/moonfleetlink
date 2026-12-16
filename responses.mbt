///|
#derive(Eq, @debug.Debug)
pub(all) enum ResponseGrantType {
  Granted
  Queued
  Revoked
  Rejected
}

///|
fn parse_grant_type(value : String) -> ResponseGrantType raise VdaFailure {
  match value {
    "GRANTED" => Granted
    "QUEUED" => Queued
    "REVOKED" => Revoked
    "REJECTED" => Rejected
    _ => refuse(InvalidField("grantType"))
  }
}

///|
fn grant_type_name(value : ResponseGrantType) -> String {
  match value {
    Granted => "GRANTED"
    Queued => "QUEUED"
    Revoked => "REVOKED"
    Rejected => "REJECTED"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VdaResponse {
  request_id : String
  grant_type : ResponseGrantType
  lease_expiry : String?
}

///|
fn parse_vda_response(value : Json) -> VdaResponse raise VdaFailure {
  let request_id = model_required_nonempty_string(value, "requestId")
  let grant_type = parse_grant_type(model_required_string(value, "grantType"))
  let lease_expiry = model_optional_string(value, "leaseExpiry")
  match lease_expiry {
    Some(expiry) => {
      if grant_type != Granted {
        refuse(InvalidField("leaseExpiry"))
      }
      match validate_vda_timestamp(expiry) {
        Ok(_) => ()
        Err(_) => refuse(InvalidField("leaseExpiry"))
      }
    }
    None => ()
  }
  { request_id, grant_type, lease_expiry, }
}

///|
pub fn VdaResponse::to_json(self : VdaResponse) -> Json {
  let fields : Map[String, Json] = {
    "requestId": Json::string(self.request_id),
    "grantType": Json::string(grant_type_name(self.grant_type)),
  }
  match self.lease_expiry {
    Some(value) => fields.set("leaseExpiry", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ResponsesMessage {
  header : ProtocolHeader
  responses : Array[VdaResponse]
}

///|
fn validate_responses(responses : Array[VdaResponse]) -> Unit raise VdaFailure {
  if responses.is_empty() {
    refuse(InvalidField("responses"))
  }
  let ids : Map[String, Unit] = Map([])
  for response in responses {
    if response.request_id.is_empty() {
      refuse(InvalidField("requestId"))
    }
    if ids.contains(response.request_id) {
      refuse(InvalidField("requestId"))
    }
    ids.set(response.request_id, ())
    match response.lease_expiry {
      Some(expiry) => {
        if response.grant_type != Granted {
          refuse(InvalidField("leaseExpiry"))
        }
        match validate_vda_timestamp(expiry) {
          Ok(_) => ()
          Err(_) => refuse(InvalidField("leaseExpiry"))
        }
      }
      None => ()
    }
  }
}

///|
pub fn ResponsesMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ResponsesMessage, VdaError] {
  vda_result(() => {
    let header = match ProtocolHeader::from_json(value, limits~) {
      Ok(header) => header
      Err(error) => refuse(error)
    }
    let responses = []
    for item in model_required_array(value, "responses") {
      responses.push(parse_vda_response(item))
    }
    validate_responses(responses)
    { header, responses, }
  })
}

///|
pub fn ResponsesMessage::to_json(self : ResponsesMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set(
    "responses",
    Json::array(self.responses.map(fn(response) { response.to_json() })),
  )
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum RequestStatus {
  Requested
  Queued
  Granted
  Revoked
  Expired
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum RequestOutcomeKind {
  Granted
  LeaseExtended
  Queued
  Revoked
  Expired
  Rejected
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RequestOutcome {
  request_id : String
  previous_status : RequestStatus
  outcome : RequestOutcomeKind
  lease_expiry : String?
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum RequestCorrelationError {
  DuplicateRequest(String)
  UnknownRequest(String)
  InvalidNowTimestamp
  InvalidTransition(String, RequestStatus, String)
  LeaseExpired(String, String)
  LeaseNotExtended(String, String, String)
  LeaseExtensionRequired(String)
}

///|
pub fn RequestCorrelationError::message(
  self : RequestCorrelationError,
) -> String {
  match self {
    DuplicateRequest(id) => "request '\{id}' is already tracked"
    UnknownRequest(id) => "unknown request '\{id}'"
    InvalidNowTimestamp => "current timestamp must be a valid VDA timestamp"
    InvalidTransition(id, from, to) =>
      "request '\{id}' cannot transition from \{request_status_name(from)} to \{to}"
    LeaseExpired(id, expiry) =>
      "granted lease for '\{id}' already expired at \{expiry}"
    LeaseNotExtended(id, previous, next) =>
      "lease for '\{id}' was not extended: \{next} <= \{previous}"
    LeaseExtensionRequired(id) =>
      "an existing lease for '\{id}' must be extended with a new leaseExpiry"
  }
}

///|
fn request_status_name(value : RequestStatus) -> String {
  match value {
    Requested => "REQUESTED"
    Queued => "QUEUED"
    Granted => "GRANTED"
    Revoked => "REVOKED"
    Expired => "EXPIRED"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RequestRecord {
  request_id : String
  mut status : RequestStatus
  mut lease_expiry : String?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RequestTracker {
  mut records : Array[RequestRecord]
}

///|
pub fn RequestTracker::new() -> RequestTracker {
  { records: [], }
}

///|
fn request_index(records : Array[RequestRecord], request_id : String) -> Int32? {
  for index in 0..<records.length() {
    if records[index].request_id == request_id {
      return Some(index)
    }
  }
  None
}

///|
pub fn RequestTracker::register(
  self : RequestTracker,
  request_id : String,
) -> Result[Unit, RequestCorrelationError] {
  if request_id.is_empty() {
    return Err(
      RequestCorrelationError::InvalidTransition(
        request_id,
        Requested,
        "REQUESTED",
      ),
    )
  }
  if request_index(self.records, request_id) is Some(_) {
    return Err(DuplicateRequest(request_id))
  }
  self.records.push({ request_id, status: Requested, lease_expiry: None, })
  Ok(())
}

///|
fn valid_grant_lease(
  response : VdaResponse,
  now_timestamp : String,
) -> Result[String?, RequestCorrelationError] {
  match response.lease_expiry {
    None => Ok(None)
    Some(expiry) =>
      if expiry <= now_timestamp {
        Err(LeaseExpired(response.request_id, expiry))
      } else {
        Ok(Some(expiry))
      }
  }
}

///|
pub fn RequestTracker::apply_response(
  self : RequestTracker,
  response : VdaResponse,
  now_timestamp : String,
) -> Result[RequestOutcome, RequestCorrelationError] {
  match validate_vda_timestamp(now_timestamp) {
    Ok(_) => ()
    Err(_) => return Err(InvalidNowTimestamp)
  }
  let index = match request_index(self.records, response.request_id) {
    Some(index) => index
    None => return Err(UnknownRequest(response.request_id))
  }
  let record = self.records[index]
  match response.grant_type {
    Queued =>
      match record.status {
        Requested | Queued => {
          self.records[index] = {
            ..record,
            status: Queued,
            lease_expiry: None,
          }
          Ok({
            request_id: response.request_id,
            previous_status: record.status,
            outcome: Queued,
            lease_expiry: None,
          })
        }
        _ =>
          Err(InvalidTransition(response.request_id, record.status, "QUEUED"))
      }
    Granted =>
      match record.status {
        Requested | Queued => {
          let lease = match valid_grant_lease(response, now_timestamp) {
            Ok(lease) => lease
            Err(error) => return Err(error)
          }
          self.records[index] = {
            ..record,
            status: Granted,
            lease_expiry: lease,
          }
          Ok({
            request_id: response.request_id,
            previous_status: record.status,
            outcome: Granted,
            lease_expiry: lease,
          })
        }
        Granted => {
          let next = match response.lease_expiry {
            Some(expiry) =>
              match valid_grant_lease(response, now_timestamp) {
                Ok(_) => expiry
                Err(error) => return Err(error)
              }
            None => return Err(LeaseExtensionRequired(response.request_id))
          }
          match record.lease_expiry {
            Some(previous) =>
              if next <= previous {
                return Err(
                  LeaseNotExtended(response.request_id, previous, next),
                )
              }
            None => ()
          }
          self.records[index] = {
            ..record,
            status: Granted,
            lease_expiry: Some(next),
          }
          Ok({
            request_id: response.request_id,
            previous_status: Granted,
            outcome: LeaseExtended,
            lease_expiry: Some(next),
          })
        }
        _ =>
          Err(InvalidTransition(response.request_id, record.status, "GRANTED"))
      }
    Revoked =>
      match record.status {
        Granted => {
          self.records[index] = { ..record, status: Revoked, }
          Ok({
            request_id: response.request_id,
            previous_status: Granted,
            outcome: Revoked,
            lease_expiry: None,
          })
        }
        _ =>
          Err(InvalidTransition(response.request_id, record.status, "REVOKED"))
      }
    Rejected =>
      match record.status {
        Requested | Queued => {
          ignore(self.records.remove(index))
          Ok({
            request_id: response.request_id,
            previous_status: record.status,
            outcome: Rejected,
            lease_expiry: None,
          })
        }
        _ =>
          Err(InvalidTransition(response.request_id, record.status, "REJECTED"))
      }
  }
}

///|
pub fn RequestTracker::apply_message(
  self : RequestTracker,
  message : ResponsesMessage,
  now_timestamp : String,
) -> Result[Array[RequestOutcome], RequestCorrelationError] {
  let outcomes = []
  for response in message.responses {
    match self.apply_response(response, now_timestamp) {
      Ok(outcome) => outcomes.push(outcome)
      Err(error) => return Err(error)
    }
  }
  Ok(outcomes)
}

///|
pub fn RequestTracker::expire_leases(
  self : RequestTracker,
  now_timestamp : String,
) -> Result[Array[String], RequestCorrelationError] {
  match validate_vda_timestamp(now_timestamp) {
    Ok(_) => ()
    Err(_) => return Err(InvalidNowTimestamp)
  }
  let expired = []
  for index in 0..<self.records.length() {
    let record = self.records[index]
    if record.status == Granted {
      match record.lease_expiry {
        Some(expiry) if expiry <= now_timestamp => {
          self.records[index] = { ..record, status: Expired, }
          expired.push(record.request_id)
        }
        _ => ()
      }
    }
  }
  Ok(expired)
}

///|
pub fn RequestTracker::complete(
  self : RequestTracker,
  request_id : String,
) -> Bool {
  match request_index(self.records, request_id) {
    Some(index) => {
      ignore(self.records.remove(index))
      true
    }
    None => false
  }
}

///|
pub fn RequestTracker::status(
  self : RequestTracker,
  request_id : String,
) -> RequestStatus? {
  match request_index(self.records, request_id) {
    Some(index) => Some(self.records[index].status)
    None => None
  }
}

///|
pub fn RequestTracker::tracked_count(self : RequestTracker) -> Int32 {
  self.records.length()
}
