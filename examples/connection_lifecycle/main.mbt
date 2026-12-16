///|
fn state_name(value : @moonfleetlink.ConnectionSupervisorState) -> String {
  match value {
    @moonfleetlink.ConnectionSupervisorState::Initial => "Initial"
    @moonfleetlink.ConnectionSupervisorState::Connecting => "Connecting"
    @moonfleetlink.ConnectionSupervisorState::Online => "Online"
    @moonfleetlink.ConnectionSupervisorState::Reconnecting => "Reconnecting"
    @moonfleetlink.ConnectionSupervisorState::Offline => "Offline"
    @moonfleetlink.ConnectionSupervisorState::Hibernating => "Hibernating"
    @moonfleetlink.ConnectionSupervisorState::Broken => "Broken"
    @moonfleetlink.ConnectionSupervisorState::Closed => "Closed"
  }
}

///|
fn main {
  let policy = @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000).unwrap()
  let supervisor = @moonfleetlink.ConnectionSupervisor::new(policy)
  let connect_actions = supervisor.handle(
    @moonfleetlink.ConnectionEvent::Connect,
  )
  let online_actions = supervisor.handle(
    @moonfleetlink.ConnectionEvent::Connected,
  )
  println(
    "connect_actions=\{connect_actions.length()} online_actions=\{online_actions.length()} state=\{state_name(supervisor.state())}",
  )
  let lost_actions = supervisor.handle(
    @moonfleetlink.ConnectionEvent::BrokerLost("wifi lost"),
  )
  println(
    "lost_actions=\{lost_actions.length()} attempt=\{supervisor.reconnect_attempt()} state=\{state_name(supervisor.state())}",
  )
  ignore(
    supervisor.handle(@moonfleetlink.ConnectionEvent::ReconnectTimerElapsed),
  )
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::EnterHibernation))
  println("hibernating=\{state_name(supervisor.state())}")
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::WakeFromHibernation))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Shutdown))
  println("closed=\{state_name(supervisor.state())}")
}
