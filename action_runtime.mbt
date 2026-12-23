///|
#derive(Eq, @debug.Debug)
pub(all) enum ActionStatus {
  Waiting
  Initializing
  Running
  Paused
  Finished
  Failed
  Retriable
}

///|
pub fn ActionStatus::is_active(self : ActionStatus) -> Bool {
  match self {
    Initializing | Running | Paused => true
    _ => false
  }
}

///|
pub fn ActionStatus::is_terminal(self : ActionStatus) -> Bool {
  match self {
    Finished | Failed => true
    _ => false
  }
}

///|
pub fn ActionStatus::parse(value : String) -> ActionStatus? {
  match value {
    "WAITING" => Some(Waiting)
    "INITIALIZING" => Some(Initializing)
    "RUNNING" => Some(Running)
    "PAUSED" => Some(Paused)
    "FINISHED" => Some(Finished)
    "FAILED" => Some(Failed)
    "RETRIABLE" => Some(Retriable)
    _ => None
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActionExecution {
  action : VdaAction
  mut status : ActionStatus
  mut released : Bool
  mut order_id : String?
  mut group_id : String?
  mut position : Int32
  mut result_description : String?
  mut result_code : String?
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ActionRuntimeError {
  InvalidCapacity(Int32)
  DuplicateAction(String)
  CapacityExceeded(Int32)
  ActionNotFound(String)
  InvalidTransition(String, ActionStatus, ActionStatus)
  DrivingBlocked(String, BlockingType)
  ActionNotReleased(String)
  ActionBlocked(String)
}

///|
pub fn ActionRuntimeError::message(self : ActionRuntimeError) -> String {
  match self {
    InvalidCapacity(value) => "action capacity must be positive, got \{value}"
    DuplicateAction(id) => "action '\{id}' is already tracked"
    CapacityExceeded(limit) => "action capacity \{limit} would be exceeded"
    ActionNotFound(id) => "unknown action '\{id}'"
    InvalidTransition(id, from, to) =>
      "action '\{id}' cannot transition from \{status_name(from)} to \{status_name(to)}"
    DrivingBlocked(id, blocking) =>
      "driving is blocked by action '\{id}' with blocking type \{blocking_type_text(blocking)}"
    ActionNotReleased(id) =>
      "action '\{id}' is attached to an unreleased node or edge"
    ActionBlocked(id) =>
      "action '\{id}' is blocked by the current action or motion state"
  }
}

///|
fn status_name(value : ActionStatus) -> String {
  match value {
    Waiting => "WAITING"
    Initializing => "INITIALIZING"
    Running => "RUNNING"
    Paused => "PAUSED"
    Finished => "FINISHED"
    Failed => "FAILED"
    Retriable => "RETRIABLE"
  }
}

///|
fn blocking_type_text(value : BlockingType) -> String {
  match value {
    NoBlocking => "NONE"
    Single => "SINGLE"
    Soft => "SOFT"
    Hard => "HARD"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActionRuntime {
  capacity : Int32
  mut driving : Bool
  mut entries : Array[ActionExecution]
}

///|
pub fn ActionRuntime::new(
  capacity : Int32,
) -> Result[ActionRuntime, ActionRuntimeError] {
  if capacity <= 0 {
    Err(InvalidCapacity(capacity))
  } else {
    Ok({ capacity, driving: false, entries: [], })
  }
}

///|
fn action_index(entries : Array[ActionExecution], action_id : String) -> Int32? {
  for index in 0..<entries.length() {
    if entries[index].action.action_id == action_id {
      return Some(index)
    }
  }
  None
}

///|
fn active_action(entries : Array[ActionExecution]) -> ActionExecution? {
  for entry in entries {
    if entry.status.is_active() {
      return Some(entry)
    }
  }
  None
}

///|
fn active_parallel_blocker(
  entries : Array[ActionExecution],
) -> ActionExecution? {
  for entry in entries {
    if entry.status.is_active() &&
      (
        entry.action.blocking_type == Single ||
        entry.action.blocking_type == Hard
      ) {
      return Some(entry)
    }
  }
  None
}

///|
fn active_driving_blocker(entries : Array[ActionExecution]) -> ActionExecution? {
  for entry in entries {
    if entry.status.is_active() &&
      (entry.action.blocking_type == Soft || entry.action.blocking_type == Hard) {
      return Some(entry)
    }
  }
  None
}

///|
fn can_start(
  runtime : ActionRuntime,
  entry : ActionExecution,
) -> Result[Unit, ActionRuntimeError] {
  let action = entry.action
  if !entry.released {
    return Err(ActionNotReleased(action.action_id))
  }
  match group_sequence_blocker(runtime.entries, entry) {
    Some(blocker) => return Err(ActionBlocked(blocker.action.action_id))
    None => ()
  }
  match action.blocking_type {
    NoBlocking | Soft =>
      match active_parallel_blocker(runtime.entries) {
        Some(active) => return Err(ActionBlocked(active.action.action_id))
        None => ()
      }
    Single | Hard =>
      match active_action(runtime.entries) {
        Some(active) => return Err(ActionBlocked(active.action.action_id))
        None => ()
      }
  }
  match action.blocking_type {
    Soft | Hard =>
      if runtime.driving {
        Err(DrivingBlocked(action.action_id, action.blocking_type))
      } else {
        Ok(())
      }
    NoBlocking | Single => Ok(())
  }
}

///|
fn group_sequence_blocker(
  entries : Array[ActionExecution],
  entry : ActionExecution,
) -> ActionExecution? {
  let group_id = match entry.group_id {
    Some(group_id) => group_id
    None => return None
  }
  for candidate in entries {
    if candidate.group_id == Some(group_id) &&
      candidate.action.action_id != entry.action.action_id &&
      candidate.position < entry.position &&
      !candidate.status.is_terminal() {
      match entry.action.blocking_type {
        Single | Hard => return Some(candidate)
        NoBlocking | Soft =>
          if candidate.action.blocking_type == Single ||
            candidate.action.blocking_type == Hard {
            return Some(candidate)
          }
      }
    }
  }
  None
}

///|
fn admit_execution(
  runtime : ActionRuntime,
  action : VdaAction,
  released : Bool,
  order_id : String?,
  group_id : String?,
  position : Int32,
) -> Result[Unit, ActionRuntimeError] {
  if action_index(runtime.entries, action.action_id) is Some(_) {
    return Err(DuplicateAction(action.action_id))
  }
  if runtime.entries.length() >= runtime.capacity {
    return Err(CapacityExceeded(runtime.capacity))
  }
  runtime.entries.push({
    action,
    status: Waiting,
    released,
    order_id,
    group_id,
    position,
    result_description: None,
    result_code: None,
  })
  Ok(())
}

///|
pub fn ActionRuntime::admit(
  self : ActionRuntime,
  action : VdaAction,
) -> Result[Unit, ActionRuntimeError] {
  admit_execution(self, action, true, None, None, 0)
}

///|
/// Admits an order action while preserving whether its owning node or edge is
/// currently released. Unreleased actions are reported as WAITING but cannot
/// enter the ready plan or start.
pub fn ActionRuntime::admit_order_action(
  self : ActionRuntime,
  action : VdaAction,
  released : Bool,
  order_id : String,
) -> Result[Unit, ActionRuntimeError] {
  let group_id = "\{order_id}/manual"
  let mut position = 0
  for entry in self.entries {
    if entry.group_id == Some(group_id) && entry.position >= position {
      position = entry.position + 1
    }
  }
  admit_execution(
    self,
    action,
    released,
    Some(order_id),
    Some(group_id),
    position,
  )
}

///|
/// Admits an order action at an explicit node/edge group and array position.
/// The position enforces VDA 5050 action ordering within the same node or edge.
pub fn ActionRuntime::admit_grouped_order_action(
  self : ActionRuntime,
  action : VdaAction,
  released : Bool,
  order_id : String,
  group_id : String,
  position : Int32,
) -> Result[Unit, ActionRuntimeError] {
  admit_execution(
    self,
    action,
    released,
    Some(order_id),
    Some(group_id),
    position,
  )
}

///|
/// Updates an already admitted order action during an order update while
/// preserving its execution state. Base actions cannot move groups; horizon
/// actions may be released or reordered.
pub fn ActionRuntime::sync_order_action(
  self : ActionRuntime,
  action_id : String,
  released : Bool,
  order_id : String,
  group_id : String,
  position : Int32,
) -> Result[Unit, ActionRuntimeError] {
  let index = match action_index(self.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = self.entries[index]
  if entry.order_id == Some(order_id) &&
    entry.status == Waiting &&
    !entry.released {
    self.entries[index] = {
      ..entry,
      released,
      group_id: Some(group_id),
      position,
    }
  } else if released {
    self.entries[index] = { ..entry, released: true, }
  }
  Ok(())
}

///|
pub fn ActionRuntime::release(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  let index = match action_index(self.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = self.entries[index]
  self.entries[index] = { ..entry, released: true, }
  Ok(())
}

///|
pub fn ActionRuntime::remove_unreleased_order_actions(
  self : ActionRuntime,
  order_id : String,
  keep_action_ids : Array[String],
) -> Int32 {
  let kept = []
  let mut removed = 0
  for entry in self.entries {
    let stale = entry.status == Waiting &&
      !entry.released &&
      entry.order_id == Some(order_id) &&
      !keep_action_ids.contains(entry.action.action_id)
    if stale {
      removed = removed + 1
    } else {
      kept.push(entry)
    }
  }
  self.entries = kept
  removed
}

///|
pub fn ActionRuntime::unreleased_order_action_count(
  self : ActionRuntime,
  order_id : String,
  keep_action_ids : Array[String],
) -> Int32 {
  let mut count = 0
  for entry in self.entries {
    if entry.status == Waiting &&
      !entry.released &&
      entry.order_id == Some(order_id) &&
      !keep_action_ids.contains(entry.action.action_id) {
      count = count + 1
    }
  }
  count
}

///|
pub fn ActionRuntime::ready_actions(self : ActionRuntime) -> Array[String] {
  let ready = []
  for entry in self.entries {
    if entry.status == Waiting {
      match can_start(self, entry) {
        Ok(_) => ready.push(entry.action.action_id)
        Err(_) => ()
      }
    }
  }
  ready
}

///|
pub fn ActionRuntime::set_driving(
  self : ActionRuntime,
  driving : Bool,
) -> Result[Unit, ActionRuntimeError] {
  if driving {
    match active_driving_blocker(self.entries) {
      Some(entry) =>
        return Err(
          DrivingBlocked(entry.action.action_id, entry.action.blocking_type),
        )
      _ => ()
    }
  }
  self.driving = driving
  Ok(())
}

///|
pub fn ActionRuntime::is_driving(self : ActionRuntime) -> Bool {
  self.driving
}

///|
fn begin_transition(
  runtime : ActionRuntime,
  action_id : String,
  expected : Array[ActionStatus],
  next : ActionStatus,
) -> Result[Unit, ActionRuntimeError] {
  let index = match action_index(runtime.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = runtime.entries[index]
  if !expected.contains(entry.status) {
    return Err(InvalidTransition(action_id, entry.status, next))
  }
  runtime.entries[index] = { ..entry, status: next, }
  Ok(())
}

///|
pub fn ActionRuntime::begin(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  let index = match action_index(self.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = self.entries[index]
  if entry.status != Waiting {
    return Err(InvalidTransition(action_id, entry.status, Initializing))
  }
  match can_start(self, entry) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  self.entries[index] = { ..entry, status: Initializing, }
  Ok(())
}

///|
pub fn ActionRuntime::mark_running(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  let expected = [Waiting, Initializing]
  let index = match action_index(self.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = self.entries[index]
  if !expected.contains(entry.status) {
    return Err(InvalidTransition(action_id, entry.status, Running))
  }
  if entry.status == Waiting {
    match can_start(self, entry) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  }
  self.entries[index] = { ..entry, status: Running, }
  Ok(())
}

///|
pub fn ActionRuntime::pause(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  begin_transition(self, action_id, [Running], Paused)
}

///|
pub fn ActionRuntime::resume_action(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  begin_transition(self, action_id, [Paused], Running)
}

///|
pub fn ActionRuntime::finish(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  begin_transition(self, action_id, [Initializing, Running, Paused], Finished)
}

///|
pub fn ActionRuntime::fail(
  self : ActionRuntime,
  action_id : String,
  allow_retry : Bool,
  reason : String,
) -> Result[Unit, ActionRuntimeError] {
  let index = match action_index(self.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = self.entries[index]
  if entry.status.is_terminal() || entry.status == Retriable {
    return Err(
      InvalidTransition(
        action_id,
        entry.status,
        if allow_retry && entry.action.retriable {
          Retriable
        } else {
          Failed
        },
      ),
    )
  }
  let retry = allow_retry && entry.action.retriable
  self.entries[index] = {
    ..entry,
    status: if retry {
      Retriable
    } else {
      Failed
    },
    result_description: Some(reason),
    result_code: Some(if retry { "RETRIABLE" } else { "FAILED" }),
  }
  Ok(())
}

///|
pub fn ActionRuntime::retry(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  let index = match action_index(self.entries, action_id) {
    Some(index) => index
    None => return Err(ActionNotFound(action_id))
  }
  let entry = self.entries[index]
  if entry.status != Retriable {
    return Err(InvalidTransition(action_id, entry.status, Initializing))
  }
  match can_start(self, entry) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  self.entries[index] = {
    ..entry,
    status: Initializing,
    result_description: None,
    result_code: None,
  }
  Ok(())
}

///|
pub fn ActionRuntime::skip_retry(
  self : ActionRuntime,
  action_id : String,
) -> Result[Unit, ActionRuntimeError] {
  begin_transition(self, action_id, [Retriable], Failed)
}

///|
pub fn ActionRuntime::cancel_all(self : ActionRuntime) -> Array[String] {
  let canceled = []
  for index in 0..<self.entries.length() {
    let entry = self.entries[index]
    if entry.status == Waiting ||
      entry.status == Initializing ||
      entry.status == Running ||
      entry.status == Paused ||
      entry.status == Retriable {
      self.entries[index] = {
        ..entry,
        status: Failed,
        result_description: Some("order canceled"),
        result_code: Some("CANCELLED"),
      }
      canceled.push(entry.action.action_id)
    }
  }
  canceled
}

///|
pub fn ActionRuntime::clear_terminal(self : ActionRuntime) -> Int32 {
  let kept = []
  let mut removed = 0
  for entry in self.entries {
    if entry.status.is_terminal() {
      removed = removed + 1
    } else {
      kept.push(entry)
    }
  }
  self.entries = kept
  removed
}

///|
pub fn ActionRuntime::status(
  self : ActionRuntime,
  action_id : String,
) -> ActionStatus? {
  match action_index(self.entries, action_id) {
    Some(index) => Some(self.entries[index].status)
    None => None
  }
}

///|
pub fn ActionRuntime::execution(
  self : ActionRuntime,
  action_id : String,
) -> ActionExecution? {
  match action_index(self.entries, action_id) {
    Some(index) => Some(self.entries[index])
    None => None
  }
}

///|
pub fn ActionRuntime::tracked_count(self : ActionRuntime) -> Int32 {
  self.entries.length()
}
