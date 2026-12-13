///|
#derive(Eq, @debug.Debug)
pub(all) struct RobotIdentity {
  manufacturer : String
  serial_number : String
}

///|
fn is_ascii_letter_or_digit(code : UInt16) -> Bool {
  (code >= 'A' && code <= 'Z') ||
  (code >= 'a' && code <= 'z') ||
  (code >= '0' && code <= '9')
}

///|
fn is_control_character(code : UInt16) -> Bool {
  let value = code.to_int()
  value <= 0x1f || value == 0x7f
}

///|
fn forbidden_topic_character(code : UInt16) -> Bool {
  code == '/' ||
  code == '+' ||
  code == '#' ||
  code == '$' ||
  is_control_character(code)
}

///|
fn validate_interface_name(
  value : String,
  limits : ProtocolLimits,
) -> Result[Unit, VdaError] {
  if value.is_empty() {
    return Err(InvalidInterfaceName(value))
  }
  validate_field_size("interfaceName", value, limits.max_interface_bytes) catch {
    Failure(error) => return Err(error)
  }
  for index in 0..<value.length() {
    let code = value.code_unit_at(index)
    if !is_ascii_letter_or_digit(code) &&
      code != '_' &&
      code != '-' &&
      code != '.' {
      return Err(InvalidInterfaceName(value))
    }
  }
  Ok(())
}

