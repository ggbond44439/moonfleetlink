///|
#derive(Eq, @debug.Debug)
pub(all) enum RuntimeError {
  IdentityMismatch(String, String)
  InvalidOrder(OrderLifecycleError)
  InvalidAction(ActionRuntimeError)
  InvalidRequest(RequestCorrelationError)
  InvalidZone(ZoneRuntimeError)
  IncompatibleOrder(CapabilityReport)
  IncompatibleInstantActions(CapabilityReport)
  Visualization(VisualizationError)
  CapacityCheckFailed
}

///|
pub fn RuntimeError::message(self : RuntimeError) -> String {
  match self {
    IdentityMismatch(expected, actual) =>
      "inbound robot identity '\{actual}' does not match runtime '\{expected}'"
    InvalidOrder(error) => error.message()
    InvalidAction(error) => error.message()
    InvalidRequest(error) => error.message()
    InvalidZone(error) => error.message()
    IncompatibleOrder(report) =>
      "order violates \{report.issues.length()} factsheet capability constraints"
    IncompatibleInstantActions(report) =>
      "instant actions violate \{report.issues.length()} factsheet capability constraints"
    Visualization(error) => error.message()
    CapacityCheckFailed =>
      "order actions exceed the configured runtime capacity"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RuntimeOrderResult {
  acceptance : OrderAcceptance
  admitted_actions : Array[String]
  ready_actions : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RuntimeInstantResult {
  admitted_actions : Array[String]
  ready_actions : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RuntimeCancellation {
  cancellation : OrderCancellation
  failed_actions : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VdaRuntime {
  identity : RobotIdentity
  mut connection : ConnectionSupervisor
  mut orders : OrderLifecycle
  mut actions : ActionRuntime
  mut requests : RequestTracker
  mut zones : ZoneRuntime
  mut visualizations : VisualizationTracker
  mut factsheet : FactsheetMessage?
  mut latest_state : RobotStateMessage?
}

///|
pub fn VdaRuntime::new(
  identity : RobotIdentity,
  retry_policy : ConnectionRetryPolicy,
  action_capacity : Int32,
  factsheet~ : FactsheetMessage? = None,
) -> Result[VdaRuntime, RuntimeError] {
  let actions = match ActionRuntime::new(action_capacity) {
    Ok(actions) => actions
    Err(error) => return Err(InvalidAction(error))
  }
  Ok({
    identity,
    connection: ConnectionSupervisor::new(retry_policy),
    orders: OrderLifecycle::new(),
    actions,
    requests: RequestTracker::new(),
    zones: ZoneRuntime::new(),
    visualizations: VisualizationTracker::new(),
    factsheet,
    latest_state: None,
  })
}

///|
fn runtime_identity_text(identity : RobotIdentity) -> String {
  "\{identity.manufacturer}/\{identity.serial_number}"
}

///|
fn VdaRuntime::ensure_runtime_identity(
  self : VdaRuntime,
  header : ProtocolHeader,
) -> Result[Unit, RuntimeError] {
  let expected = runtime_identity_text(self.identity)
  let actual = runtime_identity_text(header.identity)
  if expected == actual {
    Ok(())
  } else {
    Err(IdentityMismatch(expected, actual))
  }
}

///|
pub fn VdaRuntime::process_connection(
  self : VdaRuntime,
  event : ConnectionEvent,
) -> Array[RuntimeAction] {
  self.connection
  .handle(event)
  .map(fn(action) { RuntimeAction::Connection(action) })
}

///|
#derive(Eq, @debug.Debug)
struct RuntimeOrderAction {
  action : VdaAction
  released : Bool
  group_id : String
  position : Int32
}

///|
fn collect_order_actions(order : VdaOrder) -> Array[RuntimeOrderAction] {
  let actions = []
  let node_count = order.nodes.length()
  let edge_count = order.edges.length()
  for index in 0..<node_count {
    let node = order.nodes[index]
    let node_group = "\{order.order_id}/node/\{node.sequence_id}"
    for action_index in 0..<node.actions.length() {
      actions.push({
        action: node.actions[action_index],
        released: node.released,
        group_id: node_group,
        position: action_index,
      })
    }
    if index < edge_count {
      let edge = order.edges[index]
      let edge_group = "\{order.order_id}/edge/\{edge.sequence_id}"
      for action_index in 0..<edge.actions.length() {
        actions.push({
          action: edge.actions[action_index],
          released: edge.released,
          group_id: edge_group,
          position: action_index,
        })
      }
    }
  }
  actions
}

///|
fn new_action_count(
  runtime : VdaRuntime,
  actions : Array[RuntimeOrderAction],
) -> Int32 {
  let known : Map[String, Unit] = Map([])
  for binding in actions {
    if runtime.actions.status(binding.action.action_id) is Some(_) {
      known.set(binding.action.action_id, ())
    }
  }
  actions.length() - known.length()
}

///|
pub fn VdaRuntime::submit_order(
  self : VdaRuntime,
  order : VdaOrder,
) -> Result[RuntimeOrderResult, RuntimeError] {
  match self.ensure_runtime_identity(order.header) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match self.factsheet {
    Some(factsheet) => {
      let report = factsheet.check_order(order)
      if !report.compatible() {
        return Err(IncompatibleOrder(report))
      }
    }
    None => ()
  }
  let order_actions = collect_order_actions(order)
  let action_ids = order_actions.map(fn(binding) { binding.action.action_id })
  let stale_horizon = self.actions.unreleased_order_action_count(
    order.order_id,
    action_ids,
  )
  if self.actions.tracked_count() -
    stale_horizon +
    new_action_count(self, order_actions) >
    self.actions.capacity {
    return Err(CapacityCheckFailed)
  }
  let acceptance = match self.orders.accept(order) {
    Ok(acceptance) => acceptance
    Err(error) => return Err(InvalidOrder(error))
  }
  ignore(
    self.actions.remove_unreleased_order_actions(order.order_id, action_ids),
  )
  let admitted = []
  for binding in order_actions {
    let action_id = binding.action.action_id
    if self.actions.status(action_id) is None {
      match
        self.actions.admit_grouped_order_action(
          binding.action,
          binding.released,
          order.order_id,
          binding.group_id,
          binding.position,
        ) {
        Ok(_) => admitted.push(action_id)
        Err(error) => return Err(InvalidAction(error))
      }
    }
  }
  for binding in order_actions {
    let action_id = binding.action.action_id
    if self.actions.status(action_id) is Some(_) {
      match
        self.actions.sync_order_action(
          action_id,
          binding.released,
          order.order_id,
          binding.group_id,
          binding.position,
        ) {
        Ok(_) => ()
        Err(error) => return Err(InvalidAction(error))
      }
    }
  }
  Ok({
    acceptance,
    admitted_actions: admitted,
    ready_actions: self.actions.ready_actions(),
  })
}

///|
pub fn VdaRuntime::submit_instant_actions(
  self : VdaRuntime,
  message : InstantActionsMessage,
) -> Result[RuntimeInstantResult, RuntimeError] {
  match self.ensure_runtime_identity(message.header) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match self.factsheet {
    Some(factsheet) => {
      let report = factsheet.check_instant_actions(message)
      if !report.compatible() {
        return Err(IncompatibleInstantActions(report))
      }
    }
    None => ()
  }
  let admitted = []
  for action in message.actions {
    let action_id = action.action_id
    match self.actions.admit(action) {
      Ok(_) => admitted.push(action_id)
      Err(error) => return Err(InvalidAction(error))
    }
  }
  Ok({
    admitted_actions: admitted,
    ready_actions: self.actions.ready_actions(),
  })
}

///|
pub fn VdaRuntime::register_request(
  self : VdaRuntime,
  request_id : String,
) -> Result[Unit, RuntimeError] {
  match self.requests.register(request_id) {
    Ok(_) => Ok(())
    Err(error) => Err(InvalidRequest(error))
  }
}

///|
pub fn VdaRuntime::set_factsheet(
  self : VdaRuntime,
  factsheet : FactsheetMessage,
) -> Result[Unit, RuntimeError] {
  match self.ensure_runtime_identity(factsheet.header) {
    Ok(_) => {
      self.factsheet = Some(factsheet)
      Ok(())
    }
    Err(error) => Err(error)
  }
}

///|
pub fn VdaRuntime::apply_responses(
  self : VdaRuntime,
  message : ResponsesMessage,
  now_timestamp : String,
) -> Result[Array[RequestOutcome], RuntimeError] {
  match self.ensure_runtime_identity(message.header) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match self.requests.apply_message(message, now_timestamp) {
    Ok(outcomes) => Ok(outcomes)
    Err(error) => Err(InvalidRequest(error))
  }
}

///|
pub fn VdaRuntime::expire_requests(
  self : VdaRuntime,
  now_timestamp : String,
) -> Result[Array[String], RuntimeError] {
  match self.requests.expire_leases(now_timestamp) {
    Ok(expired) => Ok(expired)
    Err(error) => Err(InvalidRequest(error))
  }
}

///|
pub fn VdaRuntime::install_zone_set(
  self : VdaRuntime,
  message : ZoneSetMessage,
) -> Result[Bool, RuntimeError] {
  match self.ensure_runtime_identity(message.header) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match self.zones.install(message.zone_set) {
    Ok(replaced) => Ok(replaced)
    Err(error) => Err(InvalidZone(error))
  }
}

///|
pub fn VdaRuntime::activate_zone_set(
  self : VdaRuntime,
  map_id : String,
  zone_set_id : String,
) -> Result[Unit, RuntimeError] {
  match self.zones.activate(map_id, zone_set_id) {
    Ok(_) => Ok(())
    Err(error) => Err(InvalidZone(error))
  }
}

///|
pub fn VdaRuntime::update_state(
  self : VdaRuntime,
  state : RobotStateMessage,
) -> Result[Unit, RuntimeError] {
  match self.ensure_runtime_identity(state.header) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  self.visualizations.update_state(state)
  self.latest_state = Some(state)
  Ok(())
}

///|
pub fn VdaRuntime::apply_visualization(
  self : VdaRuntime,
  message : VisualizationMessage,
) -> Result[VisualizationView, RuntimeError] {
  match self.ensure_runtime_identity(message.header) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match self.visualizations.apply_visualization(message) {
    Ok(view) => Ok(view)
    Err(error) => Err(Visualization(error))
  }
}

///|
pub fn VdaRuntime::set_driving(
  self : VdaRuntime,
  driving : Bool,
) -> Result[Unit, RuntimeError] {
  match self.actions.set_driving(driving) {
    Ok(_) => Ok(())
    Err(error) => Err(InvalidAction(error))
  }
}

///|
pub fn VdaRuntime::begin_action(
  self : VdaRuntime,
  action_id : String,
) -> Result[Unit, RuntimeError] {
  match self.actions.begin(action_id) {
    Ok(_) => Ok(())
    Err(error) => Err(InvalidAction(error))
  }
}

///|
pub fn VdaRuntime::mark_action_running(
  self : VdaRuntime,
  action_id : String,
) -> Result[Unit, RuntimeError] {
  match self.actions.mark_running(action_id) {
    Ok(_) => Ok(())
    Err(error) => Err(InvalidAction(error))
  }
}

///|
pub fn VdaRuntime::finish_action(
  self : VdaRuntime,
  action_id : String,
) -> Result[Unit, RuntimeError] {
  match self.actions.finish(action_id) {
    Ok(_) => Ok(())
    Err(error) => Err(InvalidAction(error))
  }
}

///|
pub fn VdaRuntime::cancel_order(
  self : VdaRuntime,
  order_id : String?,
) -> Result[RuntimeCancellation, RuntimeError] {
  match self.orders.cancel(order_id) {
    Ok(cancellation) => {
      let failed_actions = self.actions.cancel_all()
      Ok({ cancellation, failed_actions, })
    }
    Err(error) => Err(InvalidOrder(error))
  }
}

///|
pub fn VdaRuntime::complete_order(
  self : VdaRuntime,
  order_id : String,
) -> Result[Int32, RuntimeError] {
  match self.orders.complete(order_id) {
    Ok(_) => {
      let removed_horizon = self.actions.remove_unreleased_order_actions(
        order_id,
        [],
      )
      let cleared = self.actions.clear_terminal()
      Ok(removed_horizon + cleared)
    }
    Err(error) => Err(InvalidOrder(error))
  }
}

///|
pub fn VdaRuntime::ready_actions(self : VdaRuntime) -> Array[String] {
  self.actions.ready_actions()
}
