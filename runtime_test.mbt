///|
fn runtime_identity() -> @moonfleetlink.RobotIdentity {
  @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
}

///|
fn runtime_policy() -> @moonfleetlink.ConnectionRetryPolicy {
  @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000).unwrap()
}

///|
fn runtime() -> @moonfleetlink.VdaRuntime {
  @moonfleetlink.VdaRuntime::new(runtime_identity(), runtime_policy(), 8).unwrap()
}

///|
fn runtime_order_text(
  manufacturer : String,
  order_id : String,
  update_id : Int32,
  nodes : String,
  edges : String,
) -> String {
  "{\"headerId\":30,\"timestamp\":\"2026-12-16T13:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"\{manufacturer}\",\"serialNumber\":\"0001\",\"orderId\":\"\{order_id}\",\"orderUpdateId\":\{update_id},\"nodes\":[\{nodes}],\"edges\":[\{edges}]}"
}

///|
fn runtime_order(
  manufacturer : String,
  order_id : String,
  update_id : Int32,
  nodes : String,
  edges : String,
) -> @moonfleetlink.VdaOrder raise {
  @moonfleetlink.VdaOrder::from_json(
    @json.parse(
      runtime_order_text(manufacturer, order_id, update_id, nodes, edges),
      max_nesting_depth=128,
    ) catch {
      _ => fail("runtime order JSON is invalid")
    },
  ).unwrap()
}

///|
fn runtime_initial_order() -> @moonfleetlink.VdaOrder raise {
  runtime_order(
    "KIT", "order-1", 0, "{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true,\"actions\":[]},{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":false,\"actions\":[]}",
    "{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":true,\"actions\":[]},{\"edgeId\":\"e3\",\"sequenceId\":3,\"released\":false,\"actions\":[]}",
  )
}

///|
fn runtime_update_order() -> @moonfleetlink.VdaOrder raise {
  runtime_order(
    "KIT", "order-1", 1, "{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true,\"actions\":[]},{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":true,\"actions\":[{\"actionType\":\"drop\",\"actionId\":\"a2\",\"blockingType\":\"SOFT\"}]},{\"nodeId\":\"n6\",\"sequenceId\":6,\"released\":false,\"actions\":[]}",
    "{\"edgeId\":\"e3\",\"sequenceId\":3,\"released\":true,\"actions\":[]},{\"edgeId\":\"e5\",\"sequenceId\":5,\"released\":false,\"actions\":[]}",
  )
}

///|
fn runtime_release_initial_order() -> @moonfleetlink.VdaOrder raise {
  runtime_order(
    "KIT", "order-release", 0, "{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"status\",\"actionId\":\"released-none\",\"blockingType\":\"NONE\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":false,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"horizon-node\",\"blockingType\":\"HARD\"}]},{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":false,\"actions\":[{\"actionType\":\"drop\",\"actionId\":\"removed-horizon\",\"blockingType\":\"SOFT\"}]}",
    "{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":false,\"actions\":[{\"actionType\":\"move\",\"actionId\":\"horizon-edge\",\"blockingType\":\"SOFT\"}]},{\"edgeId\":\"e3\",\"sequenceId\":3,\"released\":false,\"actions\":[]}",
  )
}

///|
fn runtime_release_update_order() -> @moonfleetlink.VdaOrder raise {
  runtime_order(
    "KIT", "order-release", 1, "{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"status\",\"actionId\":\"released-none\",\"blockingType\":\"NONE\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"horizon-node\",\"blockingType\":\"HARD\"}]},{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":false,\"actions\":[]}",
    "{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":true,\"actions\":[{\"actionType\":\"move\",\"actionId\":\"horizon-edge\",\"blockingType\":\"SOFT\"}]},{\"edgeId\":\"e3\",\"sequenceId\":3,\"released\":false,\"actions\":[]}",
  )
}

///|
fn runtime_ordered_node_order() -> @moonfleetlink.VdaOrder raise {
  runtime_order(
    "KIT", "order-ordered", 0, "{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"hard-first\",\"blockingType\":\"HARD\"},{\"actionType\":\"notify\",\"actionId\":\"none-after\",\"blockingType\":\"NONE\"}]}",
    "",
  )
}

