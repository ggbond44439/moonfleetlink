///|
#derive(Eq, @debug.Debug)
pub(all) struct PlannedPath {
  trajectory : Trajectory
  traversed_nodes : Array[String]
}

///|
fn parse_planned_path(value : Json) -> PlannedPath raise VdaFailure {
  let traversed_nodes = []
  for item in model_optional_array(value, "traversedNodes") {
    match item {
      Json::String(text) => traversed_nodes.push(text)
      _ => refuse(InvalidField("traversedNodes"))
    }
  }
  {
    trajectory: parse_trajectory(model_field(value, "trajectory")),
    traversed_nodes,
  }
}

///|
pub fn PlannedPath::to_json(self : PlannedPath) -> Json {
  Json::object({
    "trajectory": self.trajectory.to_json(),
    "traversedNodes": Json::array(
      self.traversed_nodes.map(fn(node) { Json::string(node) }),
    ),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct IntermediateWaypoint {
  x : Double
  y : Double
  theta : Double?
  eta : String
}

///|
fn parse_intermediate_waypoint(
  value : Json,
) -> IntermediateWaypoint raise VdaFailure {
  let theta = model_optional_number(value, "theta")
  match theta {
    Some(angle) if angle < -3.1416 || angle > 3.1416 =>
      refuse(InvalidField("theta"))
    _ => ()
  }
  let eta = model_required_string(value, "eta")
  match validate_vda_timestamp(eta) {
    Ok(_) => ()
    Err(_) => refuse(InvalidField("eta"))
  }
  {
    x: model_required_number(value, "x"),
    y: model_required_number(value, "y"),
    theta,
    eta,
  }
}

///|
pub fn IntermediateWaypoint::to_json(self : IntermediateWaypoint) -> Json {
  let fields : Map[String, Json] = {
    "x": number_json(self.x),
    "y": number_json(self.y),
    "eta": Json::string(self.eta),
  }
  match self.theta {
    Some(value) => fields.set("theta", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct IntermediatePath {
  polyline : Array[IntermediateWaypoint]
}

///|
fn parse_intermediate_path(value : Json) -> IntermediatePath raise VdaFailure {
  let polyline = []
  let mut previous_eta = ""
  for item in model_required_array(value, "polyline") {
    let waypoint = parse_intermediate_waypoint(item)
    if !previous_eta.is_empty() && waypoint.eta < previous_eta {
      refuse(InvalidField("polyline"))
    }
    previous_eta = waypoint.eta
    polyline.push(waypoint)
  }
  if polyline.is_empty() {
    refuse(InvalidField("polyline"))
  }
  { polyline, }
}

///|
pub fn IntermediatePath::to_json(self : IntermediatePath) -> Json {
  Json::object({
    "polyline": Json::array(self.polyline.map(fn(point) { point.to_json() })),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VisualizationMessage {
  header : ProtocolHeader
  reference_state_header_id : UInt32
  planned_path : PlannedPath?
  intermediate_path : IntermediatePath?
  mobile_robot_position : RobotPosition?
  velocity : RobotVelocity?
}

///|
fn parse_visualization(
  value : Json,
  limits : ProtocolLimits,
) -> VisualizationMessage raise VdaFailure {
  let header = match ProtocolHeader::from_json(value, limits~) {
    Ok(header) => header
    Err(error) => refuse(error)
  }
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("visualization"))
  }
  let planned_path = match fields.get("plannedPath") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_planned_path(field))
  }
  let intermediate_path = match fields.get("intermediatePath") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_intermediate_path(field))
  }
  let position = match fields.get("mobileRobotPosition") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_robot_position(field))
  }
  let velocity = match fields.get("velocity") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_robot_velocity(field))
  }
  {
    header,
    reference_state_header_id: model_required_uint32(
      value, "referenceStateHeaderId",
    ),
    planned_path,
    intermediate_path,
    mobile_robot_position: position,
    velocity,
  }
}

///|
pub fn VisualizationMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[VisualizationMessage, VdaError] {
  vda_result(() => parse_visualization(value, limits))
}

///|
pub fn VisualizationMessage::to_json(self : VisualizationMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set(
    "referenceStateHeaderId",
    @json.to_json(self.reference_state_header_id),
  )
  match self.planned_path {
    Some(path) => fields.set("plannedPath", path.to_json())
    None => ()
  }
  match self.intermediate_path {
    Some(path) => fields.set("intermediatePath", path.to_json())
    None => ()
  }
  match self.mobile_robot_position {
    Some(position) => fields.set("mobileRobotPosition", position.to_json())
    None => ()
  }
  match self.velocity {
    Some(velocity) => fields.set("velocity", velocity.to_json())
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum VisualizationError {
  NoReferenceState
  ReferenceMismatch(UInt32, UInt32)
  IdentityMismatch(String, String)
}

///|
pub fn VisualizationError::message(self : VisualizationError) -> String {
  match self {
    NoReferenceState =>
      "a state message must be tracked before visualization updates"
    ReferenceMismatch(expected, actual) =>
      "visualization references state \{actual}, latest state is \{expected}"
    IdentityMismatch(expected, actual) =>
      "visualization robot identity '\{actual}' does not match state '\{expected}'"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VisualizationView {
  state_header_id : UInt32
  order_id : String
  planned_path : PlannedPath?
  intermediate_path : IntermediatePath?
  mobile_robot_position : RobotPosition?
  velocity : RobotVelocity?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VisualizationTracker {
  mut latest_state : RobotStateMessage?
  mut last_visualization_header_id : UInt32?
}

///|
pub fn VisualizationTracker::new() -> VisualizationTracker {
  { latest_state: None, last_visualization_header_id: None, }
}

///|
pub fn VisualizationTracker::update_state(
  self : VisualizationTracker,
  state : RobotStateMessage,
) -> Unit {
  self.latest_state = Some(state)
}

///|
fn robot_identity_text(header : ProtocolHeader) -> String {
  "\{header.identity.manufacturer}/\{header.identity.serial_number}"
}

///|
pub fn VisualizationTracker::apply_visualization(
  self : VisualizationTracker,
  visualization : VisualizationMessage,
) -> Result[VisualizationView, VisualizationError] {
  let state = match self.latest_state {
    Some(state) => state
    None => return Err(NoReferenceState)
  }
  if visualization.reference_state_header_id != state.header.header_id {
    return Err(
      ReferenceMismatch(
        state.header.header_id,
        visualization.reference_state_header_id,
      ),
    )
  }
  let expected_identity = robot_identity_text(state.header)
  let actual_identity = robot_identity_text(visualization.header)
  if expected_identity != actual_identity {
    return Err(IdentityMismatch(expected_identity, actual_identity))
  }
  let position = match visualization.mobile_robot_position {
    Some(position) => Some(position)
    None => state.mobile_robot_position
  }
  let velocity = match visualization.velocity {
    Some(velocity) => Some(velocity)
    None => state.velocity
  }
  self.last_visualization_header_id = Some(visualization.header.header_id)
  Ok({
    state_header_id: state.header.header_id,
    order_id: state.order_id,
    planned_path: visualization.planned_path,
    intermediate_path: visualization.intermediate_path,
    mobile_robot_position: position,
    velocity,
  })
}

///|
pub fn VisualizationTracker::latest_state_header_id(
  self : VisualizationTracker,
) -> UInt32? {
  match self.latest_state {
    Some(state) => Some(state.header.header_id)
    None => None
  }
}

///|
pub fn VisualizationTracker::last_visualization_header_id(
  self : VisualizationTracker,
) -> UInt32? {
  self.last_visualization_header_id
}
