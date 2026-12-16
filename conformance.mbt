///|
#derive(Eq, @debug.Debug)
pub(all) struct ProtocolCoverageRow {
  topic : MessageTopic
  schema_name : String
  direction : JournalDirection
  publisher : String
  subscriber : String
  qos : String
  mandatory : Bool
  required_fields : Array[String]
  supported : Bool
  round_trip_tested : Bool
}

///|
pub fn ProtocolCoverageRow::summary_line(self : ProtocolCoverageRow) -> String {
  "topic=\{self.topic.name()} schema=\{self.schema_name} direction=\{self.direction.name()} publisher=\{self.publisher} subscriber=\{self.subscriber} qos=\{self.qos} mandatory=\{self.mandatory} required_fields=\{self.required_fields.join(",")} supported=\{self.supported} round_trip=\{self.round_trip_tested}"
}

///|
pub fn ProtocolCoverageRow::to_json(self : ProtocolCoverageRow) -> Json {
  Json::object({
    "topic": Json::string(self.topic.name()),
    "schema": Json::string(self.schema_name),
    "direction": Json::string(self.direction.name()),
    "publisher": Json::string(self.publisher),
    "subscriber": Json::string(self.subscriber),
    "qos": Json::string(self.qos),
    "mandatory": Json::boolean(self.mandatory),
    "requiredFields": Json::array(
      self.required_fields.map(fn(field) { Json::string(field) }),
    ),
    "supported": Json::boolean(self.supported),
    "roundTripTested": Json::boolean(self.round_trip_tested),
  })
}

///|
fn conformance_publisher_name(topic : MessageTopic) -> String {
  match topic.publisher() {
    TopicPublisher::FleetControl => "fleet-control"
    TopicPublisher::MobileRobot => "mobile-robot"
    TopicPublisher::BrokerOrMobileRobot => "broker-or-mobile-robot"
  }
}

///|
fn conformance_subscriber_name(topic : MessageTopic) -> String {
  match topic.subscriber() {
    TopicSubscriber::FleetControl => "fleet-control"
    TopicSubscriber::MobileRobot => "mobile-robot"
    TopicSubscriber::VisualizationSystem => "visualization-system"
  }
}

///|
fn conformance_qos_name(topic : MessageTopic) -> String {
  match topic.qos() {
    QosLevel::AtMostOnce => "0"
    QosLevel::AtLeastOnce => "1"
  }
}

///|
fn conformance_direction(topic : MessageTopic) -> JournalDirection {
  match topic {
    MessageTopic::Order
    | MessageTopic::InstantActions
    | MessageTopic::ZoneSet
    | MessageTopic::Responses => JournalDirection::ToRobot
    MessageTopic::State
    | MessageTopic::Visualization
    | MessageTopic::Connection
    | MessageTopic::Factsheet => JournalDirection::FromRobot
  }
}

///|
fn coverage_row(
  topic : MessageTopic,
  message_fields : Array[String],
) -> ProtocolCoverageRow {
  let fields : Array[String] = [
    "headerId", "timestamp", "version", "manufacturer", "serialNumber",
  ]
  for field in message_fields {
    fields.push(field)
  }
  {
    topic,
    schema_name: topic.schema_name(),
    direction: conformance_direction(topic),
    publisher: conformance_publisher_name(topic),
    subscriber: conformance_subscriber_name(topic),
    qos: conformance_qos_name(topic),
    mandatory: topic.mandatory(),
    required_fields: fields,
    supported: true,
    round_trip_tested: true,
  }
}

