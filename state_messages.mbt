///|
#derive(Eq, @debug.Debug)
pub(all) struct NodeTraversalState {
  node_id : String
  sequence_id : UInt32
  node_descriptor : String?
  released : Bool
  position : NodePosition?
}

///|
fn parse_node_traversal_state(
  value : Json,
) -> NodeTraversalState raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("nodeState"))
  }
  let position = match fields.get("nodePosition") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_node_position(field))
  }
  {
    node_id: model_required_nonempty_string(value, "nodeId"),
    sequence_id: model_required_uint32(value, "sequenceId"),
    node_descriptor: model_optional_string(value, "nodeDescriptor"),
    released: model_required_bool(value, "released"),
    position,
  }
}

///|
pub fn NodeTraversalState::to_json(self : NodeTraversalState) -> Json {
  let fields : Map[String, Json] = {
    "nodeId": Json::string(self.node_id),
    "sequenceId": @json.to_json(self.sequence_id),
    "released": Json::boolean(self.released),
  }
  match self.node_descriptor {
    Some(value) => fields.set("nodeDescriptor", Json::string(value))
    None => ()
  }
  match self.position {
    Some(value) => fields.set("nodePosition", value.to_json())
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct EdgeTraversalState {
  edge_id : String
  sequence_id : UInt32
  edge_descriptor : String?
  released : Bool
  trajectory : Trajectory?
}

///|
fn parse_edge_traversal_state(
  value : Json,
) -> EdgeTraversalState raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("edgeState"))
  }
  let trajectory = match fields.get("trajectory") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_trajectory(field))
  }
  {
    edge_id: model_required_nonempty_string(value, "edgeId"),
    sequence_id: model_required_uint32(value, "sequenceId"),
    edge_descriptor: model_optional_string(value, "edgeDescriptor"),
    released: model_required_bool(value, "released"),
    trajectory,
  }
}

