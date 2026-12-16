///|
#derive(Eq, @debug.Debug)
pub(all) enum SimulationError {
  Runtime(RuntimeError)
  Fleet(FleetMonitorError)
  Journal(JournalError)
  Protocol(VdaError)
  IdentityMismatch(String, String)
}

///|
pub fn SimulationError::message(self : SimulationError) -> String {
  match self {
    Runtime(error) => error.message()
    Fleet(error) => error.message()
    Journal(error) => error.message()
    Protocol(error) => error.message()
    IdentityMismatch(expected, actual) =>
      "simulator identity '\{actual}' does not match '\{expected}'"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct TwoSidedSimulator {
  identity : RobotIdentity
  mut robot : VdaRuntime
  mut fleet : FleetMonitor
  mut journal : SessionJournal
  robot_headers : HeaderSequence
  fleet_headers : HeaderSequence
  mut instant_action_ids : Map[String, Unit]
  mut latest_state : RobotStateMessage?
}

///|
pub fn TwoSidedSimulator::new(
  identity : RobotIdentity,
  retry_policy : ConnectionRetryPolicy,
  action_capacity : Int32,
  journal_capacity~ : Int32 = 1_024,
  stale_after_ms~ : Int64? = None,
) -> Result[TwoSidedSimulator, SimulationError] {
  let robot = match VdaRuntime::new(identity, retry_policy, action_capacity) {
    Ok(robot) => robot
    Err(error) => return Err(Runtime(error))
  }
  let fleet = match FleetMonitor::new(stale_after_ms~) {
    Ok(fleet) => fleet
    Err(error) => return Err(Fleet(error))
  }
  let journal = match SessionJournal::new(capacity=journal_capacity) {
    Ok(journal) => journal
    Err(error) => return Err(Journal(error))
  }
  Ok({
    identity,
    robot,
    fleet,
    journal,
    robot_headers: HeaderSequence::new(),
    fleet_headers: HeaderSequence::new(),
    instant_action_ids: Map([]),
    latest_state: None,
  })
}

///|
fn simulation_route(
  identity : RobotIdentity,
  topic : MessageTopic,
) -> TopicRoute {
  TopicRoute::from_version(VdaVersion::current(), identity, topic).unwrap()
}

///|
fn TwoSidedSimulator::ensure_journal_space(
  self : TwoSidedSimulator,
) -> Result[Unit, SimulationError] {
  if self.journal.remaining() <= 0 {
    Err(Journal(CapacityExceeded(self.journal.capacity)))
  } else {
    Ok(())
  }
}

///|
pub fn TwoSidedSimulator::publish_connection(
  self : TwoSidedSimulator,
  timestamp : String,
  state : VdaConnectionState,
) -> Result[ConnectionStateMessage, SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let route = simulation_route(self.identity, MessageTopic::Connection)
  let header = match
    ProtocolHeader::current(
      self.robot_headers.next(route),
      timestamp,
      self.identity,
    ) {
    Ok(header) => header
    Err(error) => return Err(Protocol(error))
  }
  let message : ConnectionStateMessage = { header, state, }
  match self.fleet.update_connection(message) {
    Ok(_) => ()
    Err(error) => return Err(Fleet(error))
  }
  match
    self.journal.append(
      JournalDirection::FromRobot,
      SessionMessage::Connection(message),
    ) {
    Ok(_) => Ok(message)
    Err(error) => Err(Journal(error))
  }
}

///|
pub fn TwoSidedSimulator::dispatch_order(
  self : TwoSidedSimulator,
  order : VdaOrder,
) -> Result[RuntimeOrderResult, SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let result = match self.robot.submit_order(order) {
    Ok(result) => result
    Err(error) => return Err(Runtime(error))
  }
  match
    self.journal.append(JournalDirection::ToRobot, SessionMessage::Order(order)) {
    Ok(_) => Ok(result)
    Err(error) => Err(Journal(error))
  }
}

///|
pub fn TwoSidedSimulator::dispatch_instant_actions(
  self : TwoSidedSimulator,
  message : InstantActionsMessage,
) -> Result[RuntimeInstantResult, SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let result = match self.robot.submit_instant_actions(message) {
    Ok(result) => result
    Err(error) => return Err(Runtime(error))
  }
  for action in message.actions {
    self.instant_action_ids.set(action.action_id, ())
  }
  match
    self.journal.append(
      JournalDirection::ToRobot,
      SessionMessage::InstantActions(message),
    ) {
    Ok(_) => Ok(result)
    Err(error) => Err(Journal(error))
  }
}

///|
pub fn TwoSidedSimulator::register_request(
  self : TwoSidedSimulator,
  request_id : String,
) -> Result[Unit, SimulationError] {
  match self.robot.register_request(request_id) {
    Ok(_) => Ok(())
    Err(error) => Err(Runtime(error))
  }
}

///|
pub fn TwoSidedSimulator::apply_responses(
  self : TwoSidedSimulator,
  message : ResponsesMessage,
) -> Result[Array[RequestOutcome], SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let outcomes = match
    self.robot.apply_responses(message, message.header.timestamp) {
    Ok(outcomes) => outcomes
    Err(error) => return Err(Runtime(error))
  }
  match
    self.journal.append(
      JournalDirection::ToRobot,
      SessionMessage::Responses(message),
    ) {
    Ok(_) => Ok(outcomes)
    Err(error) => Err(Journal(error))
  }
}

///|
pub fn TwoSidedSimulator::install_zone_set(
  self : TwoSidedSimulator,
  message : ZoneSetMessage,
) -> Result[Bool, SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let replaced = match self.robot.install_zone_set(message) {
    Ok(replaced) => replaced
    Err(error) => return Err(Runtime(error))
  }
  match
    self.robot.activate_zone_set(
      message.zone_set.map_id,
      message.zone_set.zone_set_id,
    ) {
    Ok(_) => ()
    Err(error) => return Err(Runtime(error))
  }
  match
    self.journal.append(
      JournalDirection::ToRobot,
      SessionMessage::ZoneSet(message),
    ) {
    Ok(_) => Ok(replaced)
    Err(error) => Err(Journal(error))
  }
}

///|
fn TwoSidedSimulator::simulator_action_states(
  self : TwoSidedSimulator,
) -> (Array[ActionState], Array[ActionState]) {
  let order_states = []
  let instant_states = []
  for entry in self.robot.actions.entries {
    let state : ActionState = {
      action_id: entry.action.action_id,
      action_type: Some(entry.action.action_type),
      action_descriptor: entry.action.action_descriptor,
      status: entry.status,
      result: entry.result_code,
    }
    if self.instant_action_ids.contains(entry.action.action_id) {
      instant_states.push(state)
    } else {
      order_states.push(state)
    }
  }
  (order_states, instant_states)
}

///|
pub fn TwoSidedSimulator::publish_state(
  self : TwoSidedSimulator,
  timestamp : String,
  driving~ : Bool = false,
  paused~ : Bool = false,
  state_of_charge~ : Double = 80.0,
  charging~ : Bool = false,
  position~ : RobotPosition? = None,
  velocity~ : RobotVelocity? = None,
) -> Result[RobotStateMessage, SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let route = simulation_route(self.identity, MessageTopic::State)
  let header = match
    ProtocolHeader::current(
      self.robot_headers.next(route),
      timestamp,
      self.identity,
    ) {
    Ok(header) => header
    Err(error) => return Err(Protocol(error))
  }
  let mut order_id = ""
  let mut order_update_id = self.robot.orders.last_update_id.unwrap_or(0U)
  let mut last_node_id = ""
  let mut last_node_sequence_id = 0U
  match self.robot.orders.current_order {
    Some(order) => {
      order_id = order.order_id
      order_update_id = order.order_update_id
    }
    None => ()
  }
  match self.robot.orders.current_decision_point {
    Some(node) => {
      last_node_id = node.node_id
      last_node_sequence_id = node.sequence_id
    }
    None => ()
  }
  let (order_states, instant_states) = self.simulator_action_states()
  let power : PowerSupply = {
    state_of_charge,
    battery_voltage: None,
    battery_current: None,
    battery_health: None,
    charging,
    range: None,
  }
  let safety : SafetyState = {
    active_emergency_stop: EmergencyStop::NoStop,
    field_violation: false,
  }
  let state = match
    RobotStateMessage::new(
      header,
      order_id,
      order_update_id,
      last_node_id,
      last_node_sequence_id,
      [],
      [],
      driving,
      paused,
      false,
      position,
      velocity,
      [],
      None,
      order_states,
      instant_states,
      power,
      OperatingMode::Automatic.name(),
      [],
      safety,
    ) {
    Ok(state) => state
    Err(error) => return Err(Protocol(error))
  }
  match self.robot.update_state(state) {
    Ok(_) => ()
    Err(error) => return Err(Runtime(error))
  }
  match self.fleet.update_state(state) {
    Ok(_) => ()
    Err(error) => return Err(Fleet(error))
  }
  match
    self.journal.append(
      JournalDirection::FromRobot,
      SessionMessage::State(state),
    ) {
    Ok(_) => {
      self.latest_state = Some(state)
      Ok(state)
    }
    Err(error) => Err(Journal(error))
  }
}

///|
pub fn TwoSidedSimulator::publish_visualization(
  self : TwoSidedSimulator,
  timestamp : String,
  position : RobotPosition,
) -> Result[VisualizationMessage, SimulationError] {
  match self.ensure_journal_space() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let reference = match self.robot.visualizations.latest_state_header_id() {
    Some(header_id) => header_id
    None =>
      return Err(
        Runtime(
          RuntimeError::Visualization(VisualizationError::NoReferenceState),
        ),
      )
  }
  let route = simulation_route(self.identity, MessageTopic::Visualization)
  let header = match
    ProtocolHeader::current(
      self.robot_headers.next(route),
      timestamp,
      self.identity,
    ) {
    Ok(header) => header
    Err(error) => return Err(Protocol(error))
  }
  let message : VisualizationMessage = {
    header,
    reference_state_header_id: reference,
    planned_path: None,
    intermediate_path: None,
    mobile_robot_position: Some(position),
    velocity: None,
  }
  match self.robot.apply_visualization(message) {
    Ok(_) => ()
    Err(error) => return Err(Runtime(error))
  }
  match
    self.journal.append(
      JournalDirection::FromRobot,
      SessionMessage::Visualization(message),
    ) {
    Ok(_) => Ok(message)
    Err(error) => Err(Journal(error))
  }
}

///|
pub fn TwoSidedSimulator::begin_action(
  self : TwoSidedSimulator,
  action_id : String,
) -> Result[Unit, SimulationError] {
  match self.robot.begin_action(action_id) {
    Ok(_) => Ok(())
    Err(error) => Err(Runtime(error))
  }
}

///|
pub fn TwoSidedSimulator::mark_action_running(
  self : TwoSidedSimulator,
  action_id : String,
) -> Result[Unit, SimulationError] {
  match self.robot.mark_action_running(action_id) {
    Ok(_) => Ok(())
    Err(error) => Err(Runtime(error))
  }
}

///|
pub fn TwoSidedSimulator::finish_action(
  self : TwoSidedSimulator,
  action_id : String,
) -> Result[Unit, SimulationError] {
  match self.robot.finish_action(action_id) {
    Ok(_) => Ok(())
    Err(error) => Err(Runtime(error))
  }
}

///|
pub fn TwoSidedSimulator::complete_order(
  self : TwoSidedSimulator,
  order_id : String,
) -> Result[Int32, SimulationError] {
  match self.robot.complete_order(order_id) {
    Ok(cleared) => Ok(cleared)
    Err(error) => Err(Runtime(error))
  }
}

///|
pub fn TwoSidedSimulator::cancel_order(
  self : TwoSidedSimulator,
  order_id : String?,
) -> Result[RuntimeCancellation, SimulationError] {
  match self.robot.cancel_order(order_id) {
    Ok(cancellation) => Ok(cancellation)
    Err(error) => Err(Runtime(error))
  }
}

///|
fn simulation_json(
  topic : MessageTopic,
  text : String,
) -> Result[SessionMessage, SimulationError] {
  let value = @json.parse(text, max_nesting_depth=256) catch {
    _ => return Err(Protocol(InvalidField("scenarioJson")))
  }
  match SessionMessage::from_topic_json(topic, value) {
    Ok(message) => Ok(message)
    Err(error) => Err(Protocol(error))
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ReferenceScenarioReport {
  order_id : String
  published_states : Int32
  completed_actions : Int32
  granted_requests : Int32
  active_zone_sets : Int32
  journal_entries : Int32
  final_order_state : OrderLifecycleState
  fleet_total : Int32
  fleet_online : Int32
  replay_equal : Bool
}

///|
/// Runs a complete deterministic controller/robot delivery scenario through
/// connection, order, action, telemetry, response, zone, visualization and
/// completion, then replays the journal twice for verification.
pub fn reference_delivery_scenario() -> Result[
  ReferenceScenarioReport,
  SimulationError,
] {
  let identity = RobotIdentity::new("KIT", "0001").unwrap()
  let policy = ConnectionRetryPolicy::new(100, 1_000).unwrap()
  let simulator = match
    TwoSidedSimulator::new(
      identity,
      policy,
      16,
      journal_capacity=64,
      stale_after_ms=Some(60_000L),
    ) {
    Ok(simulator) => simulator
    Err(error) => return Err(error)
  }
  match
    simulator.publish_connection(
      "2026-12-16T17:00:00.000Z",
      VdaConnectionState::Online,
    ) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let order_message = match
    simulation_json(
      MessageTopic::Order,
      "{\"headerId\":20,\"timestamp\":\"2026-12-16T17:00:01.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"scenario-order\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"scenario-pick\",\"blockingType\":\"HARD\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":false,\"actions\":[]}]}",
    ) {
    Ok(message) => message
    Err(error) => return Err(error)
  }
  let order = match order_message {
    SessionMessage::Order(order) => order
    _ => return Err(Protocol(InvalidField("order")))
  }
  match simulator.dispatch_order(order) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match
    simulator.publish_state("2026-12-16T17:00:02.000Z", state_of_charge=82.0) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match simulator.begin_action("scenario-pick") {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match simulator.mark_action_running("scenario-pick") {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match simulator.finish_action("scenario-pick") {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match
    simulator.publish_state("2026-12-16T17:00:03.000Z", state_of_charge=81.0) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match simulator.register_request("scenario-grant") {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let response_message = match
    simulation_json(
      MessageTopic::Responses,
      "{\"headerId\":21,\"timestamp\":\"2026-12-16T17:00:04.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"scenario-grant\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T17:10:00.000Z\"}]}",
    ) {
    Ok(message) => message
    Err(error) => return Err(error)
  }
  let responses = match response_message {
    SessionMessage::Responses(responses) => responses
    _ => return Err(Protocol(InvalidField("responses")))
  }
  match simulator.apply_responses(responses) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match
    simulator.publish_state("2026-12-16T17:00:05.000Z", state_of_charge=80.0) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let zone_message = match
    simulation_json(
      MessageTopic::ZoneSet,
      "{\"headerId\":22,\"timestamp\":\"2026-12-16T17:00:06.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zones\":[{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10}],\"maximumSpeed\":0.5}]}}",
    ) {
    Ok(message) => message
    Err(error) => return Err(error)
  }
  let zone_set = match zone_message {
    SessionMessage::ZoneSet(zone_set) => zone_set
    _ => return Err(Protocol(InvalidField("zoneSet")))
  }
  match simulator.install_zone_set(zone_set) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let position : RobotPosition = {
    x: 1.5,
    y: 2.0,
    theta: 0.25,
    map_id: "map-1",
    localized: true,
    localization_score: Some(0.98),
    deviation_range: Some(0.1),
  }
  match simulator.publish_visualization("2026-12-16T17:00:07.000Z", position) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match simulator.complete_order("scenario-order") {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match
    simulator.publish_state("2026-12-16T17:00:08.000Z", state_of_charge=80.0) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let report = match simulator.fleet.report("2026-12-16T17:00:09.000Z") {
    Ok(report) => report
    Err(error) => return Err(Fleet(error))
  }
  let replay_a = match
    simulator.journal.replay(identity, policy, 16, stale_after_ms=Some(60_000L)) {
    Ok(result) => result
    Err(error) => return Err(simulator_replay_error(error))
  }
  let replay_b = match
    simulator.journal.replay(identity, policy, 16, stale_after_ms=Some(60_000L)) {
    Ok(result) => result
    Err(error) => return Err(simulator_replay_error(error))
  }
  let replay_equal = replay_a.snapshot.diff(replay_b.snapshot).equal
  Ok({
    order_id: "scenario-order",
    published_states: 4,
    completed_actions: 1,
    granted_requests: 1,
    active_zone_sets: simulator.robot.zones.active_count(),
    journal_entries: simulator.journal.entry_count(),
    final_order_state: simulator.robot.orders.state,
    fleet_total: report.total_robots,
    fleet_online: report.online_robots,
    replay_equal,
  })
}

///|
fn simulator_replay_error(error : SessionReplayError) -> SimulationError {
  match error {
    SessionReplayError::Journal(journal) => Journal(journal)
    SessionReplayError::Runtime(_, runtime) => Runtime(runtime)
    SessionReplayError::Fleet(_, fleet) => Fleet(fleet)
    SessionReplayError::IdentityMismatch(expected, actual) =>
      IdentityMismatch(expected, actual)
  }
}