///|
test "sans-IO runtime integrates connection orders updates and cancellation" {
  let runtime = runtime()
  assert_eq(
    runtime.process_connection(@moonfleetlink.ConnectionEvent::Connect),
    [
      @moonfleetlink.RuntimeAction::Connection(
        @moonfleetlink.ConnectionAction::ConfigureLastWill,
      ),
      @moonfleetlink.RuntimeAction::Connection(
        @moonfleetlink.ConnectionAction::StartConnect,
      ),
    ],
  )
  let first = runtime.submit_order(runtime_initial_order()).unwrap()
  assert_eq(first.acceptance.accepted_update_id, 0U)
  assert_eq(first.admitted_actions, ["a1"])
  assert_eq(first.ready_actions, ["a1"])
  assert_eq(runtime.begin_action("a1"), Ok(()))
  assert_eq(
    runtime.actions.status("a1"),
    Some(@moonfleetlink.ActionStatus::Initializing),
  )

  let updated = runtime.submit_order(runtime_update_order()).unwrap()
  assert_eq(updated.acceptance.accepted_update_id, 1U)
  assert_eq(updated.admitted_actions, ["a2"])
  assert_eq(runtime.actions.tracked_count(), 2)

  let canceled = runtime.cancel_order(None).unwrap()
  assert_eq(canceled.cancellation.order_id, "order-1")
  assert_eq(canceled.failed_actions, ["a1", "a2"])
  assert_eq(
    runtime.orders.state(),
    @moonfleetlink.OrderLifecycleState::Canceled,
  )
}