///|
pub fn EdgeTraversalState::to_json(self : EdgeTraversalState) -> Json {
  let fields : Map[String, Json] = {
    "edgeId": Json::string(self.edge_id),
    "sequenceId": @json.to_json(self.sequence_id),
    "released": Json::boolean(self.released),
  }
  match self.edge_descriptor {
    Some(value) => fields.set("edgeDescriptor", Json::string(value))
    None => ()
  }
  match self.trajectory {
    Some(value) => fields.set("trajectory", value.to_json())
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RobotPosition {
  x : Double
  y : Double
  theta : Double
  map_id : String
  localized : Bool
  localization_score : Double?
  deviation_range : Double?
}

///|
fn parse_robot_position(value : Json) -> RobotPosition raise VdaFailure {
  let theta = model_required_number(value, "theta")
  if theta < -3.1416 || theta > 3.1416 {
    refuse(InvalidField("theta"))
  }
  let localization_score = match
    model_optional_number(value, "localizationScore") {
    Some(score) if score >= 0.0 && score <= 1.0 => Some(score)
    Some(_) => refuse(InvalidField("localizationScore"))
    None => None
  }
  {
    x: model_required_number(value, "x"),
    y: model_required_number(value, "y"),
    theta,
    map_id: model_required_nonempty_string(value, "mapId"),
    localized: model_required_bool(value, "localized"),
    localization_score,
    deviation_range: model_optional_nonnegative_number(value, "deviationRange"),
  }
}

///|
pub fn RobotPosition::from_json(
  value : Json,
) -> Result[RobotPosition, VdaError] {
  vda_result(() => parse_robot_position(value))
}

///|
pub fn RobotPosition::to_json(self : RobotPosition) -> Json {
  let fields : Map[String, Json] = {
    "x": number_json(self.x),
    "y": number_json(self.y),
    "theta": number_json(self.theta),
    "mapId": Json::string(self.map_id),
    "localized": Json::boolean(self.localized),
  }
  match self.localization_score {
    Some(value) => fields.set("localizationScore", number_json(value))
    None => ()
  }
  match self.deviation_range {
    Some(value) => fields.set("deviationRange", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RobotVelocity {
  vx : Double?
  vy : Double?
  omega : Double?
}

///|
fn parse_robot_velocity(value : Json) -> RobotVelocity raise VdaFailure {
  {
    vx: model_optional_number(value, "vx"),
    vy: model_optional_number(value, "vy"),
    omega: model_optional_number(value, "omega"),
  }
}

///|
pub fn RobotVelocity::to_json(self : RobotVelocity) -> Json {
  let fields : Map[String, Json] = Map([])
  match self.vx {
    Some(value) => fields.set("vx", number_json(value))
    None => ()
  }
  match self.vy {
    Some(value) => fields.set("vy", number_json(value))
    None => ()
  }
  match self.omega {
    Some(value) => fields.set("omega", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RobotLoad {
  load_id : String
  load_type : String?
  load_position : String?
  weight : Double?
}

///|
fn parse_robot_load(value : Json) -> RobotLoad raise VdaFailure {
  {
    load_id: model_required_string(value, "loadId"),
    load_type: model_optional_string(value, "loadType"),
    load_position: model_optional_string(value, "loadPosition"),
    weight: model_optional_nonnegative_number(value, "weight"),
  }
}

///|
pub fn RobotLoad::to_json(self : RobotLoad) -> Json {
  let fields : Map[String, Json] = { "loadId": Json::string(self.load_id) }
  match self.load_type {
    Some(value) => fields.set("loadType", Json::string(value))
    None => ()
  }
  match self.load_position {
    Some(value) => fields.set("loadPosition", Json::string(value))
    None => ()
  }
  match self.weight {
    Some(value) => fields.set("weight", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActionState {
  action_id : String
  action_type : String?
  action_descriptor : String?
  status : ActionStatus
  result : String?
}

///|
fn parse_action_state(value : Json) -> ActionState raise VdaFailure {
  let status_text = model_required_string(value, "actionStatus")
  let status = match ActionStatus::parse(status_text) {
    Some(status) => status
    None => refuse(InvalidField("actionStatus"))
  }
  {
    action_id: model_required_nonempty_string(value, "actionId"),
    action_type: model_optional_string(value, "actionType"),
    action_descriptor: model_optional_string(value, "actionDescriptor"),
    status,
    result: model_optional_string(value, "actionResult"),
  }
}

///|
pub fn ActionState::to_json(self : ActionState) -> Json {
  let fields : Map[String, Json] = {
    "actionId": Json::string(self.action_id),
    "actionStatus": Json::string(status_name(self.status)),
  }
  match self.action_type {
    Some(value) => fields.set("actionType", Json::string(value))
    None => ()
  }
  match self.action_descriptor {
    Some(value) => fields.set("actionDescriptor", Json::string(value))
    None => ()
  }
  match self.result {
    Some(value) => fields.set("actionResult", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct PowerSupply {
  state_of_charge : Double
  battery_voltage : Double?
  battery_current : Double?
  battery_health : UInt32?
  charging : Bool
  range : UInt32?
}

///|
fn parse_power_supply(value : Json) -> PowerSupply raise VdaFailure {
  let charge = model_required_number(value, "stateOfCharge")
  if charge < 0.0 || charge > 100.0 {
    refuse(InvalidField("stateOfCharge"))
  }
  let health = model_optional_uint32(value, "batteryHealth")
  match health {
    Some(number) if number > 100U => refuse(InvalidField("batteryHealth"))
    _ => ()
  }
  {
    state_of_charge: charge,
    battery_voltage: model_optional_number(value, "batteryVoltage"),
    battery_current: model_optional_number(value, "batteryCurrent"),
    battery_health: health,
    charging: model_required_bool(value, "charging"),
    range: model_optional_uint32(value, "range"),
  }
}

///|
pub fn PowerSupply::to_json(self : PowerSupply) -> Json {
  let fields : Map[String, Json] = {
    "stateOfCharge": number_json(self.state_of_charge),
    "charging": Json::boolean(self.charging),
  }
  match self.battery_voltage {
    Some(value) => fields.set("batteryVoltage", number_json(value))
    None => ()
  }
  match self.battery_current {
    Some(value) => fields.set("batteryCurrent", number_json(value))
    None => ()
  }
  match self.battery_health {
    Some(value) => fields.set("batteryHealth", @json.to_json(value))
    None => ()
  }
  match self.range {
    Some(value) => fields.set("range", @json.to_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ErrorLevel {
  Warning
  Urgent
  Critical
  Fatal
}

///|
fn error_level(value : String) -> ErrorLevel raise VdaFailure {
  match value {
    "WARNING" => Warning
    "URGENT" => Urgent
    "CRITICAL" => Critical
    "FATAL" => Fatal
    _ => refuse(InvalidField("errorLevel"))
  }
}

///|
fn error_level_name(value : ErrorLevel) -> String {
  match value {
    Warning => "WARNING"
    Urgent => "URGENT"
    Critical => "CRITICAL"
    Fatal => "FATAL"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ErrorReference {
  key : String
  value : String
}

///|
fn parse_error_reference(value : Json) -> ErrorReference raise VdaFailure {
  {
    key: model_required_nonempty_string(value, "referenceKey"),
    value: model_required_string(value, "referenceValue"),
  }
}

///|
pub fn ErrorReference::to_json(self : ErrorReference) -> Json {
  Json::object({
    "referenceKey": Json::string(self.key),
    "referenceValue": Json::string(self.value),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RobotError {
  error_type : String
  level : ErrorLevel
  description : String?
  hint : String?
  references : Array[ErrorReference]
}

///|
fn parse_robot_error(value : Json) -> RobotError raise VdaFailure {
  let references = []
  for item in model_optional_array(value, "errorReferences") {
    references.push(parse_error_reference(item))
  }
  {
    error_type: model_required_nonempty_string(value, "errorType"),
    level: error_level(model_required_string(value, "errorLevel")),
    description: model_optional_string(value, "errorDescription"),
    hint: model_optional_string(value, "errorHint"),
    references,
  }
}

///|
pub fn RobotError::to_json(self : RobotError) -> Json {
  let fields : Map[String, Json] = {
    "errorType": Json::string(self.error_type),
    "errorLevel": Json::string(error_level_name(self.level)),
  }
  match self.description {
    Some(value) => fields.set("errorDescription", Json::string(value))
    None => ()
  }
  match self.hint {
    Some(value) => fields.set("errorHint", Json::string(value))
    None => ()
  }
  if !self.references.is_empty() {
    fields.set(
      "errorReferences",
      Json::array(self.references.map(fn(item) { item.to_json() })),
    )
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum EmergencyStop {
  NoStop
  Manual
  Remote
}

///|
fn parse_emergency_stop(value : String) -> EmergencyStop raise VdaFailure {
  match value {
    "NONE" => NoStop
    "MANUAL" => Manual
    "REMOTE" => Remote
    _ => refuse(InvalidField("activeEmergencyStop"))
  }
}

///|
fn emergency_stop_name(value : EmergencyStop) -> String {
  match value {
    NoStop => "NONE"
    Manual => "MANUAL"
    Remote => "REMOTE"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SafetyState {
  active_emergency_stop : EmergencyStop
  field_violation : Bool
}

///|
fn parse_safety_state(value : Json) -> SafetyState raise VdaFailure {
  {
    active_emergency_stop: parse_emergency_stop(
      model_required_string(value, "activeEmergencyStop"),
    ),
    field_violation: model_required_bool(value, "fieldViolation"),
  }
}

///|
pub fn SafetyState::to_json(self : SafetyState) -> Json {
  Json::object({
    "activeEmergencyStop": Json::string(
      emergency_stop_name(self.active_emergency_stop),
    ),
    "fieldViolation": Json::boolean(self.field_violation),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RobotStateMessage {
  header : ProtocolHeader
  order_id : String
  order_update_id : UInt32
  last_node_id : String
  last_node_sequence_id : UInt32
  node_states : Array[NodeTraversalState]
  edge_states : Array[EdgeTraversalState]
  driving : Bool
  paused : Bool
  new_base_request : Bool
  mobile_robot_position : RobotPosition?
  velocity : RobotVelocity?
  loads : Array[RobotLoad]
  distance_since_last_node : Double?
  action_states : Array[ActionState]
  instant_action_states : Array[ActionState]
  power_supply : PowerSupply
  operating_mode : String
  errors : Array[RobotError]
  safety_state : SafetyState
}

///|
fn validate_action_states(
  states : Array[ActionState],
  name : String,
) -> Unit raise VdaFailure {
  let seen : Map[String, Unit] = Map([])
  for state in states {
    if state.action_id.is_empty() {
      refuse(InvalidField(name))
    }
    if seen.contains(state.action_id) {
      refuse(InvalidField(name))
    }
    seen.set(state.action_id, ())
  }
}

///|
fn validate_traversal_states(
  state : RobotStateMessage,
) -> Unit raise VdaFailure {
  let nodes = state.node_states
  let edges = state.edge_states
  if !nodes.is_empty() &&
    edges.length() != nodes.length() &&
    edges.length() != nodes.length() - 1 {
    refuse(InvalidField("nodeStates"))
  }
  if nodes.is_empty() && !edges.is_empty() {
    refuse(InvalidField("edgeStates"))
  }
  if !nodes.is_empty() {
    let first_sequence = nodes[0].sequence_id
    let mut horizon_seen = false
    for index in 0..<nodes.length() {
      let node = nodes[index]
      let expected : UInt32 = first_sequence + (index * 2).reinterpret_as_uint()
      if node.sequence_id != expected {
        refuse(InvalidField("nodeStates"))
      }
      if node.released {
        if horizon_seen {
          refuse(InvalidField("nodeStates"))
        }
      } else {
        horizon_seen = true
      }
      if index < edges.length() {
        let edge = edges[index]
        let expected : UInt32 = first_sequence +
          (index * 2 + 1).reinterpret_as_uint()
        if edge.sequence_id != expected {
          refuse(InvalidField("edgeStates"))
        }
        if edge.released {
          if horizon_seen {
            refuse(InvalidField("edgeStates"))
          }
        } else {
          horizon_seen = true
        }
      }
    }
  }
}

///|
fn validate_robot_state(state : RobotStateMessage) -> Unit raise VdaFailure {
  validate_traversal_states(state)
  validate_action_states(state.action_states, "actionStates")
  validate_action_states(state.instant_action_states, "instantActionStates")
  if state.operating_mode.is_empty() {
    refuse(InvalidField("operatingMode"))
  }
  match OperatingMode::parse(state.operating_mode) {
    Some(_) => ()
    None => refuse(InvalidField("operatingMode"))
  }
  if state.driving &&
    (
      state.paused ||
      state.safety_state.field_violation ||
      state.safety_state.active_emergency_stop != EmergencyStop::NoStop
    ) {
    refuse(InvalidField("driving"))
  }
  match state.distance_since_last_node {
    Some(value) if value < 0.0 => refuse(InvalidField("distanceSinceLastNode"))
    _ => ()
  }
}

///|
fn parse_robot_state(
  value : Json,
  limits : ProtocolLimits,
) -> RobotStateMessage raise VdaFailure {
  let header = match ProtocolHeader::from_json(value, limits~) {
    Ok(header) => header
    Err(error) => refuse(error)
  }
  let node_states = []
  for item in model_required_array(value, "nodeStates") {
    node_states.push(parse_node_traversal_state(item))
  }
  let edge_states = []
  for item in model_required_array(value, "edgeStates") {
    edge_states.push(parse_edge_traversal_state(item))
  }
  let action_states = []
  for item in model_required_array(value, "actionStates") {
    action_states.push(parse_action_state(item))
  }
  let instant_action_states = []
  for item in model_required_array(value, "instantActionStates") {
    instant_action_states.push(parse_action_state(item))
  }
  let loads = []
  for item in model_optional_array(value, "loads") {
    loads.push(parse_robot_load(item))
  }
  let errors = []
  for item in model_required_array(value, "errors") {
    errors.push(parse_robot_error(item))
  }
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("state"))
  }
  let position = match fields.get("mobileRobotPosition") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_robot_position(field))
  }
  let velocity = match fields.get("velocity") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_robot_velocity(field))
  }
  let state = {
    header,
    order_id: model_required_string(value, "orderId"),
    order_update_id: model_required_uint32(value, "orderUpdateId"),
    last_node_id: model_required_string(value, "lastNodeId"),
    last_node_sequence_id: model_required_uint32(value, "lastNodeSequenceId"),
    node_states,
    edge_states,
    driving: model_required_bool(value, "driving"),
    paused: model_optional_bool(value, "paused").unwrap_or(false),
    new_base_request: model_optional_bool(value, "newBaseRequest").unwrap_or(
      false,
    ),
    mobile_robot_position: position,
    velocity,
    loads,
    distance_since_last_node: model_optional_nonnegative_number(
      value, "distanceSinceLastNode",
    ),
    action_states,
    instant_action_states,
    power_supply: parse_power_supply(model_field(value, "powerSupply")),
    operating_mode: {
      let mode = model_required_nonempty_string(value, "operatingMode")
      match OperatingMode::parse(mode) {
        Some(_) => mode
        None => refuse(InvalidField("operatingMode"))
      }
    },
    errors,
    safety_state: parse_safety_state(model_field(value, "safetyState")),
  }
  validate_robot_state(state)
  state
}

///|
pub fn RobotStateMessage::new(
  header : ProtocolHeader,
  order_id : String,
  order_update_id : UInt32,
  last_node_id : String,
  last_node_sequence_id : UInt32,
  node_states : Array[NodeTraversalState],
  edge_states : Array[EdgeTraversalState],
  driving : Bool,
  paused : Bool,
  new_base_request : Bool,
  mobile_robot_position : RobotPosition?,
  velocity : RobotVelocity?,
  loads : Array[RobotLoad],
  distance_since_last_node : Double?,
  action_states : Array[ActionState],
  instant_action_states : Array[ActionState],
  power_supply : PowerSupply,
  operating_mode : String,
  errors : Array[RobotError],
  safety_state : SafetyState,
) -> Result[RobotStateMessage, VdaError] {
  vda_result(() => {
    let state = {
      header,
      order_id,
      order_update_id,
      last_node_id,
      last_node_sequence_id,
      node_states,
      edge_states,
      driving,
      paused,
      new_base_request,
      mobile_robot_position,
      velocity,
      loads,
      distance_since_last_node,
      action_states,
      instant_action_states,
      power_supply,
      operating_mode,
      errors,
      safety_state,
    }
    validate_robot_state(state)
    state
  })
}

///|
pub fn RobotStateMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[RobotStateMessage, VdaError] {
  vda_result(() => parse_robot_state(value, limits))
}

///|
pub fn RobotStateMessage::to_json(self : RobotStateMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set("orderId", Json::string(self.order_id))
  fields.set("orderUpdateId", @json.to_json(self.order_update_id))
  fields.set("lastNodeId", Json::string(self.last_node_id))
  fields.set("lastNodeSequenceId", @json.to_json(self.last_node_sequence_id))
  fields.set(
    "nodeStates",
    Json::array(self.node_states.map(fn(node) { node.to_json() })),
  )
  fields.set(
    "edgeStates",
    Json::array(self.edge_states.map(fn(edge) { edge.to_json() })),
  )
  fields.set("driving", Json::boolean(self.driving))
  fields.set("paused", Json::boolean(self.paused))
  fields.set("newBaseRequest", Json::boolean(self.new_base_request))
  match self.mobile_robot_position {
    Some(position) => fields.set("mobileRobotPosition", position.to_json())
    None => ()
  }
  match self.velocity {
    Some(velocity) => fields.set("velocity", velocity.to_json())
    None => ()
  }
  if !self.loads.is_empty() {
    fields.set(
      "loads",
      Json::array(self.loads.map(fn(load) { load.to_json() })),
    )
  }
  match self.distance_since_last_node {
    Some(value) => fields.set("distanceSinceLastNode", number_json(value))
    None => ()
  }
  fields.set(
    "actionStates",
    Json::array(self.action_states.map(fn(state) { state.to_json() })),
  )
  fields.set(
    "instantActionStates",
    Json::array(self.instant_action_states.map(fn(state) { state.to_json() })),
  )
  fields.set("powerSupply", self.power_supply.to_json())
  fields.set("operatingMode", Json::string(self.operating_mode))
  fields.set(
    "errors",
    Json::array(self.errors.map(fn(error) { error.to_json() })),
  )
  fields.set("safetyState", self.safety_state.to_json())
  Json::object(fields)
}

///|
pub fn RobotStateMessage::validate(
  self : RobotStateMessage,
) -> Result[Unit, VdaError] {
  vda_result(() => validate_robot_state(self))
}
