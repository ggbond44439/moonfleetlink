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
fn active_blocking_action(entries : Array[ActionExecution]) -> ActionExecution? {
  for entry in entries {
    if entry.status.is_active() && entry.action.blocking_type != NoBlocking {
      return Some(entry)
    }
  }
  None
}

///|
fn can_start(
  runtime : ActionRuntime,
  action : VdaAction,
) -> Result[Unit, ActionRuntimeError] {
  match active_blocking_action(runtime.entries) {
    Some(active) =>
      if action.blocking_type == NoBlocking {
        Ok(())
      } else {
        Err(ActionBlocked(active.action.action_id))
      }
    None =>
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
}

///|
pub fn ActionRuntime::admit(
  self : ActionRuntime,
  action : VdaAction,
) -> Result[Unit, ActionRuntimeError] {
  if action_index(self.entries, action.action_id) is Some(_) {
    return Err(DuplicateAction(action.action_id))
  }
  if self.entries.length() >= self.capacity {
    return Err(CapacityExceeded(self.capacity))
  }
  self.entries.push({
    action,
    status: Waiting,
    result_description: None,
    result_code: None,
  })
  Ok(())
}

///|
pub fn ActionRuntime::ready_actions(self : ActionRuntime) -> Array[String] {
  let ready = []
  let has_blocking = active_blocking_action(self.entries) is Some(_)
  let mut selected_blocking = has_blocking
  for entry in self.entries {
    if entry.status == Waiting {
      match entry.action.blocking_type {
        NoBlocking => ready.push(entry.action.action_id)
        Single =>
          if !selected_blocking {
            selected_blocking = true
            ready.push(entry.action.action_id)
          }
        Soft | Hard =>
          if !selected_blocking && !self.driving {
            selected_blocking = true
            ready.push(entry.action.action_id)
          }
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
    match active_blocking_action(self.entries) {
      Some(entry) if entry.action.blocking_type == Soft ||
        entry.action.blocking_type == Hard =>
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
  match can_start(self, entry.action) {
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
    match can_start(self, entry.action) {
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
  match can_start(self, entry.action) {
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
