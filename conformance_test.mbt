///|
fn conformance_parse(text : String) -> Json raise {
  @json.parse(text, max_nesting_depth=256) catch {
    _ => fail("conformance sample JSON is invalid")
  }
}

///|
fn conformance_order() -> String {
  "{\"headerId\":1,\"timestamp\":\"2026-12-16T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-7\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]}],\"edges\":[]}"
}

///|
fn conformance_instant() -> String {
  "{\"headerId\":2,\"timestamp\":\"2026-12-16T04:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"startPause\",\"actionId\":\"p1\",\"blockingType\":\"NONE\"}]}"
}

///|
fn conformance_state() -> String {
  "{\"headerId\":3,\"timestamp\":\"2026-12-16T06:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-7\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":false,\"paused\":false,\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":76.5,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}"
}

///|
fn conformance_visualization() -> String {
  "{\"headerId\":4,\"timestamp\":\"2026-12-16T11:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"referenceStateHeaderId\":3,\"plannedPath\":{\"trajectory\":{\"degree\":1,\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":2,\"y\":0}]}},\"mobileRobotPosition\":{\"x\":0,\"y\":0,\"theta\":0,\"mapId\":\"map-1\",\"localized\":true}}"
}

///|
fn conformance_connection() -> String {
  "{\"headerId\":5,\"timestamp\":\"2026-12-16T08:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"connectionState\":\"ONLINE\"}"
}

///|
fn conformance_factsheet() -> String {
  "{\"headerId\":6,\"timestamp\":\"2026-12-16T09:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"typeSpecification\":{\"seriesName\":\"Carrier-X\",\"mobileRobotKinematics\":\"DIFFERENTIAL\",\"mobileRobotClass\":\"CARRIER\",\"maximumLoadMass\":300,\"localizationTypes\":[\"NATURAL\"],\"navigationTypes\":[\"FREELY_NAVIGATING\"]},\"physicalParameters\":{\"minimumSpeed\":0,\"maximumSpeed\":2,\"maximumAcceleration\":1,\"maximumDeceleration\":1,\"minimumHeight\":0.2,\"maximumHeight\":1.4,\"width\":0.8,\"length\":1.2},\"protocolLimits\":{\"maximumStringLengths\":{},\"maximumArrayLengths\":{},\"timing\":{\"minimumOrderInterval\":1,\"minimumStateInterval\":0.2}},\"protocolFeatures\":{\"optionalParameters\":[],\"mobileRobotActions\":[]},\"mobileRobotGeometry\":{},\"loadSpecification\":{\"loadPositions\":[\"front\"],\"loadSets\":[]}}"
}

///|
fn conformance_zone() -> String {
  "{\"headerId\":7,\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zones\":[{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10}],\"maximumSpeed\":0.5}]}}"
}

///|
fn conformance_responses() -> String {
  "{\"headerId\":8,\"timestamp\":\"2026-12-16T12:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"r1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T12:01:00.000Z\"}]}"
}

///|
fn assert_conformance_round_trip(
  topic : @moonfleetlink.MessageTopic,
  text : String,
) -> @moonfleetlink.ConformanceAudit raise {
  let report = @moonfleetlink.audit_protocol_message(
    topic,
    conformance_parse(text),
  ).unwrap()
  assert_eq(report.topic, topic)
  assert_true(report.round_trip_equal)
  assert_eq(
    @moonfleetlink.canonicalize_protocol_message(
      topic,
      conformance_parse(report.canonical_json),
    ),
    Ok(report.canonical_json),
  )
  report
}

///|
test "conformance audit validates and round-trips all eight VDA messages" {
  let order = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::Order,
    conformance_order(),
  )
  assert_eq(order.direction, @moonfleetlink.JournalDirection::ToRobot)
  assert_eq(order.publisher, "fleet-control")
  assert_eq(order.subscriber, "mobile-robot")
  assert_eq(order.qos, "0")
  assert_eq(order.mandatory, true)

  let instant = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::InstantActions,
    conformance_instant(),
  )
  assert_eq(instant.header_id, 2U)

  let state = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::State,
    conformance_state(),
  )
  assert_eq(state.direction, @moonfleetlink.JournalDirection::FromRobot)
  assert_eq(state.mandatory, true)

  let visualization = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::Visualization,
    conformance_visualization(),
  )
  assert_eq(visualization.publisher, "mobile-robot")
  assert_eq(visualization.subscriber, "visualization-system")
  assert_eq(visualization.mandatory, false)

  let connection = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::Connection,
    conformance_connection(),
  )
  assert_eq(connection.publisher, "broker-or-mobile-robot")
  assert_eq(connection.qos, "1")

  let factsheet = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::Factsheet,
    conformance_factsheet(),
  )
  assert_eq(factsheet.header_id, 6U)

  let zone = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::ZoneSet,
    conformance_zone(),
  )
  assert_eq(zone.mandatory, false)

  let responses = assert_conformance_round_trip(
    @moonfleetlink.MessageTopic::Responses,
    conformance_responses(),
  )
  assert_eq(responses.qos, "0")
  let fields = match responses.to_json() {
    Json::Object(fields) => fields
    _ => fail("conformance audit must serialize as an object")
  }
  assert_eq(fields.get("topic"), Some(Json::string("responses")))
  assert_eq(fields.get("roundTripEqual"), Some(Json::boolean(true)))
}

