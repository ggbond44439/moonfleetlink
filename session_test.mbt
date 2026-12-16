///|
fn session_json(text : String) -> Json raise {
  @json.parse(text, max_nesting_depth=128) catch {
    _ => fail("session test JSON is invalid")
  }
}

///|
fn session_message(
  topic : @moonfleetlink.MessageTopic,
  text : String,
) -> @moonfleetlink.SessionMessage raise {
  @moonfleetlink.SessionMessage::from_topic_json(topic, session_json(text)).unwrap()
}

///|
fn session_order() -> @moonfleetlink.SessionMessage raise {
  session_message(
    @moonfleetlink.MessageTopic::Order,
    "{\"headerId\":20,\"timestamp\":\"2026-12-16T13:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":false,\"actions\":[]}]}",
  )
}

///|
fn session_state(
  serial : String,
  header_id : Int32,
  timestamp : String,
) -> @moonfleetlink.SessionMessage raise {
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"\{timestamp}\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":false,\"paused\":false,\"newBaseRequest\":false,\"actionStates\":[{\"actionId\":\"a1\",\"actionType\":\"pick\",\"actionStatus\":\"RUNNING\"}],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":80,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}"
  session_message(@moonfleetlink.MessageTopic::State, text)
}

///|
fn session_connection(
  serial : String,
  header_id : Int32,
  timestamp : String,
  state : String,
) -> @moonfleetlink.SessionMessage raise {
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"\{timestamp}\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"connectionState\":\"\{state}\"}"
  session_message(@moonfleetlink.MessageTopic::Connection, text)
}

///|
fn session_zone() -> @moonfleetlink.SessionMessage raise {
  session_message(
    @moonfleetlink.MessageTopic::ZoneSet,
    "{\"headerId\":32,\"timestamp\":\"2026-12-16T13:00:03.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zones\":[{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10}],\"maximumSpeed\":0.5}]}}",
  )
}

///|
fn session_responses() -> @moonfleetlink.SessionMessage raise {
  session_message(
    @moonfleetlink.MessageTopic::Responses,
    "{\"headerId\":31,\"timestamp\":\"2026-12-16T13:00:02.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"r1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T13:05:00.000Z\"}]}",
  )
}

///|
fn session_visualization() -> @moonfleetlink.SessionMessage raise {
  session_message(
    @moonfleetlink.MessageTopic::Visualization,
    "{\"headerId\":33,\"timestamp\":\"2026-12-16T13:00:04.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"referenceStateHeaderId\":30,\"plannedPath\":{\"trajectory\":{\"degree\":1,\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":2,\"y\":0}]}},\"mobileRobotPosition\":{\"x\":1,\"y\":0,\"theta\":0,\"mapId\":\"map-1\",\"localized\":true}}",
  )
}

///|
fn session_instant() -> @moonfleetlink.SessionMessage raise {
  session_message(
    @moonfleetlink.MessageTopic::InstantActions,
    "{\"headerId\":34,\"timestamp\":\"2026-12-16T13:00:05.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"stateRequest\",\"actionId\":\"i1\",\"blockingType\":\"NONE\"}]}",
  )
}

///|
fn session_factsheet() -> @moonfleetlink.SessionMessage raise {
  session_message(
    @moonfleetlink.MessageTopic::Factsheet,
    "{\"headerId\":10,\"timestamp\":\"2026-12-16T12:59:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"typeSpecification\":{\"seriesName\":\"Carrier-X\",\"mobileRobotKinematics\":\"DIFFERENTIAL\",\"mobileRobotClass\":\"CARRIER\",\"maximumLoadMass\":300,\"localizationTypes\":[\"NATURAL\"],\"navigationTypes\":[\"FREELY_NAVIGATING\"]},\"physicalParameters\":{\"minimumSpeed\":0,\"maximumSpeed\":2,\"maximumAcceleration\":1,\"maximumDeceleration\":1,\"minimumHeight\":0.2,\"maximumHeight\":1.4,\"width\":0.8,\"length\":1.2},\"protocolLimits\":{\"maximumStringLengths\":{},\"maximumArrayLengths\":{},\"timing\":{\"minimumOrderInterval\":1,\"minimumStateInterval\":0.2}},\"protocolFeatures\":{\"optionalParameters\":[],\"mobileRobotActions\":[]},\"mobileRobotGeometry\":{},\"loadSpecification\":{\"loadPositions\":[\"front\"],\"loadSets\":[]}}",
  )
}

