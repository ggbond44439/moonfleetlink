///|
fn example_message(
  topic : @moonfleetlink.MessageTopic,
  text : String,
) -> @moonfleetlink.SessionMessage raise {
  let parsed = @json.parse(text, max_nesting_depth=128) catch {
    _ => fail("embedded session replay JSON is invalid")
  }
  @moonfleetlink.SessionMessage::from_topic_json(topic, parsed).unwrap()
}

///|
fn main raise {
  let journal = @moonfleetlink.SessionJournal::new(capacity=32).unwrap()
  let order = example_message(
    @moonfleetlink.MessageTopic::Order,
    "{\"headerId\":20,\"timestamp\":\"2026-12-16T15:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-7\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"pick-1\",\"blockingType\":\"HARD\"}]}],\"edges\":[]}",
  )
  let state = example_message(
    @moonfleetlink.MessageTopic::State,
    "{\"headerId\":30,\"timestamp\":\"2026-12-16T15:00:01.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-7\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":false,\"paused\":false,\"newBaseRequest\":false,\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":73,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
  )
  let connection = example_message(
    @moonfleetlink.MessageTopic::Connection,
    "{\"headerId\":11,\"timestamp\":\"2026-12-16T15:00:00.500Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"connectionState\":\"ONLINE\"}",
  )
  ignore(
    journal
    .append(@moonfleetlink.JournalDirection::FromRobot, connection)
    .unwrap(),
  )
  ignore(
    journal.append(@moonfleetlink.JournalDirection::ToRobot, order).unwrap(),
  )
  ignore(
    journal.append(@moonfleetlink.JournalDirection::FromRobot, state).unwrap(),
  )
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let policy = @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000).unwrap()
  let first = journal
    .replay(identity, policy, 8, stale_after_ms=Some(10_000L))
    .unwrap()
  let second = journal
    .replay(identity, policy, 8, stale_after_ms=Some(10_000L))
    .unwrap()
  let diff = first.snapshot.diff(second.snapshot)
  println(
    "entries=\{first.applied_entries} order_state=\{first.snapshot.order_id.unwrap()} ready=\{first.snapshot.ready_actions.join(",")} online=\{first.snapshot.fleet_online_robots} deterministic=\{diff.equal}",
  )
}
