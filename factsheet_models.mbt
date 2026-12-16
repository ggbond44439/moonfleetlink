///|
#derive(Eq, @debug.Debug)
pub(all) enum ActionScope {
  Instant
  Node
  Edge
  Zone
}

///|
fn parse_action_scope(value : String) -> ActionScope raise VdaFailure {
  match value {
    "INSTANT" => Instant
    "NODE" => Node
    "EDGE" => Edge
    "ZONE" => Zone
    _ => refuse(InvalidField("actionScopes"))
  }
}

///|
fn action_scope_name(value : ActionScope) -> String {
  match value {
    Instant => "INSTANT"
    Node => "NODE"
    Edge => "EDGE"
    Zone => "ZONE"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ParameterDataType {
  Bool
  Number
  Integer
  String
  Object
  Array
}

///|
fn parse_parameter_data_type(
  value : String,
) -> ParameterDataType raise VdaFailure {
  match value {
    "BOOL" => Bool
    "NUMBER" => Number
    "INTEGER" => Integer
    "STRING" => String
    "OBJECT" => Object
    "ARRAY" => Array
    _ => refuse(InvalidField("valueDataType"))
  }
}

///|
fn parameter_data_type_name(value : ParameterDataType) -> String {
  match value {
    Bool => "BOOL"
    Number => "NUMBER"
    Integer => "INTEGER"
    String => "STRING"
    Object => "OBJECT"
    Array => "ARRAY"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActionParameterSpec {
  key : String
  data_type : ParameterDataType
  description : String?
  optional : Bool
}

///|
fn parse_action_parameter_spec(
  value : Json,
) -> ActionParameterSpec raise VdaFailure {
  {
    key: model_required_nonempty_string(value, "key"),
    data_type: parse_parameter_data_type(
      model_required_string(value, "valueDataType"),
    ),
    description: model_optional_string(value, "description"),
    optional: model_optional_bool(value, "isOptional").unwrap_or(false),
  }
}

///|
pub fn ActionParameterSpec::to_json(self : ActionParameterSpec) -> Json {
  let fields : Map[String, Json] = {
    "key": Json::string(self.key),
    "valueDataType": Json::string(parameter_data_type_name(self.data_type)),
    "isOptional": Json::boolean(self.optional),
  }
  match self.description {
    Some(value) => fields.set("description", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct MobileRobotActionSpec {
  action_type : String
  description : String?
  scopes : Array[ActionScope]
  parameters : Array[ActionParameterSpec]
  blocking_types : Array[BlockingType]
  pause_allowed : Bool
  cancel_allowed : Bool
}

///|
fn parse_mobile_robot_action(
  value : Json,
) -> MobileRobotActionSpec raise VdaFailure {
  let scopes = []
  for item in model_required_array(value, "actionScopes") {
    match item {
      Json::String(text) => scopes.push(parse_action_scope(text))
      _ => refuse(InvalidField("actionScopes"))
    }
  }
  if scopes.is_empty() {
    refuse(InvalidField("actionScopes"))
  }
  let parameters = []
  let parameter_keys : Map[String, Unit] = Map([])
  for item in model_optional_array(value, "actionParameters") {
    let parameter = parse_action_parameter_spec(item)
    if parameter_keys.contains(parameter.key) {
      refuse(InvalidField("actionParameters"))
    }
    parameter_keys.set(parameter.key, ())
    parameters.push(parameter)
  }
  let blocking_types = []
  for item in model_optional_array(value, "blockingTypes") {
    match item {
      Json::String(text) => blocking_types.push(parse_blocking_type(text))
      _ => refuse(InvalidField("blockingTypes"))
    }
  }
  {
    action_type: model_required_nonempty_string(value, "actionType"),
    description: model_optional_string(value, "actionDescription"),
    scopes,
    parameters,
    blocking_types,
    pause_allowed: model_required_bool(value, "pauseAllowed"),
    cancel_allowed: model_required_bool(value, "cancelAllowed"),
  }
}

///|
pub fn MobileRobotActionSpec::to_json(self : MobileRobotActionSpec) -> Json {
  let fields : Map[String, Json] = {
    "actionType": Json::string(self.action_type),
    "actionScopes": Json::array(
      self.scopes.map(fn(scope) { Json::string(action_scope_name(scope)) }),
    ),
    "pauseAllowed": Json::boolean(self.pause_allowed),
    "cancelAllowed": Json::boolean(self.cancel_allowed),
  }
  match self.description {
    Some(value) => fields.set("actionDescription", Json::string(value))
    None => ()
  }
  if !self.parameters.is_empty() {
    fields.set(
      "actionParameters",
      Json::array(self.parameters.map(fn(parameter) { parameter.to_json() })),
    )
  }
  if !self.blocking_types.is_empty() {
    fields.set(
      "blockingTypes",
      Json::array(
        self.blocking_types.map(fn(blocking) {
          Json::string(blocking_type_text(blocking))
        }),
      ),
    )
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct OptionalParameterSupport {
  parameter : String
  required : Bool
  description : String?
}

///|
fn parse_optional_parameter_support(
  value : Json,
) -> OptionalParameterSupport raise VdaFailure {
  let support = model_required_string(value, "support")
  let required = match support {
    "SUPPORTED" => false
    "REQUIRED" => true
    _ => refuse(InvalidField("support"))
  }
  {
    parameter: model_required_nonempty_string(value, "parameter"),
    required,
    description: model_optional_string(value, "description"),
  }
}

///|
pub fn OptionalParameterSupport::to_json(
  self : OptionalParameterSupport,
) -> Json {
  let fields : Map[String, Json] = {
    "parameter": Json::string(self.parameter),
    "support": Json::string(
      if self.required {
        "REQUIRED"
      } else {
        "SUPPORTED"
      },
    ),
  }
  match self.description {
    Some(value) => fields.set("description", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ProtocolFeatures {
  optional_parameters : Array[OptionalParameterSupport]
  actions : Array[MobileRobotActionSpec]
}

///|
fn parse_protocol_features(value : Json) -> ProtocolFeatures raise VdaFailure {
  let optional_parameters = []
  for item in model_required_array(value, "optionalParameters") {
    optional_parameters.push(parse_optional_parameter_support(item))
  }
  let actions = []
  let action_types : Map[String, Unit] = Map([])
  for item in model_required_array(value, "mobileRobotActions") {
    let action = parse_mobile_robot_action(item)
    if action_types.contains(action.action_type) {
      refuse(InvalidField("mobileRobotActions"))
    }
    action_types.set(action.action_type, ())
    actions.push(action)
  }
  { optional_parameters, actions, }
}

///|
pub fn ProtocolFeatures::to_json(self : ProtocolFeatures) -> Json {
  Json::object({
    "optionalParameters": Json::array(
      self.optional_parameters.map(fn(item) { item.to_json() }),
    ),
    "mobileRobotActions": Json::array(
      self.actions.map(fn(action) { action.to_json() }),
    ),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct TypeSpecification {
  series_name : String
  series_description : String?
  kinematics : String
  robot_class : String
  maximum_load_mass : Double
  localization_types : Array[String]
  navigation_types : Array[String]
  supported_zones : Array[String]
}

///|
fn parse_type_specification(value : Json) -> TypeSpecification raise VdaFailure {
  let localization_types = []
  for item in model_required_array(value, "localizationTypes") {
    match item {
      Json::String(text) if !text.is_empty() => localization_types.push(text)
      _ => refuse(InvalidField("localizationTypes"))
    }
  }
  let navigation_types = []
  for item in model_required_array(value, "navigationTypes") {
    match item {
      Json::String(text) if !text.is_empty() => navigation_types.push(text)
      _ => refuse(InvalidField("navigationTypes"))
    }
  }
  let supported_zones = []
  for item in model_optional_array(value, "supportedZones") {
    match item {
      Json::String(text) => supported_zones.push(text)
      _ => refuse(InvalidField("supportedZones"))
    }
  }
  {
    series_name: model_required_nonempty_string(value, "seriesName"),
    series_description: model_optional_string(value, "seriesDescription"),
    kinematics: model_required_nonempty_string(value, "mobileRobotKinematics"),
    robot_class: model_required_nonempty_string(value, "mobileRobotClass"),
    maximum_load_mass: model_required_nonnegative_number(
      value, "maximumLoadMass",
    ),
    localization_types,
    navigation_types,
    supported_zones,
  }
}

///|
pub fn TypeSpecification::to_json(self : TypeSpecification) -> Json {
  let fields : Map[String, Json] = {
    "seriesName": Json::string(self.series_name),
    "mobileRobotKinematics": Json::string(self.kinematics),
    "mobileRobotClass": Json::string(self.robot_class),
    "maximumLoadMass": number_json(self.maximum_load_mass),
    "localizationTypes": Json::array(
      self.localization_types.map(fn(value) { Json::string(value) }),
    ),
    "navigationTypes": Json::array(
      self.navigation_types.map(fn(value) { Json::string(value) }),
    ),
  }
  match self.series_description {
    Some(value) => fields.set("seriesDescription", Json::string(value))
    None => ()
  }
  if !self.supported_zones.is_empty() {
    fields.set(
      "supportedZones",
      Json::array(self.supported_zones.map(fn(value) { Json::string(value) })),
    )
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct PhysicalParameters {
  minimum_speed : Double
  maximum_speed : Double
  minimum_angular_speed : Double?
  maximum_angular_speed : Double?
  maximum_acceleration : Double
  maximum_deceleration : Double
  minimum_height : Double
  maximum_height : Double
  width : Double
  length : Double
}

///|
fn parse_physical_parameters(
  value : Json,
) -> PhysicalParameters raise VdaFailure {
  let minimum_speed = model_required_nonnegative_number(value, "minimumSpeed")
  let maximum_speed = model_required_nonnegative_number(value, "maximumSpeed")
  if maximum_speed < minimum_speed {
    refuse(InvalidField("maximumSpeed"))
  }
  let min_angular = model_optional_nonnegative_number(
    value, "minimumAngularSpeed",
  )
  let max_angular = model_optional_nonnegative_number(
    value, "maximumAngularSpeed",
  )
  match (min_angular, max_angular) {
    (Some(min), Some(max)) if max < min =>
      refuse(InvalidField("maximumAngularSpeed"))
    _ => ()
  }
  let min_height = model_required_number(value, "minimumHeight")
  let max_height = model_required_number(value, "maximumHeight")
  if max_height < min_height {
    refuse(InvalidField("maximumHeight"))
  }
  {
    minimum_speed,
    maximum_speed,
    minimum_angular_speed: min_angular,
    maximum_angular_speed: max_angular,
    maximum_acceleration: model_required_nonnegative_number(
      value, "maximumAcceleration",
    ),
    maximum_deceleration: model_required_number(value, "maximumDeceleration"),
    minimum_height: min_height,
    maximum_height: max_height,
    width: model_required_number(value, "width"),
    length: model_required_number(value, "length"),
  }
}

///|
pub fn PhysicalParameters::to_json(self : PhysicalParameters) -> Json {
  let fields : Map[String, Json] = {
    "minimumSpeed": number_json(self.minimum_speed),
    "maximumSpeed": number_json(self.maximum_speed),
    "maximumAcceleration": number_json(self.maximum_acceleration),
    "maximumDeceleration": number_json(self.maximum_deceleration),
    "minimumHeight": number_json(self.minimum_height),
    "maximumHeight": number_json(self.maximum_height),
    "width": number_json(self.width),
    "length": number_json(self.length),
  }
  match self.minimum_angular_speed {
    Some(value) => fields.set("minimumAngularSpeed", number_json(value))
    None => ()
  }
  match self.maximum_angular_speed {
    Some(value) => fields.set("maximumAngularSpeed", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FactsheetProtocolLimits {
  maximum_message_length : UInt32?
  maximum_id_length : UInt32?
  numerical_ids_only : Bool
  maximum_order_nodes : UInt32?
  maximum_order_edges : UInt32?
  maximum_instant_actions : UInt32?
  maximum_state_action_states : UInt32?
  minimum_order_interval : Double
  minimum_state_interval : Double
  default_state_interval : Double?
  visualization_interval : Double?
}

///|
fn optional_group_uint32(
  value : Json,
  group_name : String,
  field_name : String,
) -> UInt32? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField(group_name))
  }
  match fields.get(group_name) {
    None | Some(Json::Null) => None
    Some(Json::Object(group)) =>
      match group.get(field_name) {
        None | Some(Json::Null) => None
        Some(field) => Some(model_uint32(field, field_name))
      }
    Some(_) => refuse(InvalidField(group_name))
  }
}

///|
fn parse_factsheet_protocol_limits(
  value : Json,
) -> FactsheetProtocolLimits raise VdaFailure {
  let numerical_ids_only = match value {
    Json::Object(fields) =>
      match fields.get("maximumStringLengths") {
        Some(Json::Object(lengths)) =>
          match lengths.get("idNumericalOnly") {
            None | Some(Json::Null) => false
            Some(Json::True) => true
            Some(Json::False) => false
            Some(_) => refuse(InvalidField("idNumericalOnly"))
          }
        Some(Json::Null) | None => false
        Some(_) => refuse(InvalidField("maximumStringLengths"))
      }
    _ => refuse(InvalidField("protocolLimits"))
  }
  let timing = model_field(value, "timing")
  {
    maximum_message_length: optional_group_uint32(
      value, "maximumStringLengths", "maximumMessageLength",
    ),
    maximum_id_length: optional_group_uint32(
      value, "maximumStringLengths", "maximumIdLength",
    ),
    numerical_ids_only,
    maximum_order_nodes: optional_group_uint32(
      value, "maximumArrayLengths", "order.nodes",
    ),
    maximum_order_edges: optional_group_uint32(
      value, "maximumArrayLengths", "order.edges",
    ),
    maximum_instant_actions: optional_group_uint32(
      value, "maximumArrayLengths", "instantActions",
    ),
    maximum_state_action_states: optional_group_uint32(
      value, "maximumArrayLengths", "state.actionStates",
    ),
    minimum_order_interval: model_required_nonnegative_number(
      timing, "minimumOrderInterval",
    ),
    minimum_state_interval: model_required_nonnegative_number(
      timing, "minimumStateInterval",
    ),
    default_state_interval: model_optional_nonnegative_number(
      timing, "defaultStateInterval",
    ),
    visualization_interval: model_optional_nonnegative_number(
      timing, "visualizationInterval",
    ),
  }
}

///|
pub fn FactsheetProtocolLimits::to_json(self : FactsheetProtocolLimits) -> Json {
  let strings : Map[String, Json] = {
    "idNumericalOnly": Json::boolean(self.numerical_ids_only),
  }
  match self.maximum_message_length {
    Some(value) => strings.set("maximumMessageLength", @json.to_json(value))
    None => ()
  }
  match self.maximum_id_length {
    Some(value) => strings.set("maximumIdLength", @json.to_json(value))
    None => ()
  }
  let arrays : Map[String, Json] = Map([])
  match self.maximum_order_nodes {
    Some(value) => arrays.set("order.nodes", @json.to_json(value))
    None => ()
  }
  match self.maximum_order_edges {
    Some(value) => arrays.set("order.edges", @json.to_json(value))
    None => ()
  }
  match self.maximum_instant_actions {
    Some(value) => arrays.set("instantActions", @json.to_json(value))
    None => ()
  }
  match self.maximum_state_action_states {
    Some(value) => arrays.set("state.actionStates", @json.to_json(value))
    None => ()
  }
  let timing : Map[String, Json] = {
    "minimumOrderInterval": number_json(self.minimum_order_interval),
    "minimumStateInterval": number_json(self.minimum_state_interval),
  }
  match self.default_state_interval {
    Some(value) => timing.set("defaultStateInterval", number_json(value))
    None => ()
  }
  match self.visualization_interval {
    Some(value) => timing.set("visualizationInterval", number_json(value))
    None => ()
  }
  Json::object({
    "maximumStringLengths": Json::object(strings),
    "maximumArrayLengths": Json::object(arrays),
    "timing": Json::object(timing),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LoadSet {
  set_name : String
  load_type : String
  positions : Array[String]
  maximum_weight : Double?
}

///|
fn parse_load_set(value : Json) -> LoadSet raise VdaFailure {
  let positions = []
  for item in model_optional_array(value, "loadPositions") {
    match item {
      Json::String(text) => positions.push(text)
      _ => refuse(InvalidField("loadPositions"))
    }
  }
  {
    set_name: model_required_nonempty_string(value, "setName"),
    load_type: model_required_nonempty_string(value, "loadType"),
    positions,
    maximum_weight: model_optional_nonnegative_number(value, "maximumWeight"),
  }
}

///|
pub fn LoadSet::to_json(self : LoadSet) -> Json {
  let fields : Map[String, Json] = {
    "setName": Json::string(self.set_name),
    "loadType": Json::string(self.load_type),
  }
  if !self.positions.is_empty() {
    fields.set(
      "loadPositions",
      Json::array(self.positions.map(fn(value) { Json::string(value) })),
    )
  }
  match self.maximum_weight {
    Some(value) => fields.set("maximumWeight", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LoadSpecification {
  positions : Array[String]
  load_sets : Array[LoadSet]
}

///|
fn parse_load_specification(value : Json) -> LoadSpecification raise VdaFailure {
  let positions = []
  for item in model_optional_array(value, "loadPositions") {
    match item {
      Json::String(text) => positions.push(text)
      _ => refuse(InvalidField("loadPositions"))
    }
  }
  let load_sets = []
  let names : Map[String, Unit] = Map([])
  for item in model_optional_array(value, "loadSets") {
    let set = parse_load_set(item)
    if names.contains(set.set_name) {
      refuse(InvalidField("loadSets"))
    }
    names.set(set.set_name, ())
    load_sets.push(set)
  }
  { positions, load_sets, }
}

///|
pub fn LoadSpecification::to_json(self : LoadSpecification) -> Json {
  Json::object({
    "loadPositions": Json::array(
      self.positions.map(fn(value) { Json::string(value) }),
    ),
    "loadSets": Json::array(self.load_sets.map(fn(set) { set.to_json() })),
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FactsheetMessage {
  header : ProtocolHeader
  type_specification : TypeSpecification
  physical_parameters : PhysicalParameters
  protocol_limits : FactsheetProtocolLimits
  protocol_features : ProtocolFeatures
  mobile_robot_geometry : Json
  load_specification : LoadSpecification
  mobile_robot_configuration : Json?
}

///|
fn parse_factsheet(
  value : Json,
  limits : ProtocolLimits,
) -> FactsheetMessage raise VdaFailure {
  let header = match ProtocolHeader::from_json(value, limits~) {
    Ok(header) => header
    Err(error) => refuse(error)
  }
  let geometry = model_field(value, "mobileRobotGeometry")
  match geometry {
    Json::Object(_) => ()
    _ => refuse(InvalidField("mobileRobotGeometry"))
  }
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("factsheet"))
  }
  let mobile_robot_configuration = match
    fields.get("mobileRobotConfiguration") {
    None | Some(Json::Null) => None
    Some(configuration) =>
      match configuration {
        Json::Object(_) => Some(configuration)
        _ => refuse(InvalidField("mobileRobotConfiguration"))
      }
  }
  {
    header,
    type_specification: parse_type_specification(
      model_field(value, "typeSpecification"),
    ),
    physical_parameters: parse_physical_parameters(
      model_field(value, "physicalParameters"),
    ),
    protocol_limits: parse_factsheet_protocol_limits(
      model_field(value, "protocolLimits"),
    ),
    protocol_features: parse_protocol_features(
      model_field(value, "protocolFeatures"),
    ),
    mobile_robot_geometry: geometry,
    load_specification: parse_load_specification(
      model_field(value, "loadSpecification"),
    ),
    mobile_robot_configuration,
  }
}

///|
pub fn FactsheetMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[FactsheetMessage, VdaError] {
  vda_result(() => parse_factsheet(value, limits))
}

///|
pub fn FactsheetMessage::to_json(self : FactsheetMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set("typeSpecification", self.type_specification.to_json())
  fields.set("physicalParameters", self.physical_parameters.to_json())
  fields.set("protocolLimits", self.protocol_limits.to_json())
  fields.set("protocolFeatures", self.protocol_features.to_json())
  fields.set("mobileRobotGeometry", self.mobile_robot_geometry)
  fields.set("loadSpecification", self.load_specification.to_json())
  match self.mobile_robot_configuration {
    Some(value) => fields.set("mobileRobotConfiguration", value)
    None => ()
  }
  Json::object(fields)
}
