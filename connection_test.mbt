///|
fn connection_retry_policy(
  max_attempts : Int32,
) -> @moonfleetlink.ConnectionRetryPolicy {
  @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000, max_attempts~).unwrap()
}

///|
fn connection_json(state : String) -> Json raise {
  @json.parse(
    "{\"headerId\":3,\"timestamp\":\"2026-12-16T08:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"connectionState\":\"\{state}\"}",
  ) catch {
    _ => fail("connection test JSON is invalid")
  }
}

///|
test "OperatingMode parses all VDA modes and gates order acceptance" {
  let modes = [
    "STARTUP", "AUTOMATIC", "SEMIAUTOMATIC", "INTERVENED", "MANUAL", "SERVICE", "TEACH_IN",
  ]
  for mode in modes {
    let parsed = @moonfleetlink.OperatingMode::parse(mode).unwrap()
    assert_eq(parsed.name(), mode)
  }
  assert_true(@moonfleetlink.OperatingMode::Automatic.accepts_orders())
  assert_true(@moonfleetlink.OperatingMode::Semiautomatic.accepts_orders())
  assert_false(@moonfleetlink.OperatingMode::Manual.accepts_orders())
  assert_eq(@moonfleetlink.OperatingMode::parse("UNKNOWN"), None)
}

///|
test "connection state messages round-trip all four states" {
  for name in ["ONLINE", "OFFLINE", "HIBERNATING", "CONNECTION_BROKEN"] {
    let message = @moonfleetlink.ConnectionStateMessage::from_json(
      connection_json(name),
    ).unwrap()
    assert_eq(
      @moonfleetlink.ConnectionStateMessage::from_json(message.to_json()),
      Ok(message),
    )
  }
  assert_eq(
    @moonfleetlink.ConnectionStateMessage::from_json(
      connection_json("DISCONNECTED"),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("connectionState")),
  )
}

///|
test "connection retry policy validates bounds and caps exponential delay" {
  assert_eq(
    @moonfleetlink.ConnectionRetryPolicy::new(0, 1_000),
    Err(@moonfleetlink.VdaError::InvalidLimits("connectionRetryPolicy")),
  )
  assert_eq(
    @moonfleetlink.ConnectionRetryPolicy::new(2_000, 1_000),
    Err(@moonfleetlink.VdaError::InvalidLimits("connectionRetryPolicy")),
  )
  assert_eq(
    @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000, max_attempts=-1),
    Err(@moonfleetlink.VdaError::InvalidLimits("connectionRetryPolicy")),
  )
  let policy = connection_retry_policy(0)
  assert_eq(policy.delay_for_attempt(1), 100)
  assert_eq(policy.delay_for_attempt(2), 200)
  assert_eq(policy.delay_for_attempt(3), 400)
  assert_eq(policy.delay_for_attempt(4), 800)
  assert_eq(policy.delay_for_attempt(5), 1_000)
  assert_eq(policy.delay_for_attempt(100), 1_000)
}

///|
test "connection supervisor configures last will and publishes online state" {
  let supervisor = @moonfleetlink.ConnectionSupervisor::new(
    connection_retry_policy(3),
  )
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Connect), [
    @moonfleetlink.ConnectionAction::ConfigureLastWill,
    @moonfleetlink.ConnectionAction::StartConnect,
  ])
  assert_eq(
    supervisor.state(),
    @moonfleetlink.ConnectionSupervisorState::Connecting,
  )
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected), [
    @moonfleetlink.ConnectionAction::PublishRetained(
      @moonfleetlink.VdaConnectionState::Online,
    ),
    @moonfleetlink.ConnectionAction::ResumeStateMessages,
  ])
  assert_eq(
    supervisor.state(),
    @moonfleetlink.ConnectionSupervisorState::Online,
  )
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Connect), [
    @moonfleetlink.ConnectionAction::RejectedEvent(
      "Connect",
      @moonfleetlink.ConnectionSupervisorState::Online,
    ),
  ])
}