///|
fn session_policy() -> @moonfleetlink.ConnectionRetryPolicy {
  @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000).unwrap()
}

///|
fn session_journal() -> @moonfleetlink.SessionJournal raise {
  let journal = @moonfleetlink.SessionJournal::new(capacity=20).unwrap()
  ignore(
    journal
    .append(
      @moonfleetlink.JournalDirection::FromRobot,
      session_connection("0001", 10, "2026-12-16T13:00:00.500Z", "ONLINE"),
    )
    .unwrap(),
  )
  ignore(
    journal
    .append(@moonfleetlink.JournalDirection::ToRobot, session_order())
    .unwrap(),
  )
  ignore(
    journal
    .append(
      @moonfleetlink.JournalDirection::FromRobot,
      session_state("0001", 30, "2026-12-16T13:00:01.000Z"),
    )
    .unwrap(),
  )
  ignore(
    journal
    .append(@moonfleetlink.JournalDirection::ToRobot, session_responses())
    .unwrap(),
  )
  ignore(
    journal
    .append(@moonfleetlink.JournalDirection::ToRobot, session_zone())
    .unwrap(),
  )
  ignore(
    journal
    .append(@moonfleetlink.JournalDirection::FromRobot, session_visualization())
    .unwrap(),
  )
  journal
}

///|
test "session journal enforces capacity direction and contiguous sequence" {
  let journal = @moonfleetlink.SessionJournal::new(capacity=2).unwrap()
  let first = journal
    .append(@moonfleetlink.JournalDirection::ToRobot, session_order())
    .unwrap()
  assert_eq(first.sequence, 0U)
  assert_eq(
    journal.append(@moonfleetlink.JournalDirection::FromRobot, session_order()),
    Err(
      @moonfleetlink.JournalError::DirectionMismatch(
        @moonfleetlink.JournalDirection::ToRobot,
        @moonfleetlink.JournalDirection::FromRobot,
      ),
    ),
  )
  let second = journal
    .append(
      @moonfleetlink.JournalDirection::FromRobot,
      session_state("0001", 30, "2026-12-16T13:00:01.000Z"),
    )
    .unwrap()
  assert_eq(second.sequence, 1U)
  assert_eq(journal.remaining(), 0)
  assert_eq(
    journal.append(
      @moonfleetlink.JournalDirection::FromRobot,
      session_connection("0001", 11, "2026-12-16T13:00:02.000Z", "ONLINE"),
    ),
    Err(@moonfleetlink.JournalError::CapacityExceeded(2)),
  )
  assert_eq(journal.validate(), Ok(()))
  journal.clear()
  assert_true(journal.is_empty())
  assert_eq(journal.remaining(), 2)
}

///|
test "session envelopes round-trip all eight VDA topics" {
  let messages : Array[@moonfleetlink.SessionMessage] = [
    session_order(),
    session_instant(),
    session_state("0001", 30, "2026-12-16T13:00:01.000Z"),
    session_visualization(),
    session_connection("0001", 10, "2026-12-16T13:00:00.000Z", "ONLINE"),
    session_factsheet(),
    session_zone(),
    session_responses(),
  ]
  for message in messages {
    let encoded = message.to_envelope_json()
    assert_eq(
      @moonfleetlink.SessionMessage::from_envelope_json(encoded),
      Ok(message),
    )
  }
}

///|
test "session journal JSON round-trips ordered bidirectional entries" {
  let journal = session_journal()
  let encoded = journal.to_json()
  let restored = @moonfleetlink.SessionJournal::from_json(encoded, capacity=20).unwrap()
  assert_eq(restored, journal)
  assert_eq(restored.entry_count(), 6)
  assert_eq(restored.validate(), Ok(()))
}

