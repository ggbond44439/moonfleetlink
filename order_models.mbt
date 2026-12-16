///|
#derive(Eq, @debug.Debug)
pub(all) enum BlockingType {
  NoBlocking
  Single
  Soft
  Hard
}

///|
fn parse_blocking_type(value : String) -> BlockingType raise VdaFailure {
  match value {
    "NONE" => NoBlocking
    "SINGLE" => Single
    "SOFT" => Soft
    "HARD" => Hard
    _ => refuse(InvalidField("blockingType"))
  }
}

///|
fn blocking_type_name(value : BlockingType) -> String {
  match value {
    NoBlocking => "NONE"
    Single => "SINGLE"
    Soft => "SOFT"
    Hard => "HARD"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActionParameter {
  key : String
  value : Json
}

///|
fn parse_action_parameter(value : Json) -> ActionParameter raise VdaFailure {
  let key = model_required_nonempty_string(value, "key")
  let parameter_value = model_field(value, "value")
  match parameter_value {
    Json::Null => refuse(InvalidField("value"))
    _ => ()
  }
  { key, value: parameter_value, }
}

///|
pub fn ActionParameter::from_json(
  value : Json,
) -> Result[ActionParameter, VdaError] {
  vda_result(() => parse_action_parameter(value))
}

///|
pub fn ActionParameter::to_json(self : ActionParameter) -> Json {
  Json::object({ "key": Json::string(self.key), "value": self.value })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VdaAction {
  action_type : String
  action_id : String
  action_descriptor : String?
  blocking_type : BlockingType
  action_parameters : Array[ActionParameter]
  retriable : Bool
}

///|
fn parse_vda_action(value : Json) -> VdaAction raise VdaFailure {
  let parameters = []
  let seen : Map[String, Unit] = Map([])
  for item in model_optional_array(value, "actionParameters") {
    let parameter = parse_action_parameter(item)
    if seen.contains(parameter.key) {
      refuse(InvalidField("actionParameters"))
    }
    seen.set(parameter.key, ())
    parameters.push(parameter)
  }
  {
    action_type: model_required_nonempty_string(value, "actionType"),
    action_id: model_required_nonempty_string(value, "actionId"),
    action_descriptor: model_optional_string(value, "actionDescriptor"),
    blocking_type: parse_blocking_type(
      model_required_string(value, "blockingType"),
    ),
    action_parameters: parameters,
    retriable: model_optional_bool(value, "retriable").unwrap_or(false),
  }
}

///|
pub fn VdaAction::from_json(value : Json) -> Result[VdaAction, VdaError] {
  vda_result(() => parse_vda_action(value))
}

///|
pub fn VdaAction::to_json(self : VdaAction) -> Json {
  let fields : Map[String, Json] = {
    "actionType": Json::string(self.action_type),
    "actionId": Json::string(self.action_id),
    "blockingType": Json::string(blocking_type_name(self.blocking_type)),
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
#derive(Eq, @debug.Debug)
pub(all) struct AllowedDeviationXY {
  a : Double
  b : Double
  theta : Double
}

///|
fn parse_allowed_deviation_xy(
  value : Json,
) -> AllowedDeviationXY raise VdaFailure {
  let a = model_required_nonnegative_number(value, "a")
  let b = model_required_nonnegative_number(value, "b")
  let theta = model_required_number(value, "theta")
  if theta < -3.1416 || theta > 3.1416 {
    refuse(InvalidField("theta"))
  }
  { a, b, theta, }
}

///|
pub fn AllowedDeviationXY::to_json(self : AllowedDeviationXY) -> Json {
  Json::object({
    "a": number_json(self.a),
    "b": number_json(self.b),
    "theta": number_json(self.theta),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct NodePosition {
  x : Double
  y : Double
  theta : Double?
  allowed_deviation_xy : AllowedDeviationXY?
  allowed_deviation_theta : Double?
  map_id : String
}

///|
fn parse_node_position(value : Json) -> NodePosition raise VdaFailure {
  let theta = model_optional_number(value, "theta")
  match theta {
    Some(angle) if angle < -3.1416 || angle > 3.1416 =>
      refuse(InvalidField("theta"))
    _ => ()
  }
  let deviation = match model_optional_number(value, "allowedDeviationTheta") {
    Some(angle) if angle >= 0.0 && angle <= 3.1416 => Some(angle)
    Some(_) => refuse(InvalidField("allowedDeviationTheta"))
    None => None
  }
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("nodePosition"))
  }
  let allowed_deviation_xy = match fields.get("allowedDeviationXY") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_allowed_deviation_xy(field))
  }
  {
    x: model_required_number(value, "x"),
    y: model_required_number(value, "y"),
    theta,
    allowed_deviation_xy,
    allowed_deviation_theta: deviation,
    map_id: model_required_nonempty_string(value, "mapId"),
  }
}

///|
pub fn NodePosition::from_json(value : Json) -> Result[NodePosition, VdaError] {
  vda_result(() => parse_node_position(value))
}

///|
pub fn NodePosition::to_json(self : NodePosition) -> Json {
  let fields : Map[String, Json] = {
    "x": number_json(self.x),
    "y": number_json(self.y),
    "mapId": Json::string(self.map_id),
  }
  match self.theta {
    Some(value) => fields.set("theta", number_json(value))
    None => ()
  }
  match self.allowed_deviation_xy {
    Some(value) => fields.set("allowedDeviationXY", value.to_json())
    None => ()
  }
  match self.allowed_deviation_theta {
    Some(value) => fields.set("allowedDeviationTheta", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ControlPoint {
  x : Double
  y : Double
  weight : Double
}

///|
fn parse_control_point(value : Json) -> ControlPoint raise VdaFailure {
  let weight = model_optional_number(value, "weight").unwrap_or(1.0)
  if weight <= 0.0 {
    refuse(InvalidField("weight"))
  }
  {
    x: model_required_number(value, "x"),
    y: model_required_number(value, "y"),
    weight,
  }
}

///|
pub fn ControlPoint::to_json(self : ControlPoint) -> Json {
  Json::object({
    "x": number_json(self.x),
    "y": number_json(self.y),
    "weight": number_json(self.weight),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Trajectory {
  degree : UInt32
  knot_vector : Array[Double]?
  control_points : Array[ControlPoint]
}

///|
fn parse_optional_number_array(
  value : Json,
  name : String,
) -> Array[Double]? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => None
    Some(Json::Array(items)) => {
      let values = []
      for item in items {
        match item {
          Json::Number(number, ..) => values.push(number)
          _ => refuse(InvalidField(name))
        }
      }
      Some(values)
    }
    Some(_) => refuse(InvalidField(name))
  }
}

///|
fn parse_trajectory(value : Json) -> Trajectory raise VdaFailure {
  let degree = model_optional_uint32(value, "degree").unwrap_or(1U)
  if degree == 0U {
    refuse(InvalidField("degree"))
  }
  let control_points = []
  for item in model_required_array(value, "controlPoints") {
    control_points.push(parse_control_point(item))
  }
  let knot_vector = parse_optional_number_array(value, "knotVector")
  let trajectory = { degree, knot_vector, control_points, }
  validate_trajectory(trajectory) catch {
    Failure(error) => refuse(error)
  }
  trajectory
}

///|
fn validate_trajectory(trajectory : Trajectory) -> Unit raise VdaFailure {
  if trajectory.control_points.length() <
    trajectory.degree.reinterpret_as_int() + 1 {
    refuse(InvalidField("controlPoints"))
  }
  match trajectory.knot_vector {
    None => ()
    Some(knots) => {
      if knots.length() !=
        trajectory.control_points.length() +
        trajectory.degree.reinterpret_as_int() +
        1 {
        refuse(InvalidField("knotVector"))
      }
      let mut previous = -1.0
      for knot in knots {
        if knot < 0.0 || knot > 1.0 || knot < previous {
          refuse(InvalidField("knotVector"))
        }
        previous = knot
      }
    }
  }
}

///|
pub fn Trajectory::from_json(value : Json) -> Result[Trajectory, VdaError] {
  vda_result(() => parse_trajectory(value))
}

///|
pub fn Trajectory::to_json(self : Trajectory) -> Json {
  let fields : Map[String, Json] = {
    "degree": @json.to_json(self.degree),
    "controlPoints": Json::array(
      self.control_points.map(fn(point) { point.to_json() }),
    ),
  }
  match self.knot_vector {
    Some(values) =>
      fields.set(
        "knotVector",
        Json::array(values.map(fn(value) { number_json(value) })),
      )
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum CorridorReferencePoint {
  KinematicCenter
  Contour
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum CorridorReleaseLossBehavior {
  Stop
  Return
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Corridor {
  left_width : Double
  right_width : Double
  corridor_reference_point : CorridorReferencePoint?
  release_required : Bool
  release_loss_behavior : CorridorReleaseLossBehavior
}

///|
fn parse_corridor(value : Json) -> Corridor raise VdaFailure {
  let reference = match model_optional_string(value, "corridorReferencePoint") {
    Some("KINEMATIC_CENTER") => Some(KinematicCenter)
    Some("CONTOUR") => Some(Contour)
    Some(_) => refuse(InvalidField("corridorReferencePoint"))
    None => None
  }
  let loss = match model_optional_string(value, "releaseLossBehavior") {
    Some("STOP") | None => CorridorReleaseLossBehavior::Stop
    Some("RETURN") => Return
    Some(_) => refuse(InvalidField("releaseLossBehavior"))
  }
  {
    left_width: model_required_nonnegative_number(value, "leftWidth"),
    right_width: model_required_nonnegative_number(value, "rightWidth"),
    corridor_reference_point: reference,
    release_required: model_optional_bool(value, "releaseRequired").unwrap_or(
      false,
    ),
    release_loss_behavior: loss,
  }
}

///|
pub fn Corridor::to_json(self : Corridor) -> Json {
  let fields : Map[String, Json] = {
    "leftWidth": number_json(self.left_width),
    "rightWidth": number_json(self.right_width),
    "releaseRequired": Json::boolean(self.release_required),
    "releaseLossBehavior": Json::string(
      match self.release_loss_behavior {
        CorridorReleaseLossBehavior::Stop => "STOP"
        Return => "RETURN"
      },
    ),
  }
  match self.corridor_reference_point {
    Some(value) =>
      fields.set(
        "corridorReferencePoint",
        Json::string(
          match value {
            KinematicCenter => "KINEMATIC_CENTER"
            Contour => "CONTOUR"
          },
        ),
      )
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum EdgeOrientationType {
  Global
  Tangential
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct OrderNode {
  node_id : String
  sequence_id : UInt32
  node_descriptor : String?
  released : Bool
  position : NodePosition?
  actions : Array[VdaAction]
}

///|
fn parse_order_node(value : Json) -> OrderNode raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("node"))
  }
  let position = match fields.get("nodePosition") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_node_position(field))
  }
  let actions = []
  for item in model_required_array(value, "actions") {
    actions.push(parse_vda_action(item))
  }
  {
    node_id: model_required_nonempty_string(value, "nodeId"),
    sequence_id: model_required_uint32(value, "sequenceId"),
    node_descriptor: model_optional_string(value, "nodeDescriptor"),
    released: model_required_bool(value, "released"),
    position,
    actions,
  }
}

///|
pub fn OrderNode::from_json(value : Json) -> Result[OrderNode, VdaError] {
  vda_result(() => parse_order_node(value))
}

///|
pub fn OrderNode::to_json(self : OrderNode) -> Json {
  let fields : Map[String, Json] = {
    "nodeId": Json::string(self.node_id),
    "sequenceId": @json.to_json(self.sequence_id),
    "released": Json::boolean(self.released),
    "actions": Json::array(self.actions.map(fn(action) { action.to_json() })),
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
pub(all) struct OrderEdge {
  edge_id : String
  sequence_id : UInt32
  edge_descriptor : String?
  released : Bool
  maximum_speed : Double?
  maximum_mobile_robot_height : Double?
  minimum_load_handling_device_height : Double?
  orientation : Double?
  orientation_type : EdgeOrientationType?
  direction : String?
  reach_orientation_before_entering : Bool
  maximum_rotation_speed : Double?
  trajectory : Trajectory?
  length : Double?
  corridor : Corridor?
  actions : Array[VdaAction]
}

///|
fn parse_order_edge(value : Json) -> OrderEdge raise VdaFailure {
  let orientation = model_optional_number(value, "orientation")
  match orientation {
    Some(angle) if angle < -3.1416 || angle > 3.1416 =>
      refuse(InvalidField("orientation"))
    _ => ()
  }
  let orientation_type = match model_optional_string(value, "orientationType") {
    Some("GLOBAL") => Some(Global)
    Some("TANGENTIAL") => Some(Tangential)
    Some(_) => refuse(InvalidField("orientationType"))
    None => None
  }
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("edge"))
  }
  let trajectory = match fields.get("trajectory") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_trajectory(field))
  }
  let corridor = match fields.get("corridor") {
    None | Some(Json::Null) => None
    Some(field) => Some(parse_corridor(field))
  }
  let actions = []
  for item in model_required_array(value, "actions") {
    actions.push(parse_vda_action(item))
  }
  {
    edge_id: model_required_nonempty_string(value, "edgeId"),
    sequence_id: model_required_uint32(value, "sequenceId"),
    edge_descriptor: model_optional_string(value, "edgeDescriptor"),
    released: model_required_bool(value, "released"),
    maximum_speed: model_optional_nonnegative_number(value, "maximumSpeed"),
    maximum_mobile_robot_height: model_optional_nonnegative_number(
      value, "maximumMobileRobotHeight",
    ),
    minimum_load_handling_device_height: model_optional_nonnegative_number(
      value, "minimumLoadHandlingDeviceHeight",
    ),
    orientation,
    orientation_type,
    direction: model_optional_string(value, "direction"),
    reach_orientation_before_entering: model_optional_bool(
      value, "reachOrientationBeforeEntering",
    ).unwrap_or(false),
    maximum_rotation_speed: model_optional_nonnegative_number(
      value, "maximumRotationSpeed",
    ),
    trajectory,
    length: model_optional_nonnegative_number(value, "length"),
    corridor,
    actions,
  }
}

///|
pub fn OrderEdge::from_json(value : Json) -> Result[OrderEdge, VdaError] {
  vda_result(() => parse_order_edge(value))
}

///|
pub fn OrderEdge::to_json(self : OrderEdge) -> Json {
  let fields : Map[String, Json] = {
    "edgeId": Json::string(self.edge_id),
    "sequenceId": @json.to_json(self.sequence_id),
    "released": Json::boolean(self.released),
    "actions": Json::array(self.actions.map(fn(action) { action.to_json() })),
  }
  match self.edge_descriptor {
    Some(value) => fields.set("edgeDescriptor", Json::string(value))
    None => ()
  }
  match self.maximum_speed {
    Some(value) => fields.set("maximumSpeed", number_json(value))
    None => ()
  }
  match self.maximum_mobile_robot_height {
    Some(value) => fields.set("maximumMobileRobotHeight", number_json(value))
    None => ()
  }
  match self.minimum_load_handling_device_height {
    Some(value) =>
      fields.set("minimumLoadHandlingDeviceHeight", number_json(value))
    None => ()
  }
  match self.orientation {
    Some(value) => fields.set("orientation", number_json(value))
    None => ()
  }
  match self.orientation_type {
    Some(value) =>
      fields.set(
        "orientationType",
        Json::string(
          match value {
            Global => "GLOBAL"
            Tangential => "TANGENTIAL"
          },
        ),
      )
    None => ()
  }
  match self.direction {
    Some(value) => fields.set("direction", Json::string(value))
    None => ()
  }
  fields.set(
    "reachOrientationBeforeEntering",
    Json::boolean(self.reach_orientation_before_entering),
  )
  match self.maximum_rotation_speed {
    Some(value) => fields.set("maximumRotationSpeed", number_json(value))
    None => ()
  }
  match self.trajectory {
    Some(value) => fields.set("trajectory", value.to_json())
    None => ()
  }
  match self.length {
    Some(value) => fields.set("length", number_json(value))
    None => ()
  }
  match self.corridor {
    Some(value) => fields.set("corridor", value.to_json())
    None => ()
  }
  Json::object(fields)
}