///|
test "broker loss observes broken connection and schedules reconnect backoff" {
  let supervisor = @moonfleetlink.ConnectionSupervisor::new(
    connection_retry_policy(3),
  )
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connect))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected))
  assert_eq(
    supervisor.handle(@moonfleetlink.ConnectionEvent::BrokerLost("wifi")),
    [
      @moonfleetlink.ConnectionAction::ObserveConnectionBroken,
      @moonfleetlink.ConnectionAction::ScheduleReconnect(100, 1),
    ],
  )
  assert_eq(supervisor.reconnect_attempt(), 1)
  assert_eq(supervisor.last_error(), Some("wifi"))
  assert_eq(
    supervisor.handle(@moonfleetlink.ConnectionEvent::ReconnectTimerElapsed),
    [@moonfleetlink.ConnectionAction::StartConnect],
  )
  assert_eq(
    supervisor.handle(@moonfleetlink.ConnectionEvent::ConnectFailed("timeout")),
    [@moonfleetlink.ConnectionAction::ScheduleReconnect(200, 2)],
  )
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected), [
    @moonfleetlink.ConnectionAction::PublishRetained(
      @moonfleetlink.VdaConnectionState::Online,
    ),
    @moonfleetlink.ConnectionAction::ResumeStateMessages,
  ])
  assert_eq(supervisor.reconnect_attempt(), 0)
}

///|
test "retry exhaustion closes a broken connection cleanly" {
  let supervisor = @moonfleetlink.ConnectionSupervisor::new(
    connection_retry_policy(2),
  )
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connect))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::BrokerLost("drop")))
  assert_eq(
    supervisor.handle(
      @moonfleetlink.ConnectionEvent::ConnectFailed("still down"),
    ),
    [@moonfleetlink.ConnectionAction::ScheduleReconnect(200, 2)],
  )
  ignore(
    supervisor.handle(@moonfleetlink.ConnectionEvent::ReconnectTimerElapsed),
  )
  assert_eq(
    supervisor.handle(
      @moonfleetlink.ConnectionEvent::ConnectFailed("exhausted"),
    ),
    [
      @moonfleetlink.ConnectionAction::ObserveConnectionBroken,
      @moonfleetlink.ConnectionAction::CloseConnection,
      @moonfleetlink.ConnectionAction::CancelReconnect,
    ],
  )
  assert_eq(
    supervisor.state(),
    @moonfleetlink.ConnectionSupervisorState::Broken,
  )
}

///|
test "graceful disconnect publishes retained offline and pauses state output" {
  let supervisor = @moonfleetlink.ConnectionSupervisor::new(
    connection_retry_policy(3),
  )
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connect))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected))
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Disconnect), [
    @moonfleetlink.ConnectionAction::PublishRetained(
      @moonfleetlink.VdaConnectionState::Offline,
    ),
    @moonfleetlink.ConnectionAction::PauseStateMessages,
    @moonfleetlink.ConnectionAction::CancelReconnect,
    @moonfleetlink.ConnectionAction::CloseConnection,
  ])
  assert_eq(
    supervisor.state(),
    @moonfleetlink.ConnectionSupervisorState::Offline,
  )
}

///|
test "hibernation pauses state output and requires wake before shutdown" {
  let supervisor = @moonfleetlink.ConnectionSupervisor::new(
    connection_retry_policy(3),
  )
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connect))
  ignore(supervisor.handle(@moonfleetlink.ConnectionEvent::Connected))
  assert_eq(
    supervisor.handle(@moonfleetlink.ConnectionEvent::EnterHibernation),
    [
      @moonfleetlink.ConnectionAction::PublishRetained(
        @moonfleetlink.VdaConnectionState::Hibernating,
      ),
      @moonfleetlink.ConnectionAction::PauseStateMessages,
    ],
  )
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Shutdown), [
    @moonfleetlink.ConnectionAction::RejectedEvent(
      "WakeBeforeShutdown",
      @moonfleetlink.ConnectionSupervisorState::Hibernating,
    ),
  ])
  assert_eq(
    supervisor.handle(@moonfleetlink.ConnectionEvent::WakeFromHibernation),
    [
      @moonfleetlink.ConnectionAction::PublishRetained(
        @moonfleetlink.VdaConnectionState::Online,
      ),
      @moonfleetlink.ConnectionAction::ResumeStateMessages,
    ],
  )
  assert_eq(supervisor.handle(@moonfleetlink.ConnectionEvent::Shutdown), [
    @moonfleetlink.ConnectionAction::PublishRetained(
      @moonfleetlink.VdaConnectionState::Offline,
    ),
    @moonfleetlink.ConnectionAction::PauseStateMessages,
    @moonfleetlink.ConnectionAction::CancelReconnect,
    @moonfleetlink.ConnectionAction::CloseConnection,
  ])
  assert_eq(
    supervisor.state(),
    @moonfleetlink.ConnectionSupervisorState::Closed,
  )
}