///|
test "runtime preserves same-node action order around HARD barriers" {
  let runtime = runtime()
  let accepted = runtime.submit_order(runtime_ordered_node_order()).unwrap()
  assert_eq(accepted.admitted_actions, ["hard-first", "none-after"])
  assert_eq(accepted.ready_actions, ["hard-first"])
  assert_eq(
    runtime.begin_action("none-after"),
    Err(
      @moonfleetlink.RuntimeError::InvalidAction(
        @moonfleetlink.ActionRuntimeError::ActionBlocked("hard-first"),
      ),
    ),
  )
  assert_eq(runtime.begin_action("hard-first"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(runtime.finish_action("hard-first"), Ok(()))
  assert_eq(runtime.ready_actions(), ["none-after"])
  assert_eq(runtime.begin_action("none-after"), Ok(()))
}

///|
test "runtime gates ready actions by release and synchronizes order updates" {
  let runtime = runtime()
  let initial = runtime.submit_order(runtime_release_initial_order()).unwrap()
  assert_eq(initial.admitted_actions, [
    "released-none", "horizon-edge", "horizon-node", "removed-horizon",
  ])
  assert_eq(initial.ready_actions, ["released-none"])
  assert_eq(
    runtime.begin_action("horizon-node"),
    Err(
      @moonfleetlink.RuntimeError::InvalidAction(
        @moonfleetlink.ActionRuntimeError::ActionNotReleased("horizon-node"),
      ),
    ),
  )
  assert_eq(
    runtime.begin_action("horizon-edge"),
    Err(
      @moonfleetlink.RuntimeError::InvalidAction(
        @moonfleetlink.ActionRuntimeError::ActionNotReleased("horizon-edge"),
      ),
    ),
  )

  let updated = runtime.submit_order(runtime_release_update_order()).unwrap()
  assert_eq(updated.admitted_actions, [])
  assert_eq(updated.ready_actions, [
    "released-none", "horizon-edge", "horizon-node",
  ])
  assert_eq(runtime.actions.status("removed-horizon"), None)
  assert_eq(runtime.actions.tracked_count(), 3)
  assert_eq(runtime.begin_action("horizon-edge"), Ok(()))
  assert_eq(runtime.ready_actions(), ["released-none"])
  assert_eq(
    runtime.begin_action("horizon-node"),
    Err(
      @moonfleetlink.RuntimeError::InvalidAction(
        @moonfleetlink.ActionRuntimeError::ActionBlocked("horizon-edge"),
      ),
    ),
  )
  assert_eq(runtime.finish_action("horizon-edge"), Ok(()))
  assert_eq(runtime.begin_action("released-none"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(
    runtime.begin_action("horizon-node"),
    Err(
      @moonfleetlink.RuntimeError::InvalidAction(
        @moonfleetlink.ActionRuntimeError::ActionBlocked("released-none"),
      ),
    ),
  )
  assert_eq(runtime.finish_action("released-none"), Ok(()))
  assert_eq(runtime.ready_actions(), ["horizon-node"])
  assert_eq(runtime.begin_action("horizon-node"), Ok(()))
}

///|
test "runtime rejects foreign identity duplicate updates and mismatched capacity" {
  let runtime = runtime()
  ignore(runtime.submit_order(runtime_initial_order()).unwrap())
  assert_eq(
    runtime.submit_order(runtime_initial_order()),
    Err(
      @moonfleetlink.RuntimeError::InvalidOrder(
        @moonfleetlink.OrderLifecycleError::DuplicateUpdate("order-1", 0U),
      ),
    ),
  )
  let foreign = runtime_order(
    "OTHER", "order-2", 0, "{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]}",
    "",
  )
  assert_eq(
    runtime.submit_order(foreign),
    Err(@moonfleetlink.RuntimeError::IdentityMismatch("KIT/0001", "OTHER/0001")),
  )
  let small = @moonfleetlink.VdaRuntime::new(
    runtime_identity(),
    runtime_policy(),
    1,
  ).unwrap()
  ignore(small.submit_order(runtime_initial_order()).unwrap())
  assert_eq(
    small.submit_order(runtime_update_order()),
    Err(@moonfleetlink.RuntimeError::CapacityCheckFailed),
  )
}

///|
test "runtime admits instant actions and exposes ready work" {
  let runtime = runtime()
  let message = @moonfleetlink.InstantActionsMessage::from_json(
    @json.parse(
      "{\"headerId\":31,\"timestamp\":\"2026-12-16T13:00:01.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"startPause\",\"actionId\":\"instant-1\",\"blockingType\":\"NONE\"}]}",
      max_nesting_depth=128,
    ),
  ).unwrap()
  let result = runtime.submit_instant_actions(message).unwrap()
  assert_eq(result.admitted_actions, ["instant-1"])
  assert_eq(result.ready_actions, ["instant-1"])
  assert_eq(runtime.begin_action("instant-1"), Ok(()))
}

///|
test "runtime correlates responses leases and request expiration" {
  let runtime = runtime()
  runtime.register_request("r1").unwrap()
  let message = @moonfleetlink.ResponsesMessage::from_json(
    @json.parse(
      "{\"headerId\":32,\"timestamp\":\"2026-12-16T13:00:02.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"r1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T13:01:00.000Z\"}]}",
      max_nesting_depth=128,
    ),
  ).unwrap()
  let outcomes = runtime
    .apply_responses(message, "2026-12-16T13:00:02.000Z")
    .unwrap()
  assert_eq(outcomes.length(), 1)
  assert_eq(runtime.expire_requests("2026-12-16T13:01:00.000Z"), Ok(["r1"]))
}

///|
test "runtime owns zone installation and visualization reference tracking" {
  let runtime = runtime()
  let zone = @moonfleetlink.ZoneSetMessage::from_json(
    @json.parse(
      "{\"headerId\":33,\"timestamp\":\"2026-12-16T13:00:03.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zones\":[{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10}],\"maximumSpeed\":0.5}]}}",
      max_nesting_depth=128,
    ),
  ).unwrap()
  assert_eq(runtime.install_zone_set(zone), Ok(false))
  assert_eq(runtime.activate_zone_set("map-1", "set-1"), Ok(()))
  assert_eq(runtime.zones.zones_at("map-1", 1.0, 1.0).length(), 1)
  let state = @moonfleetlink.RobotStateMessage::from_json(
    @json.parse(
      "{\"headerId\":34,\"timestamp\":\"2026-12-16T13:00:04.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"\",\"orderUpdateId\":0,\"lastNodeId\":\"\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":false,\"paused\":false,\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":80,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
      max_nesting_depth=128,
    ),
  ).unwrap()
  assert_eq(runtime.update_state(state), Ok(()))
  assert_eq(runtime.latest_state.unwrap().header.header_id, 34U)
  assert_eq(runtime.visualizations.latest_state_header_id(), Some(34U))
}

///|
test "runtime construction validates action capacity" {
  assert_eq(
    @moonfleetlink.VdaRuntime::new(runtime_identity(), runtime_policy(), 0),
    Err(
      @moonfleetlink.RuntimeError::InvalidAction(
        @moonfleetlink.ActionRuntimeError::InvalidCapacity(0),
      ),
    ),
  )
}
