///|
#derive(Eq, @debug.Debug)
pub(all) enum InstantActionKind {
  StartPause
  StopPause
  StartHibernation
  StopHibernation
  Shutdown
  StartCharging
  StopCharging
  InitializePosition
  EnableMap
  DownloadMap
  DeleteMap
  DownloadZoneSet
  EnableZoneSet
  DeleteZoneSet
  ClearInstantActions
  ClearZoneActions
  StateRequest
  LogReport
  Trigger
  Retry
  SkipRetry
  CancelOrder
  FactsheetRequest
  UpdateCertificate
  Custom(String)
}

///|
pub fn InstantActionKind::parse(value : String) -> InstantActionKind {
  match value {
    "startPause" => StartPause
    "stopPause" => StopPause
    "startHibernation" => StartHibernation
    "stopHibernation" => StopHibernation
    "shutdown" => Shutdown
    "startCharging" => StartCharging
    "stopCharging" => StopCharging
    "initializePosition" => InitializePosition
    "enableMap" => EnableMap
    "downloadMap" => DownloadMap
    "deleteMap" => DeleteMap
    "downloadZoneSet" => DownloadZoneSet
    "enableZoneSet" => EnableZoneSet
    "deleteZoneSet" => DeleteZoneSet
    "clearInstantActions" => ClearInstantActions
    "clearZoneActions" => ClearZoneActions
    "stateRequest" => StateRequest
    "logReport" => LogReport
    "trigger" => Trigger
    "retry" => Retry
    "skipRetry" => SkipRetry
    "cancelOrder" => CancelOrder
    "factsheetRequest" => FactsheetRequest
    "updateCertificate" => UpdateCertificate
    _ => Custom(value)
  }
}

///|
pub fn InstantActionKind::name(self : InstantActionKind) -> String {
  match self {
    StartPause => "startPause"
    StopPause => "stopPause"
    StartHibernation => "startHibernation"
    StopHibernation => "stopHibernation"
    Shutdown => "shutdown"
    StartCharging => "startCharging"
    StopCharging => "stopCharging"
    InitializePosition => "initializePosition"
    EnableMap => "enableMap"
    DownloadMap => "downloadMap"
    DeleteMap => "deleteMap"
    DownloadZoneSet => "downloadZoneSet"
    EnableZoneSet => "enableZoneSet"
    DeleteZoneSet => "deleteZoneSet"
    ClearInstantActions => "clearInstantActions"
    ClearZoneActions => "clearZoneActions"
    StateRequest => "stateRequest"
    LogReport => "logReport"
    Trigger => "trigger"
    Retry => "retry"
    SkipRetry => "skipRetry"
    CancelOrder => "cancelOrder"
    FactsheetRequest => "factsheetRequest"
    UpdateCertificate => "updateCertificate"
    Custom(value) => value
  }
}

///|
pub fn InstantActionKind::is_predefined(self : InstantActionKind) -> Bool {
  match self {
    Custom(_) => false
    _ => true
  }
}

///|
pub fn InstantActionKind::required_parameters(
  self : InstantActionKind,
) -> Array[String] {
  match self {
    InitializePosition => ["x", "y", "theta", "mapId", "lastNodeId"]
    EnableMap | DeleteMap => ["mapId", "mapVersion"]
    DownloadMap => ["mapId", "mapVersion", "mapDownloadLink"]
    DownloadZoneSet => ["zoneSetId", "zoneSetDownloadLink"]
    EnableZoneSet | DeleteZoneSet => ["zoneSetId"]
    LogReport => ["reason"]
    Retry | SkipRetry => ["actionId"]
    UpdateCertificate =>
      ["service", "keyDownloadLink", "certificateDownloadLink"]
    _ => []
  }
}

///|
pub fn VdaAction::instant_kind(self : VdaAction) -> InstantActionKind {
  InstantActionKind::parse(self.action_type)
}

///|
pub fn VdaAction::parameter(self : VdaAction, key : String) -> Json? {
  for parameter in self.action_parameters {
    if parameter.key == key {
      return Some(parameter.value)
    }
  }
  None
}

///|
fn instant_parameter_string(
  action : VdaAction,
  key : String,
  required : Bool,
) -> Unit raise VdaFailure {
  match action.parameter(key) {
    None =>
      if required {
        refuse(
          InvalidInstantAction(
            "\{action.action_id} requires string parameter '\{key}'",
          ),
        )
      }
    Some(Json::String(text)) if required && text.is_empty() =>
      refuse(
        InvalidInstantAction(
          "\{action.action_id} requires non-empty parameter '\{key}'",
        ),
      )
    Some(Json::String(_)) => ()
    Some(_) =>
      refuse(
        InvalidInstantAction(
          "\{action.action_id} parameter '\{key}' must be a string",
        ),
      )
  }
}

