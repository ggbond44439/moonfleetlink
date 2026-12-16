///|
#derive(Eq, @debug.Debug)
pub(all) enum OperatingMode {
  Startup
  Automatic
  Semiautomatic
  Intervened
  Manual
  Service
  TeachIn
}

///|
pub fn OperatingMode::parse(value : String) -> OperatingMode? {
  match value {
    "STARTUP" => Some(Startup)
    "AUTOMATIC" => Some(Automatic)
    "SEMIAUTOMATIC" => Some(Semiautomatic)
    "INTERVENED" => Some(Intervened)
    "MANUAL" => Some(Manual)
    "SERVICE" => Some(Service)
    "TEACH_IN" => Some(TeachIn)
    _ => None
  }
}

///|
pub fn OperatingMode::name(self : OperatingMode) -> String {
  match self {
    Startup => "STARTUP"
    Automatic => "AUTOMATIC"
    Semiautomatic => "SEMIAUTOMATIC"
    Intervened => "INTERVENED"
    Manual => "MANUAL"
    Service => "SERVICE"
    TeachIn => "TEACH_IN"
  }
}

///|
pub fn OperatingMode::accepts_orders(self : OperatingMode) -> Bool {
  match self {
    Automatic | Semiautomatic => true
    _ => false
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum VdaConnectionState {
  Online
  Offline
  Hibernating
  ConnectionBroken
}

///|
fn parse_connection_state(
  value : String,
) -> VdaConnectionState raise VdaFailure {
  match value {
    "ONLINE" => Online
    "OFFLINE" => Offline
    "HIBERNATING" => Hibernating
    "CONNECTION_BROKEN" => ConnectionBroken
    _ => refuse(InvalidField("connectionState"))
  }
}

///|
fn connection_state_name(value : VdaConnectionState) -> String {
  match value {
    Online => "ONLINE"
    Offline => "OFFLINE"
    Hibernating => "HIBERNATING"
    ConnectionBroken => "CONNECTION_BROKEN"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ConnectionStateMessage {
  header : ProtocolHeader
  state : VdaConnectionState
}

///|
pub fn ConnectionStateMessage::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ConnectionStateMessage, VdaError] {
  vda_result(() => {
    let header = match ProtocolHeader::from_json(value, limits~) {
      Ok(header) => header
      Err(error) => refuse(error)
    }
    let state = parse_connection_state(
      model_required_string(value, "connectionState"),
    )
    { header, state, }
  })
}

///|
pub fn ConnectionStateMessage::to_json(self : ConnectionStateMessage) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set("connectionState", Json::string(connection_state_name(self.state)))
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ConnectionRetryPolicy {
  base_delay_ms : Int64
  max_delay_ms : Int64
  max_attempts : Int32
}

///|
pub fn ConnectionRetryPolicy::new(
  base_delay_ms : Int64,
  max_delay_ms : Int64,
  max_attempts~ : Int32 = 0,
) -> Result[ConnectionRetryPolicy, VdaError] {
  if base_delay_ms <= 0 || max_delay_ms < base_delay_ms || max_attempts < 0 {
    Err(InvalidLimits("connectionRetryPolicy"))
  } else {
    Ok({ base_delay_ms, max_delay_ms, max_attempts, })
  }
}

///|
pub fn ConnectionRetryPolicy::delay_for_attempt(
  self : ConnectionRetryPolicy,
  attempt : Int32,
) -> Int64 {
  let mut delay = self.base_delay_ms
  let mut current = 1
  while current < attempt && delay < self.max_delay_ms {
    if delay > self.max_delay_ms / 2 {
      delay = self.max_delay_ms
    } else {
      delay = delay * 2
    }
    current = current + 1
  }
  if delay > self.max_delay_ms {
    self.max_delay_ms
  } else {
    delay
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ConnectionSupervisorState {
  Initial
  Connecting
  Online
  Reconnecting
  Offline
  Hibernating
  Broken
  Closed
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ConnectionEvent {
  Connect
  Connected
  ConnectFailed(String)
  BrokerLost(String)
  ReconnectTimerElapsed
  Disconnect
  EnterHibernation
  WakeFromHibernation
  Shutdown
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ConnectionAction {
  ConfigureLastWill
  StartConnect
  PublishRetained(VdaConnectionState)
  PauseStateMessages
  ResumeStateMessages
  CancelReconnect
  CloseConnection
  ObserveConnectionBroken
  ScheduleReconnect(Int64, Int32)
  RejectedEvent(String, ConnectionSupervisorState)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ConnectionSupervisor {
  policy : ConnectionRetryPolicy
  mut state : ConnectionSupervisorState
  mut reconnect_attempt : Int32
  mut last_error : String?
}

///|
pub fn ConnectionSupervisor::new(
  policy : ConnectionRetryPolicy,
) -> ConnectionSupervisor {
  { policy, state: Initial, reconnect_attempt: 0, last_error: None, }
}

///|
fn rejected_connection(
  supervisor : ConnectionSupervisor,
  event : String,
) -> Array[ConnectionAction] {
  [RejectedEvent(event, supervisor.state)]
}

///|
fn schedule_connection_retry(
  supervisor : ConnectionSupervisor,
  reason : String,
) -> Array[ConnectionAction] {
  let attempt = supervisor.reconnect_attempt + 1
  if supervisor.policy.max_attempts > 0 &&
    attempt > supervisor.policy.max_attempts {
    supervisor.state = Broken
    supervisor.last_error = Some(reason)
    [ObserveConnectionBroken, CloseConnection, CancelReconnect]
  } else {
    supervisor.state = Reconnecting
    supervisor.reconnect_attempt = attempt
    supervisor.last_error = Some(reason)
    [ScheduleReconnect(supervisor.policy.delay_for_attempt(attempt), attempt)]
  }
}

///|
pub fn ConnectionSupervisor::handle(
  self : ConnectionSupervisor,
  event : ConnectionEvent,
) -> Array[ConnectionAction] {
  match event {
    Connect =>
      match self.state {
        Initial | Offline | Broken | Closed => {
          self.state = Connecting
          self.reconnect_attempt = 0
          [ConfigureLastWill, StartConnect]
        }
        _ => rejected_connection(self, "Connect")
      }
    Connected =>
      match self.state {
        Connecting | Reconnecting => {
          self.state = Online
          self.reconnect_attempt = 0
          self.last_error = None
          [PublishRetained(VdaConnectionState::Online), ResumeStateMessages]
        }
        _ => rejected_connection(self, "Connected")
      }
    ConnectFailed(reason) =>
      match self.state {
        Connecting | Reconnecting => schedule_connection_retry(self, reason)
        _ => rejected_connection(self, "ConnectFailed")
      }
    BrokerLost(reason) =>
      match self.state {
        Online | Hibernating => {
          self.state = Reconnecting
          self.reconnect_attempt = 0
          self.last_error = Some(reason)
          let retry = self.handle(ConnectFailed(reason))
          let actions = [ObserveConnectionBroken]
          for action in retry {
            actions.push(action)
          }
          actions
        }
        _ => rejected_connection(self, "BrokerLost")
      }
    ReconnectTimerElapsed =>
      match self.state {
        Reconnecting => {
          self.state = Connecting
          [StartConnect]
        }
        _ => rejected_connection(self, "ReconnectTimerElapsed")
      }
    Disconnect =>
      match self.state {
        Online | Hibernating | Connecting | Reconnecting => {
          self.state = Offline
          self.reconnect_attempt = 0
          [
            PublishRetained(VdaConnectionState::Offline),
            PauseStateMessages,
            CancelReconnect,
            CloseConnection,
          ]
        }
        _ => rejected_connection(self, "Disconnect")
      }
    EnterHibernation =>
      match self.state {
        Online => {
          self.state = Hibernating
          [PublishRetained(VdaConnectionState::Hibernating), PauseStateMessages]
        }
        _ => rejected_connection(self, "EnterHibernation")
      }
    WakeFromHibernation =>
      match self.state {
        Hibernating => {
          self.state = Online
          [PublishRetained(VdaConnectionState::Online), ResumeStateMessages]
        }
        _ => rejected_connection(self, "WakeFromHibernation")
      }
    Shutdown =>
      match self.state {
        Online => {
          self.state = Closed
          [
            PublishRetained(VdaConnectionState::Offline),
            PauseStateMessages,
            CancelReconnect,
            CloseConnection,
          ]
        }
        Hibernating => rejected_connection(self, "WakeBeforeShutdown")
        _ => rejected_connection(self, "Shutdown")
      }
  }
}

///|
pub fn ConnectionSupervisor::state(
  self : ConnectionSupervisor,
) -> ConnectionSupervisorState {
  self.state
}

///|
pub fn ConnectionSupervisor::reconnect_attempt(
  self : ConnectionSupervisor,
) -> Int32 {
  self.reconnect_attempt
}

///|
pub fn ConnectionSupervisor::last_error(self : ConnectionSupervisor) -> String? {
  self.last_error
}