///|
/// Returns the VDA 5050 3.0.1 protocol coverage matrix implemented by this
/// package.
pub fn protocol_coverage() -> Array[ProtocolCoverageRow] {
  [
    coverage_row(MessageTopic::Order, [
      "orderId", "orderUpdateId", "nodes", "edges",
    ]),
    coverage_row(MessageTopic::InstantActions, ["actions"]),
    coverage_row(MessageTopic::State, [
      "orderId", "orderUpdateId", "lastNodeId", "lastNodeSequenceId", "nodeStates",
      "edgeStates", "driving", "actionStates", "instantActionStates", "powerSupply",
      "operatingMode", "errors", "safetyState",
    ]),
    coverage_row(MessageTopic::Visualization, ["referenceStateHeaderId"]),
    coverage_row(MessageTopic::Connection, ["connectionState"]),
    coverage_row(MessageTopic::Factsheet, [
      "typeSpecification", "physicalParameters", "protocolLimits", "protocolFeatures",
      "mobileRobotGeometry", "loadSpecification",
    ]),
    coverage_row(MessageTopic::ZoneSet, ["zoneSet"]),
    coverage_row(MessageTopic::Responses, ["responses"]),
  ]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ConformanceAudit {
  topic : MessageTopic
  schema_name : String
  direction : JournalDirection
  publisher : String
  subscriber : String
  qos : String
  mandatory : Bool
  header_id : UInt32
  timestamp : String
  manufacturer : String
  serial_number : String
  canonical_json : String
  round_trip_equal : Bool
}

///|
pub fn ConformanceAudit::summary_line(self : ConformanceAudit) -> String {
  "topic=\{self.topic.name()} schema=\{self.schema_name} direction=\{self.direction.name()} publisher=\{self.publisher} subscriber=\{self.subscriber} qos=\{self.qos} mandatory=\{self.mandatory} header_id=\{self.header_id} manufacturer=\{self.manufacturer} serial=\{self.serial_number} timestamp=\{self.timestamp} round_trip=\{self.round_trip_equal}"
}

///|
pub fn ConformanceAudit::to_json(self : ConformanceAudit) -> Json {
  Json::object({
    "topic": Json::string(self.topic.name()),
    "schema": Json::string(self.schema_name),
    "direction": Json::string(self.direction.name()),
    "publisher": Json::string(self.publisher),
    "subscriber": Json::string(self.subscriber),
    "qos": Json::string(self.qos),
    "mandatory": Json::boolean(self.mandatory),
    "headerId": @json.to_json(self.header_id),
    "timestamp": Json::string(self.timestamp),
    "manufacturer": Json::string(self.manufacturer),
    "serialNumber": Json::string(self.serial_number),
    "canonicalJson": Json::string(self.canonical_json),
    "roundTripEqual": Json::boolean(self.round_trip_equal),
  })
}

///|
/// Parses, validates, canonicalizes and round-trips one VDA 5050 message.
pub fn audit_protocol_message(
  topic : MessageTopic,
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ConformanceAudit, VdaError] {
  let message = match SessionMessage::from_topic_json(topic, value, limits~) {
    Ok(message) => message
    Err(error) => return Err(error)
  }
  let wire_json = message.to_wire_json()
  let canonical_json = wire_json.stringify()
  let reparsed_json = @json.parse(canonical_json, max_nesting_depth=256) catch {
    _ => return Err(InvalidField("roundTrip"))
  }
  let repaired = match
    SessionMessage::from_topic_json(topic, reparsed_json, limits~) {
    Ok(message) => message
    Err(error) => return Err(error)
  }
  let round_trip_equal = repaired == message
  if !round_trip_equal {
    return Err(InvalidField("roundTrip"))
  }
  let header = message.header()
  Ok({
    topic,
    schema_name: topic.schema_name(),
    direction: conformance_direction(topic),
    publisher: conformance_publisher_name(topic),
    subscriber: conformance_subscriber_name(topic),
    qos: conformance_qos_name(topic),
    mandatory: topic.mandatory(),
    header_id: header.header_id,
    timestamp: header.timestamp,
    manufacturer: header.identity.manufacturer,
    serial_number: header.identity.serial_number,
    canonical_json,
    round_trip_equal,
  })
}

///|
/// Returns the canonical wire JSON for a validated message.
pub fn canonicalize_protocol_message(
  topic : MessageTopic,
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[String, VdaError] {
  match audit_protocol_message(topic, value, limits~) {
    Ok(audit) => Ok(audit.canonical_json)
    Err(error) => Err(error)
  }
}
