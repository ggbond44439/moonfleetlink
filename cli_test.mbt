///|
test "CLI validates a VDA message header" {
  let output = @moonfleetlink.run_cli([
    "header", "{\"headerId\":7,\"timestamp\":\"2017-04-15T11:40:03.123Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(
    output.stdout,
    "header_id=7 version=3.0.1 manufacturer=KIT serial=0001 timestamp=2017-04-15T11:40:03.123Z",
  )
}

///|
test "CLI constructs and parses standard topics" {
  let constructed = @moonfleetlink.run_cli([
    "topic", "vda5050", "3", "KIT", "0001", "connection",
  ])
  assert_eq(constructed.exit_code, 0)
  assert_eq(
    constructed.stdout,
    "vda5050/v3/KIT/0001/connection publisher=broker-or-mobile-robot subscriber=fleet-control qos=1",
  )
  let parsed = @moonfleetlink.run_cli([
    "topic-parse", "vda5050/v3/KIT/0001/state",
  ])
  assert_eq(parsed.exit_code, 0)
  assert_eq(
    parsed.stdout,
    "interface=vda5050 major=v3 manufacturer=KIT serial=0001 topic=state schema=state.schema",
  )
}

///|
test "CLI lists all topics and rejects malformed input" {
  let topics = @moonfleetlink.run_cli(["topics"])
  assert_eq(topics.exit_code, 0)
  assert_eq(topics.stdout.split("\n").collect().length(), 8)
  let invalid = @moonfleetlink.run_cli([
    "topic-parse", "vda5050/v3/KIT/0001/unknown",
  ])
  assert_eq(invalid.exit_code, 2)
  assert_true(invalid.stderr.contains("unknown VDA 5050 topic"))
}

///|
test "CLI audits a valid order graph" {
  let output = @moonfleetlink.run_cli([
    "order", "{\"headerId\":1,\"timestamp\":\"2026-12-16T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-7\",\"orderUpdateId\":2,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":false,\"actions\":[]}]}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(
    output.stdout,
    "order_id=order-7 update=2 nodes=2 edges=1 base_end=0",
  )
  let invalid = @moonfleetlink.run_cli([
    "order", "{\"headerId\":1,\"timestamp\":\"2026-12-16T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"bad\",\"orderUpdateId\":0,\"nodes\":[],\"edges\":[]}",
  ])
  assert_eq(invalid.exit_code, 2)
  assert_true(invalid.stderr.contains("requires at least one node"))
}

///|
test "CLI audits instant actions and rejects non-NONE blocking" {
  let output = @moonfleetlink.run_cli([
    "instant", "{\"headerId\":8,\"timestamp\":\"2026-12-16T04:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"startPause\",\"actionId\":\"p1\",\"blockingType\":\"NONE\"},{\"actionType\":\"cancelOrder\",\"actionId\":\"c1\",\"blockingType\":\"NONE\"}]}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(output.stdout, "actions=2 kinds=startPause,cancelOrder")
  let invalid = @moonfleetlink.run_cli([
    "instant", "{\"headerId\":8,\"timestamp\":\"2026-12-16T04:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"startPause\",\"actionId\":\"p1\",\"blockingType\":\"HARD\"}]}",
  ])
  assert_eq(invalid.exit_code, 2)
  assert_true(invalid.stderr.contains("must use blockingType NONE"))
}

///|
test "CLI documents the four VDA action blocking policies" {
  let output = @moonfleetlink.run_cli(["blocking-types"])
  assert_eq(output.exit_code, 0)
  assert_eq(output.stdout.split("\n").collect().length(), 4)
  assert_true(output.stdout.contains("NONE driving=true parallel=true"))
  assert_true(output.stdout.contains("SINGLE driving=true parallel=false"))
  assert_true(output.stdout.contains("SOFT driving=false parallel=true"))
  assert_true(output.stdout.contains("HARD driving=false parallel=false"))
}

///|
test "CLI audits robot state telemetry" {
  let output = @moonfleetlink.run_cli([
    "state", "{\"headerId\":12,\"timestamp\":\"2026-12-16T06:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":false,\"paused\":false,\"actionStates\":[{\"actionId\":\"a1\",\"actionStatus\":\"FINISHED\"}],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":76.5,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(
    output.stdout,
    "order=order-1 update=0 driving=false mode=AUTOMATIC battery=76.5 errors=0 action_states=1",
  )
  let invalid = @moonfleetlink.run_cli([
    "state", "{\"headerId\":12,\"timestamp\":\"2026-12-16T06:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"lastNodeId\":\"\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":true,\"paused\":true,\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":50,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
  ])
  assert_eq(invalid.exit_code, 2)
  assert_true(invalid.stderr.contains("invalid value for field 'driving'"))
}

///|
test "CLI audits connection states and lists operating modes" {
  let connection = @moonfleetlink.run_cli([
    "connection", "{\"headerId\":3,\"timestamp\":\"2026-12-16T08:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"connectionState\":\"ONLINE\"}",
  ])
  assert_eq(connection.exit_code, 0)
  assert_eq(connection.stdout, "connection_state=ONLINE")
  let modes = @moonfleetlink.run_cli(["operating-modes"])
  assert_eq(modes.stdout.split("\n").collect().length(), 7)
  assert_true(modes.stdout.contains("AUTOMATIC accepts_orders=true"))
  assert_true(modes.stdout.contains("MANUAL accepts_orders=false"))
}

///|
test "CLI audits a robot factsheet" {
  let output = @moonfleetlink.run_cli([
    "factsheet", "{\"headerId\":1,\"timestamp\":\"2026-12-16T09:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"typeSpecification\":{\"seriesName\":\"Carrier-X\",\"mobileRobotKinematics\":\"DIFFERENTIAL\",\"mobileRobotClass\":\"CARRIER\",\"maximumLoadMass\":300,\"localizationTypes\":[\"NATURAL\"],\"navigationTypes\":[\"FREELY_NAVIGATING\"]},\"physicalParameters\":{\"minimumSpeed\":0,\"maximumSpeed\":2,\"maximumAcceleration\":1,\"maximumDeceleration\":1,\"minimumHeight\":0.2,\"maximumHeight\":1.4,\"width\":0.8,\"length\":1.2},\"protocolLimits\":{\"maximumStringLengths\":{},\"maximumArrayLengths\":{},\"timing\":{\"minimumOrderInterval\":1,\"minimumStateInterval\":0.2}},\"protocolFeatures\":{\"optionalParameters\":[],\"mobileRobotActions\":[]},\"mobileRobotGeometry\":{},\"loadSpecification\":{\"loadPositions\":[\"front\"],\"loadSets\":[]}}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(
    output.stdout,
    "series=Carrier-X max_load=300 actions=0 load_positions=1",
  )
}

///|
test "CLI audits a zone set by map and zone identifiers" {
  let output = @moonfleetlink.run_cli([
    "zone", "{\"headerId\":1,\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zones\":[{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10}],\"maximumSpeed\":0.5}]}}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(output.stdout, "map=map-1 zone_set=set-1 zones=1 action_zones=0")
}

///|
test "CLI summarizes visualization path and position data" {
  let output = @moonfleetlink.run_cli([
    "visualization", "{\"headerId\":1,\"timestamp\":\"2026-12-16T11:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"referenceStateHeaderId\":13,\"plannedPath\":{\"trajectory\":{\"degree\":1,\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":2,\"y\":0}]}},\"intermediatePath\":{\"polyline\":[{\"x\":1,\"y\":0,\"eta\":\"2026-12-16T11:00:02.000Z\"}]},\"mobileRobotPosition\":{\"x\":0,\"y\":0,\"theta\":0,\"mapId\":\"map-1\",\"localized\":true}}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(
    output.stdout,
    "reference=13 planned_points=2 waypoints=1 positioned=true",
  )
}

///|
test "CLI audits response grants and lease decisions" {
  let output = @moonfleetlink.run_cli([
    "responses", "{\"headerId\":1,\"timestamp\":\"2026-12-16T12:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"r1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T12:01:00.000Z\"},{\"requestId\":\"r2\",\"grantType\":\"QUEUED\"}]}",
  ])
  assert_eq(output.exit_code, 0)
  assert_eq(output.stdout, "responses=2 grants=1")
}
