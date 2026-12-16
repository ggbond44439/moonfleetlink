///|
#derive(Eq, @debug.Debug)
pub(all) enum JournalDirection {
  ToRobot
  FromRobot
}

///|
pub fn JournalDirection::name(self : JournalDirection) -> String {
  match self {
    ToRobot => "TO_ROBOT"
    FromRobot => "FROM_ROBOT"
  }
}

///|
fn parse_journal_direction(value : String) -> JournalDirection? {
  match value {
    "TO_ROBOT" => Some(ToRobot)
    "FROM_ROBOT" => Some(FromRobot)
    _ => None
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum SessionMessage {
  Order(VdaOrder)
  InstantActions(InstantActionsMessage)
  State(RobotStateMessage)
  Visualization(VisualizationMessage)
  Connection(ConnectionStateMessage)
  Factsheet(FactsheetMessage)
  ZoneSet(ZoneSetMessage)
  Responses(ResponsesMessage)
}

///|
pub fn SessionMessage::topic(self : SessionMessage) -> MessageTopic {
  match self {
    Order(_) => Order
    InstantActions(_) => InstantActions
    State(_) => State
    Visualization(_) => Visualization
    Connection(_) => Connection
    Factsheet(_) => Factsheet
    ZoneSet(_) => ZoneSet
    Responses(_) => Responses
  }
}

///|
pub fn SessionMessage::header(self : SessionMessage) -> ProtocolHeader {
  match self {
    Order(message) => message.header
    InstantActions(message) => message.header
    State(message) => message.header
    Visualization(message) => message.header
    Connection(message) => message.header
    Factsheet(message) => message.header
    ZoneSet(message) => message.header
    Responses(message) => message.header
  }
}

///|
pub fn SessionMessage::direction(self : SessionMessage) -> JournalDirection {
  match self {
    Order(_) | InstantActions(_) | ZoneSet(_) | Responses(_) => ToRobot
    State(_) | Visualization(_) | Connection(_) | Factsheet(_) => FromRobot
  }
}

///|
pub fn SessionMessage::to_wire_json(self : SessionMessage) -> Json {
  match self {
    Order(message) => message.to_json()
    InstantActions(message) => message.to_json()
    State(message) => message.to_json()
    Visualization(message) => message.to_json()
    Connection(message) => message.to_json()
    Factsheet(message) => message.to_json()
    ZoneSet(message) => message.to_json()
    Responses(message) => message.to_json()
  }
}

///|
pub fn SessionMessage::to_envelope_json(self : SessionMessage) -> Json {
  Json::object({
    "topic": Json::string(self.topic().name()),
    "message": self.to_wire_json(),
  })
}

///|
pub fn SessionMessage::from_topic_json(
  topic : MessageTopic,
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[SessionMessage, VdaError] {
  match topic {
    MessageTopic::Order =>
      VdaOrder::from_json(value, limits~).map(fn(item) {
        SessionMessage::Order(item)
      })
    MessageTopic::InstantActions =>
      InstantActionsMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::InstantActions(item)
      })
    MessageTopic::State =>
      RobotStateMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::State(item)
      })
    MessageTopic::Visualization =>
      VisualizationMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::Visualization(item)
      })
    MessageTopic::Connection =>
      ConnectionStateMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::Connection(item)
      })
    MessageTopic::Factsheet =>
      FactsheetMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::Factsheet(item)
      })
    MessageTopic::ZoneSet =>
      ZoneSetMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::ZoneSet(item)
      })
    MessageTopic::Responses =>
      ResponsesMessage::from_json(value, limits~).map(fn(item) {
        SessionMessage::Responses(item)
      })
  }
}