///|
test "session replay deterministically reconstructs runtime and fleet state" {
  let journal = session_journal()
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let first = journal
    .replay(identity, session_policy(), 8, stale_after_ms=Some(10_000L))
    .unwrap()
  let second = journal
    .replay(identity, session_policy(), 8, stale_after_ms=Some(10_000L))
    .unwrap()
  let snapshot = first.snapshot
  assert_eq(first.applied_entries, 6)
  assert_eq(snapshot.last_sequence, Some(5U))
  assert_eq(snapshot.entry_count, 6)
  assert_eq(
    snapshot.connection_supervisor,
    @moonfleetlink.ConnectionSupervisorState::Initial,
  )
  assert_eq(snapshot.order_state, @moonfleetlink.OrderLifecycleState::Active)
  assert_eq(snapshot.order_id, Some("order-1"))
  assert_eq(snapshot.order_update_id, Some(0U))
  assert_eq(snapshot.decision_sequence_id, Some(0U))
  assert_eq(snapshot.action_count, 1)
  assert_eq(snapshot.ready_actions, ["a1"])
  assert_eq(snapshot.requests.length(), 1)
  assert_eq(snapshot.requests[0].status, @moonfleetlink.RequestStatus::Granted)
  assert_eq(snapshot.installed_zone_sets, 1)
  assert_eq(snapshot.active_zone_sets, 1)
  assert_eq(snapshot.latest_state_header_id, Some(30U))
  assert_eq(snapshot.last_visualization_header_id, Some(33U))
  assert_eq(snapshot.fleet_robot_count, 1)
  assert_eq(snapshot.fleet_online_robots, 1)
  assert_eq(snapshot.fleet_busy_robots, 1)
  assert_eq(snapshot.fleet_active_orders, 1)
  assert_eq(snapshot.fleet_stale_robots, 0)
  assert_eq(snapshot.last_message_timestamp, Some("2026-12-16T13:00:04.000Z"))
  assert_eq(first.runtime.ready_actions(), ["a1"])
  assert_eq(snapshot.diff(second.snapshot), { equal: true, differences: [], })
}

///|
test "session snapshot diff reports semantic and sequence changes" {
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let baseline = session_journal()
    .replay(identity, session_policy(), 8)
    .unwrap()
  let extended = session_journal()
  ignore(
    extended
    .append(@moonfleetlink.JournalDirection::ToRobot, session_instant())
    .unwrap(),
  )
  let changed = extended.replay(identity, session_policy(), 8).unwrap()
  let diff = baseline.snapshot.diff(changed.snapshot)
  assert_false(diff.equal)
  assert_true(diff.differences.length() > 0)
  assert_true(diff.differences.join("\n").contains("action_count"))
  assert_eq(changed.snapshot.action_count, 2)
  assert_eq(changed.snapshot.ready_actions, ["a1", "i1"])
}

///|
test "session snapshot serializes deterministic health and protocol totals" {
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let snapshot = session_journal()
    .replay(identity, session_policy(), 8)
    .unwrap().snapshot
  let fields = match snapshot.to_json() {
    Json::Object(fields) => fields
    _ => fail("snapshot must serialize as an object")
  }
  assert_eq(fields.get("orderState"), Some(Json::string("ACTIVE")))
  assert_eq(fields.get("fleetOnlineRobots"), Some(@json.to_json(1)))
  assert_eq(fields.get("activeZoneSets"), Some(@json.to_json(1)))
}

///|
test "session replay rejects corrupted sequence and foreign robot identity" {
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let corrupted = session_journal()
  corrupted.entries[2] = { ..corrupted.entries[2], sequence: 9U, }
  assert_eq(
    corrupted.replay(identity, session_policy(), 8),
    Err(
      @moonfleetlink.SessionReplayError::Journal(
        @moonfleetlink.JournalError::SequenceMismatch(2U, 9U),
      ),
    ),
  )
  let foreign = @moonfleetlink.SessionJournal::new(capacity=4).unwrap()
  ignore(
    foreign
    .append(
      @moonfleetlink.JournalDirection::FromRobot,
      session_state("0002", 30, "2026-12-16T13:00:01.000Z"),
    )
    .unwrap(),
  )
  assert_eq(
    foreign.replay(identity, session_policy(), 8),
    Err(
      @moonfleetlink.SessionReplayError::IdentityMismatch(
        "KIT/0001", "KIT/0002",
      ),
    ),
  )
}

///|
test "session journal validates construction and imported JSON shape" {
  assert_eq(
    @moonfleetlink.SessionJournal::new(capacity=0),
    Err(@moonfleetlink.JournalError::InvalidCapacity(0)),
  )
  assert_eq(
    @moonfleetlink.SessionJournal::from_json(Json::string("bad")),
    Err(
      @moonfleetlink.JournalError::InvalidEntry("journal must be a JSON array"),
    ),
  )
}