///|
fn instant_parameter_number(
  action : VdaAction,
  key : String,
) -> Double raise VdaFailure {
  match action.parameter(key) {
    Some(Json::Number(number, ..)) => number
    None =>
      refuse(
        InvalidInstantAction(
          "\{action.action_id} requires numeric parameter '\{key}'",
        ),
      )
    Some(_) =>
      refuse(
        InvalidInstantAction(
          "\{action.action_id} parameter '\{key}' must be a number",
        ),
      )
  }
}

///|
fn validate_instant_parameters(action : VdaAction) -> Unit raise VdaFailure {
  for key in action.instant_kind().required_parameters() {
    if action.parameter(key) is None {
      refuse(
        InvalidInstantAction(
          "\{action.action_id} misses required parameter '\{key}'",
        ),
      )
    }
  }
  match action.instant_kind() {
    InitializePosition => {
      ignore(instant_parameter_number(action, "x"))
      ignore(instant_parameter_number(action, "y"))
      let theta = instant_parameter_number(action, "theta")
      if theta < -3.1416 || theta > 3.1416 {
        refuse(
          InvalidInstantAction(
            "\{action.action_id} parameter 'theta' is out of range",
          ),
        )
      }
      instant_parameter_string(action, "mapId", true)
      instant_parameter_string(action, "lastNodeId", true)
    }
    StartHibernation =>
      match action.parameter("wakeUpTime") {
        None => ()
        Some(Json::String(value)) =>
          match validate_vda_timestamp(value) {
            Ok(_) => ()
            Err(_) =>
              refuse(
                InvalidInstantAction(
                  "\{action.action_id} wakeUpTime is invalid",
                ),
              )
          }
        Some(_) =>
          refuse(
            InvalidInstantAction(
              "\{action.action_id} wakeUpTime must be a string",
            ),
          )
      }
    DownloadMap => instant_parameter_string(action, "mapHash", false)
    DownloadZoneSet => instant_parameter_string(action, "zoneSetHash", false)
    CancelOrder => instant_parameter_string(action, "orderId", false)
    UpdateCertificate =>
      instant_parameter_string(
        action, "certificateAuthorityDownloadLink", false,
      )
    _ => ()
  }
  match action.instant_kind() {
    LogReport | Retry | SkipRetry | UpdateCertificate =>
      for key in action.instant_kind().required_parameters() {
        instant_parameter_string(action, key, true)
      }
    EnableMap | DownloadMap | DeleteMap => {
      instant_parameter_string(action, "mapId", true)
      instant_parameter_string(action, "mapVersion", true)
      if action.instant_kind() == DownloadMap {
        instant_parameter_string(action, "mapDownloadLink", true)
      }
    }
    DownloadZoneSet | EnableZoneSet | DeleteZoneSet => {
      instant_parameter_string(action, "zoneSetId", true)
      if action.instant_kind() == DownloadZoneSet {
        instant_parameter_string(action, "zoneSetDownloadLink", true)
      }
    }
    _ => ()
  }
}

///|
fn validate_instant_action(action : VdaAction) -> Unit raise VdaFailure {
  if action.blocking_type != NoBlocking {
    refuse(
      InvalidInstantAction("\{action.action_id} must use blockingType NONE"),
    )
  }
  validate_action_parameters(action)
  validate_instant_parameters(action)
}

///|
fn validate_instant_action_list(
  actions : Array[VdaAction],
) -> Unit raise VdaFailure {
  if actions.is_empty() {
    refuse(InvalidInstantAction("actions must not be empty"))
  }
  let seen : Map[String, Unit] = Map([])
  for action in actions {
    if seen.contains(action.action_id) {
      refuse(DuplicateActionId(action.action_id))
    }
    seen.set(action.action_id, ())
    validate_instant_action(action)
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct InstantActionsMessage {
  header : ProtocolHeader
  actions : Array[VdaAction]
}

///|
pub fn InstantActionsMessage::new(
  header : ProtocolHeader,
  actions : Array[VdaAction],
) -> Result[InstantActionsMessage, VdaError] {
  vda_result(() => {
    validate_instant_action_list(actions)
    { header, actions, }
  })
}

///|
pub fn InstantActionsMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[InstantActionsMessage, VdaError] {
  vda_result(() => {
    let header = match ProtocolHeader::from_json(value, limits~) {
      Ok(header) => header
      Err(error) => refuse(error)
    }
    let actions = []
    for item in model_required_array(value, "actions") {
      actions.push(parse_vda_action(item))
    }
    validate_instant_action_list(actions)
    { header, actions, }
  })
}

///|
pub fn InstantActionsMessage::to_json(self : InstantActionsMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set(
    "actions",
    Json::array(self.actions.map(fn(action) { action.to_json() })),
  )
  Json::object(fields)
}

///|
pub fn InstantActionsMessage::validate(
  self : InstantActionsMessage,
) -> Result[Unit, VdaError] {
  vda_result(() => validate_instant_action_list(self.actions))
}