///|
test "protocol coverage matrix exposes all topics required fields and features" {
  let rows = @moonfleetlink.protocol_coverage()
  assert_eq(rows.length(), 8)
  for row in rows {
    assert_eq(row.supported, true)
    assert_eq(row.round_trip_tested, true)
    assert_eq(row.schema_name, "\{row.topic.name()}.schema")
    assert_true(row.required_fields.contains("headerId"))
    assert_true(row.required_fields.contains("timestamp"))
  }
  assert_true(rows[0].summary_line().contains("required_fields=headerId"))
  assert_true(rows[0].summary_line().contains("nodes,edges"))
  assert_true(rows[6].summary_line().contains("topic=zoneSet"))
  assert_true(rows[7].summary_line().contains("mandatory=false"))
  let fields = match rows[0].to_json() {
    Json::Object(fields) => fields
    _ => fail("coverage row must serialize as an object")
  }
  assert_eq(fields.get("topic"), Some(Json::string("order")))
  assert_eq(fields.get("supported"), Some(Json::boolean(true)))
}

///|
test "conformance audit rejects missing required fields and domain violations" {
  let missing_order_id = @moonfleetlink.audit_protocol_message(
    @moonfleetlink.MessageTopic::Order,
    conformance_parse(
      "{\"headerId\":1,\"timestamp\":\"2026-12-16T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]}],\"edges\":[]}",
    ),
  )
  assert_eq(
    missing_order_id,
    Err(@moonfleetlink.VdaError::MissingField("orderId")),
  )
  let illegal_driving = @moonfleetlink.audit_protocol_message(
    @moonfleetlink.MessageTopic::State,
    conformance_parse(
      "{\"headerId\":3,\"timestamp\":\"2026-12-16T06:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"\",\"orderUpdateId\":0,\"lastNodeId\":\"\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":true,\"paused\":true,\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":50,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
    ),
  )
  assert_eq(
    illegal_driving,
    Err(@moonfleetlink.VdaError::InvalidField("driving")),
  )
}

///|
test "CLI audit canonical coverage and integration expose conformance entrypoints" {
  let audit = @moonfleetlink.run_cli(["audit", "order", conformance_order()])
  assert_eq(audit.exit_code, 0)
  assert_true(audit.stdout.contains("topic=order schema=order.schema"))
  assert_true(audit.stdout.contains("direction=TO_ROBOT"))
  assert_true(audit.stdout.contains("qos=0 mandatory=true"))
  assert_true(audit.stdout.contains("round_trip=true"))
  let invalid_audit = @moonfleetlink.run_cli([
    "audit",
    "unknown",
    conformance_order(),
  ])
  assert_eq(invalid_audit.exit_code, 2)
  assert_true(invalid_audit.stderr.contains("unknown VDA 5050 topic"))

  let canonical = @moonfleetlink.run_cli([
    "canonical",
    "state",
    conformance_state(),
  ])
  assert_eq(canonical.exit_code, 0)
  assert_true(canonical.stdout.contains("\"operatingMode\":\"AUTOMATIC\""))
  assert_false(canonical.stdout.contains("\n"))
  let canonical_invalid = @moonfleetlink.run_cli(["canonical", "state", "{bad"])
  assert_eq(canonical_invalid.exit_code, 2)
  assert_true(canonical_invalid.stderr.contains("not valid JSON"))

  let coverage = @moonfleetlink.run_cli(["coverage"])
  assert_eq(coverage.exit_code, 0)
  assert_eq(coverage.stdout.split("\n").collect().length(), 8)
  assert_true(coverage.stdout.contains("topic=responses"))
  assert_true(coverage.stdout.contains("supported=true round_trip=true"))

  let integration = @moonfleetlink.run_cli(["integration", "KIT", "0001"])
  assert_eq(integration.exit_code, 0)
  assert_eq(integration.stdout.split("\n").collect().length(), 9)
  assert_true(
    integration.stdout.contains("vda5050/v3/KIT/0001/order direction=TO_ROBOT"),
  )
  assert_true(
    integration.stdout.contains(
      "vda5050/v3/KIT/0001/connection direction=FROM_ROBOT",
    ),
  )
  assert_true(integration.stdout.contains("topics=8"))
}