///|
/// Validates an MQTT manufacturer topic component.
pub fn validate_manufacturer(
  value : String,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[Unit, VdaError] {
  if value.is_empty() {
    return Err(InvalidManufacturer(value))
  }
  validate_field_size("manufacturer", value, limits.max_manufacturer_bytes) catch {
    Failure(error) => return Err(error)
  }
  for index in 0..<value.length() {
    if forbidden_topic_character(value.code_unit_at(index)) {
      return Err(InvalidManufacturer(value))
    }
  }
  Ok(())
}

///|
/// Validates the VDA 5050 serial-number alphabet:
/// ASCII letters, digits, `_`, `.`, `:` and `-`.
pub fn validate_serial_number(
  value : String,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[Unit, VdaError] {
  if value.is_empty() {
    return Err(InvalidSerialNumber(value))
  }
  validate_field_size("serialNumber", value, limits.max_serial_bytes) catch {
    Failure(error) => return Err(error)
  }
  for index in 0..<value.length() {
    let code = value.code_unit_at(index)
    if !is_ascii_letter_or_digit(code) &&
      code != '_' &&
      code != '.' &&
      code != ':' &&
      code != '-' {
      return Err(InvalidSerialNumber(value))
    }
  }
  Ok(())
}

///|
pub fn RobotIdentity::new(
  manufacturer : String,
  serial_number : String,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[RobotIdentity, VdaError] {
  match validate_manufacturer(manufacturer, limits~) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match validate_serial_number(serial_number, limits~) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  Ok({ manufacturer, serial_number, })
}

///|
pub fn RobotIdentity::to_topic_prefix(self : RobotIdentity) -> String {
  "\{self.manufacturer}/\{self.serial_number}"
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum TopicPublisher {
  FleetControl
  MobileRobot
  BrokerOrMobileRobot
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum TopicSubscriber {
  FleetControl
  MobileRobot
  VisualizationSystem
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum QosLevel {
  AtMostOnce
  AtLeastOnce
}

///|
/// The eight VDA 5050 3.0.1 communication topics.
#derive(Eq, @debug.Debug)
pub(all) enum MessageTopic {
  Order
  InstantActions
  State
  Visualization
  Connection
  Factsheet
  ZoneSet
  Responses
}

///|
pub fn MessageTopic::name(self : MessageTopic) -> String {
  match self {
    Order => "order"
    InstantActions => "instantActions"
    State => "state"
    Visualization => "visualization"
    Connection => "connection"
    Factsheet => "factsheet"
    ZoneSet => "zoneSet"
    Responses => "responses"
  }
}

///|
pub fn MessageTopic::parse(value : String) -> MessageTopic? {
  match value {
    "order" => Some(Order)
    "instantActions" => Some(InstantActions)
    "state" => Some(State)
    "visualization" => Some(Visualization)
    "connection" => Some(Connection)
    "factsheet" => Some(Factsheet)
    "zoneSet" => Some(ZoneSet)
    "responses" => Some(Responses)
    _ => None
  }
}

///|
pub fn MessageTopic::publisher(self : MessageTopic) -> TopicPublisher {
  match self {
    Order | InstantActions | ZoneSet | Responses => FleetControl
    State | Visualization | Factsheet => MobileRobot
    Connection => BrokerOrMobileRobot
  }
}

///|
pub fn MessageTopic::subscriber(self : MessageTopic) -> TopicSubscriber {
  match self {
    Order | InstantActions | ZoneSet | Responses => MobileRobot
    State | Connection | Factsheet => FleetControl
    Visualization => VisualizationSystem
  }
}

///|
pub fn MessageTopic::qos(self : MessageTopic) -> QosLevel {
  match self {
    Connection => AtLeastOnce
    _ => AtMostOnce
  }
}

///|
pub fn MessageTopic::schema_name(self : MessageTopic) -> String {
  "\{self.name()}.schema"
}

///|
pub fn MessageTopic::mandatory(self : MessageTopic) -> Bool {
  match self {
    Visualization | ZoneSet | Responses => false
    _ => true
  }
}

///|
/// A parsed VDA 5050 MQTT topic:
/// `interfaceName/majorVersion/manufacturer/serialNumber/topic`.
#derive(Eq, @debug.Debug)
pub(all) struct TopicRoute {
  interface_name : String
  major_version : UInt32
  identity : RobotIdentity
  topic : MessageTopic
}

///|
pub const DEFAULT_INTERFACE_NAME = "vda5050"

///|
pub fn TopicRoute::new(
  interface_name : String,
  major_version : UInt32,
  identity : RobotIdentity,
  topic : MessageTopic,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[TopicRoute, VdaError] {
  match validate_interface_name(interface_name, limits) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  if major_version == 0U {
    return Err(InvalidTopic("major version must be greater than zero"))
  }
  match validate_manufacturer(identity.manufacturer, limits~) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match validate_serial_number(identity.serial_number, limits~) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  Ok({ interface_name, major_version, identity, topic, })
}

///|
pub fn TopicRoute::from_version(
  version : VdaVersion,
  identity : RobotIdentity,
  topic : MessageTopic,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[TopicRoute, VdaError] {
  TopicRoute::new(
    DEFAULT_INTERFACE_NAME,
    version.major,
    identity,
    topic,
    limits~,
  )
}

///|
pub fn TopicRoute::to_string(self : TopicRoute) -> String {
  "\{self.interface_name}/v\{self.major_version}/\{self.identity.to_topic_prefix()}/\{self.topic.name()}"
}

///|
pub fn TopicRoute::parse(
  value : String,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[TopicRoute, VdaError] {
  let fields = value.split("/").collect()
  if fields.length() != 5 {
    return Err(InvalidTopic(value))
  }
  let interface_name = fields[0].to_owned()
  match validate_interface_name(interface_name, limits) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let major_text = fields[1].to_owned()
  if major_text.length() < 2 || major_text.code_unit_at(0) != 'v' {
    return Err(InvalidTopic(value))
  }
  let major_digits = major_text[1:].to_owned()
  let major_version = match decimal_component(major_digits) {
    Some(version) if version > 0U => version
    _ => return Err(InvalidTopic(value))
  }
  let identity = match
    RobotIdentity::new(fields[2].to_owned(), fields[3].to_owned(), limits~) {
    Ok(identity) => identity
    Err(error) => return Err(error)
  }
  let topic_text = fields[4].to_owned()
  let topic = match MessageTopic::parse(topic_text) {
    Some(topic) => topic
    None => return Err(UnknownTopic(topic_text))
  }
  Ok({ interface_name, major_version, identity, topic, })
}