///|
pub fn SessionMessage::from_envelope_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[SessionMessage, VdaError] {
  vda_result(() => {
    let topic_text = model_required_string(value, "topic")
    let topic = match MessageTopic::parse(topic_text) {
      Some(topic) => topic
      None => refuse(UnknownTopic(topic_text))
    }
    let message_json = model_field(value, "message")
    match SessionMessage::from_topic_json(topic, message_json, limits~) {
      Ok(message) => message
      Err(error) => refuse(error)
    }
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct JournalEntry {
  sequence : UInt32
  direction : JournalDirection
  message : SessionMessage
}

///|
pub fn JournalEntry::to_json(self : JournalEntry) -> Json {
  let fields = match self.message.to_envelope_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set("sequence", @json.to_json(self.sequence))
  fields.set("direction", Json::string(self.direction.name()))
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum JournalError {
  InvalidCapacity(Int32)
  CapacityExceeded(Int32)
  DirectionMismatch(JournalDirection, JournalDirection)
  SequenceMismatch(UInt32, UInt32)
  InvalidEntry(String)
  Protocol(VdaError)
}

///|
pub fn JournalError::message(self : JournalError) -> String {
  match self {
    InvalidCapacity(value) => "journal capacity must be positive, got \{value}"
    CapacityExceeded(capacity) =>
      "session journal capacity \{capacity} has been reached"
    DirectionMismatch(expected, actual) =>
      "journal direction \{actual.name()} does not match topic direction \{expected.name()}"
    SequenceMismatch(expected, actual) =>
      "journal sequence must be \{expected}, got \{actual}"
    InvalidEntry(reason) => "invalid journal entry: \{reason}"
    Protocol(error) => error.message()
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SessionJournal {
  capacity : Int32
  mut next_sequence : UInt32
  mut entries : Array[JournalEntry]
}

///|
pub fn SessionJournal::new(
  capacity~ : Int32 = 1_024,
) -> Result[SessionJournal, JournalError] {
  if capacity <= 0 {
    return Err(InvalidCapacity(capacity))
  }
  Ok({ capacity, next_sequence: 0U, entries: [], })
}

///|
pub fn SessionJournal::append(
  self : SessionJournal,
  direction : JournalDirection,
  message : SessionMessage,
) -> Result[JournalEntry, JournalError] {
  let expected = message.direction()
  if direction != expected {
    return Err(DirectionMismatch(expected, direction))
  }
  if self.entries.length() >= self.capacity {
    return Err(CapacityExceeded(self.capacity))
  }
  let entry : JournalEntry = {
    sequence: self.next_sequence,
    direction,
    message,
  }
  self.entries.push(entry)
  self.next_sequence = self.next_sequence + 1U
  Ok(entry)
}

///|
pub fn SessionJournal::validate(
  self : SessionJournal,
) -> Result[Unit, JournalError] {
  if self.capacity <= 0 {
    return Err(InvalidCapacity(self.capacity))
  }
  if self.entries.length() > self.capacity {
    return Err(CapacityExceeded(self.capacity))
  }
  let mut expected = 0U
  for entry in self.entries {
    if entry.sequence != expected {
      return Err(SequenceMismatch(expected, entry.sequence))
    }
    let direction = entry.message.direction()
    if entry.direction != direction {
      return Err(DirectionMismatch(direction, entry.direction))
    }
    expected = expected + 1U
  }
  Ok(())
}

///|
pub fn SessionJournal::entry_count(self : SessionJournal) -> Int32 {
  self.entries.length()
}

///|
pub fn SessionJournal::is_empty(self : SessionJournal) -> Bool {
  self.entries.is_empty()
}

///|
pub fn SessionJournal::remaining(self : SessionJournal) -> Int32 {
  self.capacity - self.entries.length()
}

///|
pub fn SessionJournal::clear(self : SessionJournal) -> Unit {
  self.entries.clear()
  self.next_sequence = 0U
}

///|
pub fn SessionJournal::to_json(self : SessionJournal) -> Json {
  Json::array(self.entries.map(fn(entry) { entry.to_json() }))
}

///|
fn journal_object_fields(value : Json) -> Map[String, Json]? {
  match value {
    Json::Object(fields) => Some(fields)
    _ => None
  }
}

///|
fn journal_required_field(fields : Map[String, Json], name : String) -> Json? {
  fields.get(name)
}

///|
pub fn SessionJournal::from_json(
  value : Json,
  capacity~ : Int32 = 1_024,
) -> Result[SessionJournal, JournalError] {
  if capacity <= 0 {
    return Err(InvalidCapacity(capacity))
  }
  let items = match value {
    Json::Array(items) => items
    _ => return Err(InvalidEntry("journal must be a JSON array"))
  }
  if items.length() > capacity {
    return Err(CapacityExceeded(capacity))
  }
  let entries = []
  let mut expected = 0U
  for item in items {
    let fields = match journal_object_fields(item) {
      Some(fields) => fields
      None => return Err(InvalidEntry("entry must be a JSON object"))
    }
    let sequence_json = match journal_required_field(fields, "sequence") {
      Some(value) => value
      None => return Err(InvalidEntry("missing sequence"))
    }
    let sequence : UInt32 = @json.from_json(sequence_json) catch {
      _ => return Err(InvalidEntry("sequence must be an unsigned integer"))
    }
    if sequence != expected {
      return Err(SequenceMismatch(expected, sequence))
    }
    let direction_json = match journal_required_field(fields, "direction") {
      Some(value) => value
      None => return Err(InvalidEntry("missing direction"))
    }
    let direction_text = match direction_json {
      Json::String(text) => text
      _ => return Err(InvalidEntry("direction must be a string"))
    }
    let direction = match parse_journal_direction(direction_text) {
      Some(value) => value
      None => return Err(InvalidEntry("unknown journal direction"))
    }
    let message_json = match journal_required_field(fields, "message") {
      Some(value) => value
      None => return Err(InvalidEntry("missing message"))
    }
    let topic_json = match journal_required_field(fields, "topic") {
      Some(value) => value
      None => return Err(InvalidEntry("missing topic"))
    }
    let topic_text = match topic_json {
      Json::String(text) => text
      _ => return Err(InvalidEntry("topic must be a string"))
    }
    let topic = match MessageTopic::parse(topic_text) {
      Some(value) => value
      None => return Err(InvalidEntry("unknown VDA topic"))
    }
    let message = match SessionMessage::from_topic_json(topic, message_json) {
      Ok(message) => message
      Err(error) => return Err(Protocol(error))
    }
    let message_direction = message.direction()
    if direction != message_direction {
      return Err(DirectionMismatch(message_direction, direction))
    }
    entries.push({ sequence, direction, message, })
    expected = expected + 1U
  }
  Ok({ capacity, next_sequence: expected, entries, })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RequestSnapshot {
  request_id : String
  status : RequestStatus
  lease_expiry : String?
}

///|
pub fn RequestSnapshot::to_json(self : RequestSnapshot) -> Json {
  let fields : Map[String, Json] = {
    "requestId": Json::string(self.request_id),
    "status": Json::string(request_status_text(self.status)),
  }
  match self.lease_expiry {
    Some(value) => fields.set("leaseExpiry", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
fn request_status_text(value : RequestStatus) -> String {
  match value {
    Requested => "REQUESTED"
    Queued => "QUEUED"
    Granted => "GRANTED"
    Revoked => "REVOKED"
    Expired => "EXPIRED"
  }
}

///|
fn connection_supervisor_text(value : ConnectionSupervisorState) -> String {
  match value {
    Initial => "INITIAL"
    Connecting => "CONNECTING"
    Online => "ONLINE"
    Reconnecting => "RECONNECTING"
    Offline => "OFFLINE"
    Hibernating => "HIBERNATING"
    Broken => "BROKEN"
    Closed => "CLOSED"
  }
}

///|
fn order_state_text(value : OrderLifecycleState) -> String {
  match value {
    Idle => "IDLE"
    Active => "ACTIVE"
    Completed => "COMPLETED"
    Canceled => "CANCELED"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SessionSnapshot {
  last_sequence : UInt32?
  entry_count : Int32
  connection_supervisor : ConnectionSupervisorState
  order_state : OrderLifecycleState
  order_id : String?
  order_update_id : UInt32?
  decision_sequence_id : UInt32?
  action_count : Int32
  ready_actions : Array[String]
  requests : Array[RequestSnapshot]
  installed_zone_sets : Int32
  active_zone_sets : Int32
  latest_state_header_id : UInt32?
  last_visualization_header_id : UInt32?
  factsheet_present : Bool
  fleet_robot_count : Int32
  fleet_online_robots : Int32
  fleet_busy_robots : Int32
  fleet_active_orders : Int32
  fleet_stale_robots : Int32
  last_message_timestamp : String?
}

///|
fn optional_string_text(value : String?) -> String {
  match value {
    Some(text) => text
    None => "<none>"
  }
}

///|
fn optional_uint_text(value : UInt32?) -> String {
  match value {
    Some(number) => "\{number}"
    None => "<none>"
  }
}

///|
fn requests_text(values : Array[RequestSnapshot]) -> String {
  values
  .map(fn(item) { "\{item.request_id}:\{request_status_text(item.status)}" })
  .join(",")
}

///|
pub fn SessionSnapshot::to_json(self : SessionSnapshot) -> Json {
  let fields : Map[String, Json] = {
    "entryCount": @json.to_json(self.entry_count),
    "connectionSupervisor": Json::string(
      connection_supervisor_text(self.connection_supervisor),
    ),
    "orderState": Json::string(order_state_text(self.order_state)),
    "actionCount": @json.to_json(self.action_count),
    "readyActions": Json::array(
      self.ready_actions.map(fn(item) { Json::string(item) }),
    ),
    "requests": Json::array(self.requests.map(fn(item) { item.to_json() })),
    "installedZoneSets": @json.to_json(self.installed_zone_sets),
    "activeZoneSets": @json.to_json(self.active_zone_sets),
    "factsheetPresent": Json::boolean(self.factsheet_present),
    "fleetRobotCount": @json.to_json(self.fleet_robot_count),
    "fleetOnlineRobots": @json.to_json(self.fleet_online_robots),
    "fleetBusyRobots": @json.to_json(self.fleet_busy_robots),
    "fleetActiveOrders": @json.to_json(self.fleet_active_orders),
    "fleetStaleRobots": @json.to_json(self.fleet_stale_robots),
  }
  match self.last_sequence {
    Some(value) => fields.set("lastSequence", @json.to_json(value))
    None => ()
  }
  match self.order_id {
    Some(value) => fields.set("orderId", Json::string(value))
    None => ()
  }
  match self.order_update_id {
    Some(value) => fields.set("orderUpdateId", @json.to_json(value))
    None => ()
  }
  match self.decision_sequence_id {
    Some(value) => fields.set("decisionSequenceId", @json.to_json(value))
    None => ()
  }
  match self.latest_state_header_id {
    Some(value) => fields.set("latestStateHeaderId", @json.to_json(value))
    None => ()
  }
  match self.last_visualization_header_id {
    Some(value) => fields.set("lastVisualizationHeaderId", @json.to_json(value))
    None => ()
  }
  match self.last_message_timestamp {
    Some(value) => fields.set("lastMessageTimestamp", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SessionDiff {
  equal : Bool
  differences : Array[String]
}

///|
fn session_diff_field(
  differences : Array[String],
  name : String,
  before : String,
  after : String,
) -> Unit {
  if before != after {
    differences.push("\{name}: \{before} -> \{after}")
  }
}

///|
pub fn SessionSnapshot::diff(
  self : SessionSnapshot,
  other : SessionSnapshot,
) -> SessionDiff {
  let differences = []
  session_diff_field(
    differences,
    "last_sequence",
    optional_uint_text(self.last_sequence),
    optional_uint_text(other.last_sequence),
  )
  session_diff_field(
    differences,
    "entry_count",
    self.entry_count.to_string(),
    other.entry_count.to_string(),
  )
  session_diff_field(
    differences,
    "connection_supervisor",
    connection_supervisor_text(self.connection_supervisor),
    connection_supervisor_text(other.connection_supervisor),
  )
  session_diff_field(
    differences,
    "order_state",
    order_state_text(self.order_state),
    order_state_text(other.order_state),
  )
  session_diff_field(
    differences,
    "order_id",
    optional_string_text(self.order_id),
    optional_string_text(other.order_id),
  )
  session_diff_field(
    differences,
    "order_update_id",
    optional_uint_text(self.order_update_id),
    optional_uint_text(other.order_update_id),
  )
  session_diff_field(
    differences,
    "decision_sequence_id",
    optional_uint_text(self.decision_sequence_id),
    optional_uint_text(other.decision_sequence_id),
  )
  session_diff_field(
    differences,
    "action_count",
    self.action_count.to_string(),
    other.action_count.to_string(),
  )
  session_diff_field(
    differences,
    "ready_actions",
    self.ready_actions.join(","),
    other.ready_actions.join(","),
  )
  session_diff_field(
    differences,
    "requests",
    requests_text(self.requests),
    requests_text(other.requests),
  )
  session_diff_field(
    differences,
    "installed_zone_sets",
    self.installed_zone_sets.to_string(),
    other.installed_zone_sets.to_string(),
  )
  session_diff_field(
    differences,
    "active_zone_sets",
    self.active_zone_sets.to_string(),
    other.active_zone_sets.to_string(),
  )
  session_diff_field(
    differences,
    "latest_state_header_id",
    optional_uint_text(self.latest_state_header_id),
    optional_uint_text(other.latest_state_header_id),
  )
  session_diff_field(
    differences,
    "last_visualization_header_id",
    optional_uint_text(self.last_visualization_header_id),
    optional_uint_text(other.last_visualization_header_id),
  )
  session_diff_field(
    differences,
    "factsheet_present",
    self.factsheet_present.to_string(),
    other.factsheet_present.to_string(),
  )
  session_diff_field(
    differences,
    "fleet_robot_count",
    self.fleet_robot_count.to_string(),
    other.fleet_robot_count.to_string(),
  )
  session_diff_field(
    differences,
    "fleet_online_robots",
    self.fleet_online_robots.to_string(),
    other.fleet_online_robots.to_string(),
  )
  session_diff_field(
    differences,
    "fleet_busy_robots",
    self.fleet_busy_robots.to_string(),
    other.fleet_busy_robots.to_string(),
  )
  session_diff_field(
    differences,
    "fleet_active_orders",
    self.fleet_active_orders.to_string(),
    other.fleet_active_orders.to_string(),
  )
  session_diff_field(
    differences,
    "fleet_stale_robots",
    self.fleet_stale_robots.to_string(),
    other.fleet_stale_robots.to_string(),
  )
  session_diff_field(
    differences,
    "last_message_timestamp",
    optional_string_text(self.last_message_timestamp),
    optional_string_text(other.last_message_timestamp),
  )
  { equal: differences.is_empty(), differences, }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum SessionReplayError {
  Journal(JournalError)
  IdentityMismatch(String, String)
  Runtime(UInt32, RuntimeError)
  Fleet(UInt32, FleetMonitorError)
}

///|
pub fn SessionReplayError::message(self : SessionReplayError) -> String {
  match self {
    Journal(error) => error.message()
    IdentityMismatch(expected, actual) =>
      "replay message identity '\{actual}' does not match '\{expected}'"
    Runtime(sequence, error) =>
      "entry \{sequence} runtime failure: \{error.message()}"
    Fleet(sequence, error) =>
      "entry \{sequence} fleet failure: \{error.message()}"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SessionReplayResult {
  snapshot : SessionSnapshot
  applied_entries : Int32
  runtime : VdaRuntime
  monitor : FleetMonitor
}

///|
fn request_snapshots(runtime : VdaRuntime) -> Array[RequestSnapshot] {
  let snapshots = []
  for record in runtime.requests.records {
    let snapshot : RequestSnapshot = {
      request_id: record.request_id,
      status: record.status,
      lease_expiry: record.lease_expiry,
    }
    snapshots.push(snapshot)
  }
  snapshots
}

///|
fn runtime_identity_text_for_session(identity : RobotIdentity) -> String {
  "\{identity.manufacturer}/\{identity.serial_number}"
}

///|
fn replay_snapshot(
  journal : SessionJournal,
  runtime : VdaRuntime,
  monitor : FleetMonitor,
  last_timestamp : String?,
) -> Result[SessionSnapshot, FleetMonitorError] {
  let report_timestamp = match last_timestamp {
    Some(value) => value
    None => "1970-01-01T00:00:00.000Z"
  }
  let report = match monitor.report(report_timestamp) {
    Ok(report) => report
    Err(error) => return Err(error)
  }
  let last_sequence = if journal.entries.is_empty() {
    None
  } else {
    Some(journal.entries[journal.entries.length() - 1].sequence)
  }
  Ok({
    last_sequence,
    entry_count: journal.entries.length(),
    connection_supervisor: runtime.connection.state(),
    order_state: runtime.orders.state,
    order_id: runtime.orders.last_order_id,
    order_update_id: runtime.orders.last_update_id,
    decision_sequence_id: match runtime.orders.current_decision_point {
      Some(node) => Some(node.sequence_id)
      None => None
    },
    action_count: runtime.actions.tracked_count(),
    ready_actions: runtime.actions.ready_actions(),
    requests: request_snapshots(runtime),
    installed_zone_sets: runtime.zones.installed_count(),
    active_zone_sets: runtime.zones.active_count(),
    latest_state_header_id: runtime.visualizations.latest_state_header_id(),
    last_visualization_header_id: runtime.visualizations.last_visualization_header_id(),
    factsheet_present: runtime.factsheet is Some(_),
    fleet_robot_count: report.total_robots,
    fleet_online_robots: report.online_robots,
    fleet_busy_robots: report.busy_robots,
    fleet_active_orders: report.active_orders,
    fleet_stale_robots: report.stale_robots,
    last_message_timestamp: last_timestamp,
  })
}

///|
pub fn SessionJournal::replay(
  self : SessionJournal,
  identity : RobotIdentity,
  retry_policy : ConnectionRetryPolicy,
  action_capacity : Int32,
  stale_after_ms~ : Int64? = None,
) -> Result[SessionReplayResult, SessionReplayError] {
  match self.validate() {
    Ok(_) => ()
    Err(error) => return Err(Journal(error))
  }
  let runtime = match VdaRuntime::new(identity, retry_policy, action_capacity) {
    Ok(runtime) => runtime
    Err(error) => return Err(Runtime(0U, error))
  }
  let monitor = match FleetMonitor::new(stale_after_ms~) {
    Ok(monitor) => monitor
    Err(error) => return Err(Fleet(0U, error))
  }
  let expected_identity = runtime_identity_text_for_session(identity)
  let mut last_timestamp : String? = None
  for entry in self.entries {
    let header = entry.message.header()
    let actual_identity = runtime_identity_text_for_session(header.identity)
    if actual_identity != expected_identity {
      return Err(IdentityMismatch(expected_identity, actual_identity))
    }
    match last_timestamp {
      None => last_timestamp = Some(header.timestamp)
      Some(previous) =>
        if header.timestamp > previous {
          last_timestamp = Some(header.timestamp)
        }
    }
    match entry.message {
      Order(order) =>
        match runtime.submit_order(order) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
      InstantActions(message) =>
        match runtime.submit_instant_actions(message) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
      State(state) => {
        match runtime.update_state(state) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
        match monitor.update_state(state) {
          Ok(_) => ()
          Err(error) => return Err(Fleet(entry.sequence, error))
        }
      }
      Visualization(message) =>
        match runtime.apply_visualization(message) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
      Connection(connection) =>
        match monitor.update_connection(connection) {
          Ok(_) => ()
          Err(error) => return Err(Fleet(entry.sequence, error))
        }
      Factsheet(factsheet) =>
        match runtime.set_factsheet(factsheet) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
      ZoneSet(zone_set) => {
        match runtime.install_zone_set(zone_set) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
        match
          runtime.activate_zone_set(
            zone_set.zone_set.map_id,
            zone_set.zone_set.zone_set_id,
          ) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
      }
      Responses(response) => {
        for item in response.responses {
          if runtime.requests.status(item.request_id) is None {
            match runtime.register_request(item.request_id) {
              Ok(_) => ()
              Err(error) => return Err(Runtime(entry.sequence, error))
            }
          }
        }
        match runtime.apply_responses(response, header.timestamp) {
          Ok(_) => ()
          Err(error) => return Err(Runtime(entry.sequence, error))
        }
      }
    }
  }
  let snapshot = match replay_snapshot(self, runtime, monitor, last_timestamp) {
    Ok(snapshot) => snapshot
    Err(error) => return Err(Fleet(0U, error))
  }
  Ok({ snapshot, applied_entries: self.entries.length(), runtime, monitor, })
}
