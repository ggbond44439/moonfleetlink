///|
#derive(Eq, @debug.Debug)
pub(all) enum ZoneType {
  Blocked
  LineGuided
  Release
  CoordinatedReplanning
  SpeedLimit
  Action
  Priority
  Penalty
  Directed
  Bidirected
}

///|
pub fn ZoneType::parse(value : String) -> ZoneType? {
  match value {
    "BLOCKED" => Some(Blocked)
    "LINE_GUIDED" => Some(LineGuided)
    "RELEASE" => Some(Release)
    "COORDINATED_REPLANNING" => Some(CoordinatedReplanning)
    "SPEED_LIMIT" => Some(SpeedLimit)
    "ACTION" => Some(Action)
    "PRIORITY" => Some(Priority)
    "PENALTY" => Some(Penalty)
    "DIRECTED" => Some(Directed)
    "BIDIRECTED" => Some(Bidirected)
    _ => None
  }
}

///|
pub fn ZoneType::name(self : ZoneType) -> String {
  match self {
    Blocked => "BLOCKED"
    LineGuided => "LINE_GUIDED"
    Release => "RELEASE"
    CoordinatedReplanning => "COORDINATED_REPLANNING"
    SpeedLimit => "SPEED_LIMIT"
    Action => "ACTION"
    Priority => "PRIORITY"
    Penalty => "PENALTY"
    Directed => "DIRECTED"
    Bidirected => "BIDIRECTED"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ZoneReleaseLossBehavior {
  Stop
  Continue
  Evacuate
}

///|
fn zone_release_loss_behavior(
  value : String,
) -> ZoneReleaseLossBehavior raise VdaFailure {
  match value {
    "STOP" => Stop
    "CONTINUE" => Continue
    "EVACUATE" => Evacuate
    _ => refuse(InvalidField("releaseLossBehavior"))
  }
}

///|
fn zone_release_loss_behavior_name(value : ZoneReleaseLossBehavior) -> String {
  match value {
    Stop => "STOP"
    Continue => "CONTINUE"
    Evacuate => "EVACUATE"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum DirectedLimitation {
  Soft
  Restricted
  Strict
}

///|
fn directed_limitation(value : String) -> DirectedLimitation raise VdaFailure {
  match value {
    "SOFT" => Soft
    "RESTRICTED" => Restricted
    "STRICT" => Strict
    _ => refuse(InvalidField("directedLimitation"))
  }
}

///|
fn directed_limitation_name(value : DirectedLimitation) -> String {
  match value {
    Soft => "SOFT"
    Restricted => "RESTRICTED"
    Strict => "STRICT"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum BidirectedLimitation {
  Soft
  Restricted
}

///|
fn bidirected_limitation(
  value : String,
) -> BidirectedLimitation raise VdaFailure {
  match value {
    "SOFT" => Soft
    "RESTRICTED" => Restricted
    _ => refuse(InvalidField("bidirectedLimitation"))
  }
}

///|
fn bidirected_limitation_name(value : BidirectedLimitation) -> String {
  match value {
    Soft => "SOFT"
    Restricted => "RESTRICTED"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneVertex {
  x : Double
  y : Double
}

///|
fn parse_zone_vertex(value : Json) -> ZoneVertex raise VdaFailure {
  {
    x: model_required_number(value, "x"),
    y: model_required_number(value, "y"),
  }
}

///|
pub fn ZoneVertex::to_json(self : ZoneVertex) -> Json {
  Json::object({ "x": number_json(self.x), "y": number_json(self.y) })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneAction {
  action_type : String
  action_descriptor : String?
  blocking_type : BlockingType
  action_parameters : Array[ActionParameter]
  retriable : Bool
}

///|
fn parse_zone_action(value : Json) -> ZoneAction raise VdaFailure {
  let parameters = []
  let keys : Map[String, Unit] = Map([])
  for item in model_optional_array(value, "actionParameters") {
    let parameter = parse_action_parameter(item)
    if keys.contains(parameter.key) {
      refuse(InvalidField("actionParameters"))
    }
    keys.set(parameter.key, ())
    parameters.push(parameter)
  }
  {
    action_type: model_required_nonempty_string(value, "actionType"),
    action_descriptor: model_optional_string(value, "actionDescriptor"),
    blocking_type: parse_blocking_type(
      model_required_string(value, "blockingType"),
    ),
    action_parameters: parameters,
    retriable: model_optional_bool(value, "retriable").unwrap_or(false),
  }
}

///|
pub fn ZoneAction::to_json(self : ZoneAction) -> Json {
  let fields : Map[String, Json] = {
    "actionType": Json::string(self.action_type),
    "blockingType": Json::string(blocking_type_text(self.blocking_type)),
    "retriable": Json::boolean(self.retriable),
  }
  match self.action_descriptor {
    Some(value) => fields.set("actionDescriptor", Json::string(value))
    None => ()
  }
  if !self.action_parameters.is_empty() {
    fields.set(
      "actionParameters",
      Json::array(
        self.action_parameters.map(fn(parameter) { parameter.to_json() }),
      ),
    )
  }
  Json::object(fields)
}

///|
fn optional_zone_actions(
  value : Json,
  name : String,
) -> Array[ZoneAction]? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("zone"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => None
    Some(Json::Array(items)) => {
      let actions = []
      for item in items {
        actions.push(parse_zone_action(item))
      }
      Some(actions)
    }
    Some(_) => refuse(InvalidField(name))
  }
}

///|
fn action_list_json(actions : Array[ZoneAction]?) -> Json {
  match actions {
    Some(values) => Json::array(values.map(fn(action) { action.to_json() }))
    None => Json::null()
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VdaZone {
  zone_id : String
  zone_type : ZoneType
  descriptor : String?
  vertices : Array[ZoneVertex]
  maximum_speed : Double?
  release_loss_behavior : ZoneReleaseLossBehavior?
  entry_actions : Array[ZoneAction]?
  during_actions : Array[ZoneAction]?
  exit_actions : Array[ZoneAction]?
  priority_factor : Double?
  penalty_factor : Double?
  direction : Double?
  directed_limitation : DirectedLimitation?
  bidirected_limitation : BidirectedLimitation?
}

///|
fn parse_vda_zone(value : Json) -> VdaZone raise VdaFailure {
  let vertices = []
  for item in model_required_array(value, "vertices") {
    vertices.push(parse_zone_vertex(item))
  }
  let zone_type_text = model_required_string(value, "zoneType")
  let zone_type = match ZoneType::parse(zone_type_text) {
    Some(zone_type) => zone_type
    None => refuse(InvalidField("zoneType"))
  }
  let loss = match model_optional_string(value, "releaseLossBehavior") {
    Some(text) => Some(zone_release_loss_behavior(text))
    None => None
  }
  let directed = match model_optional_string(value, "directedLimitation") {
    Some(text) => Some(directed_limitation(text))
    None => None
  }
  let bidirected = match model_optional_string(value, "bidirectedLimitation") {
    Some(text) => Some(bidirected_limitation(text))
    None => None
  }
  {
    zone_id: model_required_nonempty_string(value, "zoneId"),
    zone_type,
    descriptor: model_optional_string(value, "zoneDescriptor"),
    vertices,
    maximum_speed: model_optional_nonnegative_number(value, "maximumSpeed"),
    release_loss_behavior: loss,
    entry_actions: optional_zone_actions(value, "entryActions"),
    during_actions: optional_zone_actions(value, "duringActions"),
    exit_actions: optional_zone_actions(value, "exitActions"),
    priority_factor: model_optional_number(value, "priorityFactor"),
    penalty_factor: model_optional_number(value, "penaltyFactor"),
    direction: model_optional_number(value, "direction"),
    directed_limitation: directed,
    bidirected_limitation: bidirected,
  }
}

///|
fn polygon_area(vertices : Array[ZoneVertex]) -> Double {
  let mut sum = 0.0
  for index in 0..<vertices.length() {
    let next = (index + 1) % vertices.length()
    sum = sum +
      vertices[index].x * vertices[next].y -
      vertices[next].x * vertices[index].y
  }
  sum / 2.0
}

///|
pub fn ZoneVertex::validate(self : ZoneVertex) -> Unit {
  ignore(self)
}

///|
fn validate_zone(zone : VdaZone) -> Unit raise VdaFailure {
  if zone.vertices.length() < 3 {
    refuse(InvalidField("vertices"))
  }
  let area = polygon_area(zone.vertices)
  if area == 0.0 {
    refuse(InvalidField("vertices"))
  }
  match zone.zone_type {
    SpeedLimit =>
      match zone.maximum_speed {
        Some(value) if value > 0.0 => ()
        _ => refuse(InvalidField("maximumSpeed"))
      }
    Action =>
      match (zone.entry_actions, zone.during_actions, zone.exit_actions) {
        (Some(_), Some(_), Some(_)) => ()
        _ => refuse(InvalidField("entryActions/duringActions/exitActions"))
      }
    Priority =>
      match zone.priority_factor {
        Some(value) if value >= 0.0 && value <= 1.0 => ()
        _ => refuse(InvalidField("priorityFactor"))
      }
    Penalty =>
      match zone.penalty_factor {
        Some(value) if value >= 0.0 && value <= 1.0 => ()
        _ => refuse(InvalidField("penaltyFactor"))
      }
    Directed =>
      match (zone.direction, zone.directed_limitation) {
        (Some(direction), Some(_)) if direction >= -3.1416 &&
          direction <= 3.1416 => ()
        _ => refuse(InvalidField("directedLimitation"))
      }
    Bidirected =>
      match (zone.direction, zone.bidirected_limitation) {
        (Some(direction), Some(_)) if direction >= -3.1416 &&
          direction <= 3.1416 => ()
        _ => refuse(InvalidField("bidirectedLimitation"))
      }
    _ => ()
  }
}

///|
pub fn VdaZone::to_json(self : VdaZone) -> Json {
  let fields : Map[String, Json] = {
    "zoneId": Json::string(self.zone_id),
    "zoneType": Json::string(self.zone_type.name()),
    "vertices": Json::array(self.vertices.map(fn(vertex) { vertex.to_json() })),
  }
  match self.descriptor {
    Some(value) => fields.set("zoneDescriptor", Json::string(value))
    None => ()
  }
  match self.maximum_speed {
    Some(value) => fields.set("maximumSpeed", number_json(value))
    None => ()
  }
  match self.release_loss_behavior {
    Some(value) =>
      fields.set(
        "releaseLossBehavior",
        Json::string(zone_release_loss_behavior_name(value)),
      )
    None => ()
  }
  match self.entry_actions {
    Some(value) => fields.set("entryActions", action_list_json(Some(value)))
    None => ()
  }
  match self.during_actions {
    Some(value) => fields.set("duringActions", action_list_json(Some(value)))
    None => ()
  }
  match self.exit_actions {
    Some(value) => fields.set("exitActions", action_list_json(Some(value)))
    None => ()
  }
  match self.priority_factor {
    Some(value) => fields.set("priorityFactor", number_json(value))
    None => ()
  }
  match self.penalty_factor {
    Some(value) => fields.set("penaltyFactor", number_json(value))
    None => ()
  }
  match self.direction {
    Some(value) => fields.set("direction", number_json(value))
    None => ()
  }
  match self.directed_limitation {
    Some(value) =>
      fields.set(
        "directedLimitation",
        Json::string(directed_limitation_name(value)),
      )
    None => ()
  }
  match self.bidirected_limitation {
    Some(value) =>
      fields.set(
        "bidirectedLimitation",
        Json::string(bidirected_limitation_name(value)),
      )
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneSet {
  map_id : String
  zone_set_id : String
  descriptor : String?
  zones : Array[VdaZone]
}

///|
fn parse_zone_set(value : Json) -> ZoneSet raise VdaFailure {
  let zones = []
  let zone_ids : Map[String, Unit] = Map([])
  for item in model_required_array(value, "zones") {
    let zone = parse_vda_zone(item)
    if zone_ids.contains(zone.zone_id) {
      refuse(InvalidField("zones"))
    }
    zone_ids.set(zone.zone_id, ())
    validate_zone(zone)
    zones.push(zone)
  }
  {
    map_id: model_required_nonempty_string(value, "mapId"),
    zone_set_id: model_required_nonempty_string(value, "zoneSetId"),
    descriptor: model_optional_string(value, "zoneSetDescriptor"),
    zones,
  }
}

///|
fn validate_zone_set(zone_set : ZoneSet) -> Unit raise VdaFailure {
  if zone_set.map_id.is_empty() || zone_set.zone_set_id.is_empty() {
    refuse(InvalidField("zoneSet"))
  }
  let ids : Map[String, Unit] = Map([])
  for zone in zone_set.zones {
    if ids.contains(zone.zone_id) {
      refuse(InvalidField("zones"))
    }
    ids.set(zone.zone_id, ())
    validate_zone(zone)
  }
}

///|
pub fn ZoneSet::validate(self : ZoneSet) -> Result[Unit, VdaError] {
  vda_result(() => validate_zone_set(self))
}

///|
pub fn ZoneSet::to_json(self : ZoneSet) -> Json {
  let fields : Map[String, Json] = {
    "mapId": Json::string(self.map_id),
    "zoneSetId": Json::string(self.zone_set_id),
    "zones": Json::array(self.zones.map(fn(zone) { zone.to_json() })),
  }
  match self.descriptor {
    Some(value) => fields.set("zoneSetDescriptor", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneSetMessage {
  header : ProtocolHeader
  zone_set : ZoneSet
}

///|
pub fn ZoneSetMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ZoneSetMessage, VdaError] {
  vda_result(() => {
    let header = match ProtocolHeader::from_json(value, limits~) {
      Ok(header) => header
      Err(error) => refuse(error)
    }
    let zone_set = parse_zone_set(model_field(value, "zoneSet"))
    { header, zone_set, }
  })
}

///|
pub fn ZoneSetMessage::to_json(self : ZoneSetMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set("zoneSet", self.zone_set.to_json())
  Json::object(fields)
}
