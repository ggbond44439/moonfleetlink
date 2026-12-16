///|
fn simulator_parse(
  topic : @moonfleetlink.MessageTopic,
  text : String,
) -> @moonfleetlink.SessionMessage raise {
  let value = @json.parse(text, max_nesting_depth=256) catch {
    _ => fail("simulator test JSON is invalid")
  }
  @moonfleetlink.SessionMessage::from_topic_json(topic, value).unwrap()
}

///|
fn simulator_order(
  serial : String,
  header_id : Int32,
  timestamp : String,
  order_id : String,
) -> @moonfleetlink.VdaOrder raise {
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"\{timestamp}\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"orderId\":\"\{order_id}\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]}],\"edges\":[]}"
  match simulator_parse(@moonfleetlink.MessageTopic::Order, text) {
    @moonfleetlink.SessionMessage::Order(order) => order
    _ => fail("expected order message")
  }
}

///|
fn simulator_instant(
  header_id : Int32,
  timestamp : String,
  action_id : String,
) -> @moonfleetlink.InstantActionsMessage raise {
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"\{timestamp}\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"stateRequest\",\"actionId\":\"\{action_id}\",\"blockingType\":\"NONE\"}]}"
  match simulator_parse(@moonfleetlink.MessageTopic::InstantActions, text) {
    @moonfleetlink.SessionMessage::InstantActions(message) => message
    _ => fail("expected instant actions message")
  }
}

///|
fn simulator_new(
  capacity : Int32,
  journal_capacity : Int32,
) -> @moonfleetlink.TwoSidedSimulator {
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let policy = @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000).unwrap()
  @moonfleetlink.TwoSidedSimulator::new(
    identity,
    policy,
    capacity,
    journal_capacity~,
    stale_after_ms=Some(10_000L),
  ).unwrap()
}

///|
test "reference two-sided delivery scenario closes every protocol loop" {
  let report = @moonfleetlink.reference_delivery_scenario().unwrap()
  assert_eq(report.order_id, "scenario-order")
  assert_eq(report.published_states, 4)
  assert_eq(report.completed_actions, 1)
  assert_eq(report.granted_requests, 1)
  assert_eq(report.active_zone_sets, 1)
  assert_eq(report.journal_entries, 9)
  assert_eq(
    report.final_order_state,
    @moonfleetlink.OrderLifecycleState::Completed,
  )
  assert_eq(report.fleet_total, 1)
  assert_eq(report.fleet_online, 1)
  assert_eq(report.replay_equal, true)
}

///|
test "simulator connection publications drive fleet online and offline state" {
  let simulator = simulator_new(8, 16)
  ignore(
    simulator
    .publish_connection(
      "2026-12-16T18:00:00.000Z",
      @moonfleetlink.VdaConnectionState::Online,
    )
    .unwrap(),
  )
  let online = simulator.fleet.report("2026-12-16T18:00:01.000Z").unwrap()
  assert_eq(online.total_robots, 1)
  assert_eq(online.online_robots, 1)
  ignore(
    simulator
    .publish_connection(
      "2026-12-16T18:00:02.000Z",
      @moonfleetlink.VdaConnectionState::Offline,
    )
    .unwrap(),
  )
  let offline = simulator.fleet.report("2026-12-16T18:00:03.000Z").unwrap()
  assert_eq(offline.online_robots, 0)
  assert_eq(offline.offline_robots, 1)
  assert_eq(offline.robots[0].health, @moonfleetlink.FleetHealth::Offline)
}

///|
test "simulator journal capacity is checked before runtime mutation" {
  let simulator = simulator_new(8, 1)
  ignore(
    simulator
    .publish_connection(
      "2026-12-16T18:00:00.000Z",
      @moonfleetlink.VdaConnectionState::Online,
    )
    .unwrap(),
  )
  let order = simulator_order(
    "0001", 20, "2026-12-16T18:00:01.000Z", "order-capacity",
  )
  assert_eq(
    simulator.dispatch_order(order),
    Err(
      @moonfleetlink.SimulationError::Journal(
        @moonfleetlink.JournalError::CapacityExceeded(1),
      ),
    ),
  )
  assert_eq(
    simulator.robot.orders.state,
    @moonfleetlink.OrderLifecycleState::Idle,
  )
  assert_eq(simulator.robot.actions.tracked_count(), 0)
  assert_eq(simulator.journal.entry_count(), 1)
}

///|
test "simulator telemetry separates instant actions and rejects unsafe driving" {
  let simulator = simulator_new(8, 16)
  let instant = simulator_instant(10, "2026-12-16T18:00:00.000Z", "status-1")
  let result = simulator.dispatch_instant_actions(instant).unwrap()
  assert_eq(result.admitted_actions, ["status-1"])
  let state = simulator
    .publish_state(
      "2026-12-16T18:00:01.000Z",
      driving=true,
      state_of_charge=64.0,
    )
    .unwrap()
  assert_eq(state.action_states.length(), 0)
  assert_eq(state.instant_action_states.length(), 1)
  assert_eq(state.instant_action_states[0].action_id, "status-1")
  assert_eq(
    simulator.publish_state(
      "2026-12-16T18:00:02.000Z",
      driving=true,
      paused=true,
    ),
    Err(
      @moonfleetlink.SimulationError::Protocol(
        @moonfleetlink.VdaError::InvalidField("driving"),
      ),
    ),
  )
}

///|
test "simulator rejects foreign robot orders without journaling" {
  let simulator = simulator_new(8, 16)
  let foreign = simulator_order(
    "0002", 20, "2026-12-16T18:00:00.000Z", "foreign-order",
  )
  assert_eq(
    simulator.dispatch_order(foreign),
    Err(
      @moonfleetlink.SimulationError::Runtime(
        @moonfleetlink.RuntimeError::IdentityMismatch("KIT/0001", "KIT/0002"),
      ),
    ),
  )
  assert_eq(simulator.journal.entry_count(), 0)
  assert_eq(simulator.robot.actions.tracked_count(), 0)
}

///|
test "simulator visualization requires a published reference state" {
  let simulator = simulator_new(8, 16)
  let position : @moonfleetlink.RobotPosition = {
    x: 1.0,
    y: 2.0,
    theta: 0.0,
    map_id: "map-1",
    localized: true,
    localization_score: None,
    deviation_range: None,
  }
  assert_eq(
    simulator.publish_visualization("2026-12-16T18:00:00.000Z", position),
    Err(
      @moonfleetlink.SimulationError::Runtime(
        @moonfleetlink.RuntimeError::Visualization(
          @moonfleetlink.VisualizationError::NoReferenceState,
        ),
      ),
    ),
  )
  assert_eq(simulator.journal.entry_count(), 0)
}
