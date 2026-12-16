///|
fn hardening_assert_two_fields_fail(
  topic_text : String,
  first : String,
  first_value : Json,
  second : String,
  second_value : Json,
) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  fields.set(first, first_value)
  fields.set(second, second_value)
  match hardening_audit(topic_text, fields) {
    Err(_) => ()
    Ok(_) => fail("invalid field combination was accepted")
  }
}

///|
fn hardening_assert_duplicate_array_fails(
  topic_text : String,
  array_field : String,
) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  let array_json = match fields.get(array_field) {
    Some(value) => value
    None => fail("missing hardening array field")
  }
  let readonly_items = match array_json {
    Json::Array(items) => items
    _ => fail("hardening field must be an array")
  }
  let items = []
  for existing in readonly_items {
    items.push(existing)
  }
  items.push(items[0])
  fields.set(array_field, Json::array(items))
  match hardening_audit(topic_text, fields) {
    Err(_) => ()
    Ok(_) => fail("duplicate array item was accepted")
  }
}

///|
fn hardening_assert_header_id_valid(
  topic_text : String,
  value : Json,
) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  fields.set("headerId", value)
  match hardening_audit(topic_text, fields) {
    Ok(_) => ()
    Err(error) => fail("valid headerId was rejected: \{error.message()}")
  }
}

///|
fn hardening_assert_cli_canonical(
  topic_text : String,
  topic : @moonfleetlink.MessageTopic,
) -> Unit raise {
  let input = hardening_base(topic).stringify()
  let first = @moonfleetlink.run_cli(["canonical", topic_text, input])
  assert_eq(first.exit_code, 0)
  let second = @moonfleetlink.run_cli(["canonical", topic_text, first.stdout])
  assert_eq(second.exit_code, 0)
  assert_eq(second.stdout, first.stdout)
}

///|
fn hardening_assert_topic_invalid(value : String) -> Unit raise {
  match @moonfleetlink.TopicRoute::parse(value) {
    Err(_) => ()
    Ok(_) => fail("invalid topic was accepted: \{value}")
  }
}

///|
fn hardening_assert_timestamp_valid(value : String) -> Unit raise {
  match @moonfleetlink.validate_vda_timestamp(value) {
    Ok(_) => ()
    Err(error) => fail("valid timestamp was rejected: \{error.message()}")
  }
}

///|
fn hardening_assert_timestamp_invalid(value : String) -> Unit raise {
  match @moonfleetlink.validate_vda_timestamp(value) {
    Err(_) => ()
    Ok(_) => fail("invalid timestamp was accepted: \{value}")
  }
}

///|
fn hardening_assert_mode(name : String, accepts : Bool) -> Unit raise {
  match @moonfleetlink.OperatingMode::parse(name) {
    Some(mode) => assert_eq(mode.accepts_orders(), accepts)
    None => fail("valid operating mode was rejected: \{name}")
  }
}

///|
fn hardening_assert_zone_type(name : String) -> Unit raise {
  match @moonfleetlink.ZoneType::parse(name) {
    Some(zone_type) => assert_eq(zone_type.name(), name)
    None => fail("valid zone type was rejected: \{name}")
  }
}

// Topic-specific required fields.

///|
test "hardening order rejects missing orderId" {
  hardening_assert_missing("order", "orderId")
}

///|
test "hardening order rejects missing orderUpdateId" {
  hardening_assert_missing("order", "orderUpdateId")
}

///|
test "hardening order rejects missing nodes" {
  hardening_assert_missing("order", "nodes")
}

///|
test "hardening order rejects missing edges" {
  hardening_assert_missing("order", "edges")
}

///|
test "hardening instant actions rejects missing actions" {
  hardening_assert_missing("instantActions", "actions")
}

///|
test "hardening state rejects missing orderId" {
  hardening_assert_missing("state", "orderId")
}

///|
test "hardening state rejects missing orderUpdateId" {
  hardening_assert_missing("state", "orderUpdateId")
}

///|
test "hardening state rejects missing lastNodeId" {
  hardening_assert_missing("state", "lastNodeId")
}

///|
test "hardening state rejects missing lastNodeSequenceId" {
  hardening_assert_missing("state", "lastNodeSequenceId")
}

///|
test "hardening state rejects missing nodeStates" {
  hardening_assert_missing("state", "nodeStates")
}

///|
test "hardening state rejects missing edgeStates" {
  hardening_assert_missing("state", "edgeStates")
}

///|
test "hardening state rejects missing driving" {
  hardening_assert_missing("state", "driving")
}

///|
test "hardening state rejects missing actionStates" {
  hardening_assert_missing("state", "actionStates")
}

///|
test "hardening state rejects missing instantActionStates" {
  hardening_assert_missing("state", "instantActionStates")
}

///|
test "hardening state rejects missing powerSupply" {
  hardening_assert_missing("state", "powerSupply")
}

///|
test "hardening state rejects missing operatingMode" {
  hardening_assert_missing("state", "operatingMode")
}

///|
test "hardening state rejects missing errors" {
  hardening_assert_missing("state", "errors")
}

///|
test "hardening state rejects missing safetyState" {
  hardening_assert_missing("state", "safetyState")
}

///|
test "hardening visualization rejects missing referenceStateHeaderId" {
  hardening_assert_missing("visualization", "referenceStateHeaderId")
}

///|
test "hardening connection rejects missing connectionState" {
  hardening_assert_missing("connection", "connectionState")
}

///|
test "hardening factsheet rejects missing typeSpecification" {
  hardening_assert_missing("factsheet", "typeSpecification")
}

///|
test "hardening factsheet rejects missing physicalParameters" {
  hardening_assert_missing("factsheet", "physicalParameters")
}

///|
test "hardening factsheet rejects missing protocolLimits" {
  hardening_assert_missing("factsheet", "protocolLimits")
}

///|
test "hardening factsheet rejects missing protocolFeatures" {
  hardening_assert_missing("factsheet", "protocolFeatures")
}

///|
test "hardening factsheet rejects missing mobileRobotGeometry" {
  hardening_assert_missing("factsheet", "mobileRobotGeometry")
}

///|
test "hardening factsheet rejects missing loadSpecification" {
  hardening_assert_missing("factsheet", "loadSpecification")
}

///|
test "hardening zone set rejects missing zoneSet" {
  hardening_assert_missing("zoneSet", "zoneSet")
}

///|
test "hardening responses rejects missing responses" {
  hardening_assert_missing("responses", "responses")
}

// Topic-specific invalid payloads.

///|
test "hardening order rejects empty orderId" {
  hardening_assert_field_fails("order", "orderId", Json::string(""))
}

///|
test "hardening order rejects empty node list" {
  hardening_assert_field_fails("order", "nodes", Json::array([]))
}

///|
test "hardening order rejects non-array nodes" {
  hardening_assert_field_fails("order", "nodes", Json::string("bad"))
}

///|
test "hardening order rejects non-array edges" {
  hardening_assert_field_fails("order", "edges", Json::string("bad"))
}

///|
test "hardening instant actions rejects empty actions" {
  hardening_assert_field_fails("instantActions", "actions", Json::array([]))
}

///|
test "hardening instant actions rejects non-array actions" {
  hardening_assert_field_fails("instantActions", "actions", Json::string("bad"))
}

///|
test "hardening instant actions rejects blocking action" {
  hardening_assert_array_item_fails(
    "instantActions",
    "actions",
    0,
    "blockingType",
    Json::string("HARD"),
  )
}

///|
test "hardening instant actions rejects empty actionType" {
  hardening_assert_array_item_fails(
    "instantActions",
    "actions",
    0,
    "actionType",
    Json::string(""),
  )
}

///|
test "hardening instant actions rejects duplicate action IDs" {
  hardening_assert_duplicate_array_fails("instantActions", "actions")
}

///|
test "hardening state rejects driving while paused" {
  hardening_assert_two_fields_fail(
    "state",
    "driving",
    Json::boolean(true),
    "paused",
    Json::boolean(true),
  )
}

///|
test "hardening state rejects non-boolean driving" {
  hardening_assert_field_fails("state", "driving", Json::string("true"))
}

///|
test "hardening state rejects charge above one hundred" {
  hardening_assert_nested_fails(
    "state",
    "powerSupply",
    "stateOfCharge",
    Json::number(101.0),
  )
}

///|
test "hardening state rejects negative charge" {
  hardening_assert_nested_fails(
    "state",
    "powerSupply",
    "stateOfCharge",
    Json::number(-1.0),
  )
}

///|
test "hardening state rejects non-boolean charging" {
  hardening_assert_nested_fails(
    "state",
    "powerSupply",
    "charging",
    Json::string("yes"),
  )
}

///|
test "hardening state rejects battery health above one hundred" {
  hardening_assert_nested_fails(
    "state",
    "powerSupply",
    "batteryHealth",
    Json::number(101.0),
  )
}

///|
test "hardening state rejects unknown operating mode" {
  hardening_assert_field_fails(
    "state",
    "operatingMode",
    Json::string("UNKNOWN"),
  )
}

///|
test "hardening state rejects duplicate action states" {
  hardening_assert_field_fails(
    "state",
    "actionStates",
    conformance_parse(
      "[{\"actionId\":\"a1\",\"actionStatus\":\"RUNNING\"},{\"actionId\":\"a1\",\"actionStatus\":\"FINISHED\"}]",
    ),
  )
}

///|
test "hardening state rejects non-contiguous traversal sequences" {
  hardening_assert_field_fails(
    "state",
    "nodeStates",
    conformance_parse(
      "[{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true},{\"nodeId\":\"n6\",\"sequenceId\":6,\"released\":false}]",
    ),
  )
}

///|
test "hardening state rejects driving with protective field violation" {
  hardening_assert_two_fields_fail(
    "state",
    "driving",
    Json::boolean(true),
    "safetyState",
    conformance_parse(
      "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":true}",
    ),
  )
}

///|
test "hardening visualization rejects negative state reference" {
  hardening_assert_field_fails(
    "visualization",
    "referenceStateHeaderId",
    Json::number(-1.0),
  )
}

///|
test "hardening visualization rejects trajectory without control points" {
  hardening_assert_field_fails(
    "visualization",
    "plannedPath",
    conformance_parse("{\"trajectory\":{\"degree\":1,\"controlPoints\":[]}}"),
  )
}

///|
test "hardening connection rejects unknown connection state" {
  hardening_assert_field_fails(
    "connection",
    "connectionState",
    Json::string("UNKNOWN"),
  )
}

///|
test "hardening factsheet rejects non-object type specification" {
  hardening_assert_field_fails(
    "factsheet",
    "typeSpecification",
    Json::string("bad"),
  )
}

///|
test "hardening factsheet rejects non-object physical parameters" {
  hardening_assert_field_fails(
    "factsheet",
    "physicalParameters",
    Json::string("bad"),
  )
}

///|
test "hardening factsheet rejects non-object protocol limits" {
  hardening_assert_field_fails(
    "factsheet",
    "protocolLimits",
    Json::string("bad"),
  )
}

///|
test "hardening factsheet rejects non-object protocol features" {
  hardening_assert_field_fails(
    "factsheet",
    "protocolFeatures",
    Json::string("bad"),
  )
}

///|
test "hardening factsheet rejects non-object geometry" {
  hardening_assert_field_fails(
    "factsheet",
    "mobileRobotGeometry",
    Json::string("bad"),
  )
}

///|
test "hardening factsheet rejects non-object load specification" {
  hardening_assert_field_fails(
    "factsheet",
    "loadSpecification",
    Json::string("bad"),
  )
}

///|
test "hardening zone set rejects non-object payload" {
  hardening_assert_field_fails("zoneSet", "zoneSet", Json::string("bad"))
}

///|
test "hardening zone set rejects empty mapId" {
  hardening_assert_nested_fails("zoneSet", "zoneSet", "mapId", Json::string(""))
}

///|
test "hardening zone set rejects empty zoneSetId" {
  hardening_assert_nested_fails(
    "zoneSet",
    "zoneSet",
    "zoneSetId",
    Json::string(""),
  )
}

///|
test "hardening zone set rejects non-array zones" {
  hardening_assert_nested_fails(
    "zoneSet",
    "zoneSet",
    "zones",
    Json::string("bad"),
  )
}

///|
test "hardening responses rejects empty response list" {
  hardening_assert_field_fails("responses", "responses", Json::array([]))
}

///|
test "hardening responses rejects non-array responses" {
  hardening_assert_field_fails("responses", "responses", Json::string("bad"))
}

///|
test "hardening responses rejects empty requestId" {
  hardening_assert_array_item_fails(
    "responses",
    "responses",
    0,
    "requestId",
    Json::string(""),
  )
}

///|
test "hardening responses rejects unknown grant type" {
  hardening_assert_array_item_fails(
    "responses",
    "responses",
    0,
    "grantType",
    Json::string("UNKNOWN"),
  )
}

///|
test "hardening responses rejects lease expiry on queued response" {
  hardening_assert_field_fails(
    "responses",
    "responses",
    conformance_parse(
      "[{\"requestId\":\"r1\",\"grantType\":\"QUEUED\",\"leaseExpiry\":\"2026-12-16T12:01:00.000Z\"}]",
    ),
  )
}

// CLI canonicalization, topic, timestamp and enum boundaries.

///|
test "hardening canonicalization is idempotent for order" {
  hardening_assert_cli_canonical("order", @moonfleetlink.MessageTopic::Order)
}

///|
test "hardening canonicalization is idempotent for instant actions" {
  hardening_assert_cli_canonical(
    "instantActions",
    @moonfleetlink.MessageTopic::InstantActions,
  )
}

///|
test "hardening canonicalization is idempotent for state" {
  hardening_assert_cli_canonical("state", @moonfleetlink.MessageTopic::State)
}

///|
test "hardening canonicalization is idempotent for visualization" {
  hardening_assert_cli_canonical(
    "visualization",
    @moonfleetlink.MessageTopic::Visualization,
  )
}

///|
test "hardening canonicalization is idempotent for connection" {
  hardening_assert_cli_canonical(
    "connection",
    @moonfleetlink.MessageTopic::Connection,
  )
}

///|
test "hardening canonicalization is idempotent for factsheet" {
  hardening_assert_cli_canonical(
    "factsheet",
    @moonfleetlink.MessageTopic::Factsheet,
  )
}

///|
test "hardening canonicalization is idempotent for zone set" {
  hardening_assert_cli_canonical(
    "zoneSet",
    @moonfleetlink.MessageTopic::ZoneSet,
  )
}

///|
test "hardening canonicalization is idempotent for responses" {
  hardening_assert_cli_canonical(
    "responses",
    @moonfleetlink.MessageTopic::Responses,
  )
}

///|
test "hardening topic parse rejects missing topic segment" {
  hardening_assert_topic_invalid("vda5050/v3/KIT/0001")
}

///|
test "hardening topic parse rejects extra segment" {
  hardening_assert_topic_invalid("vda5050/v3/KIT/0001/state/extra")
}

///|
test "hardening topic parse rejects version zero" {
  hardening_assert_topic_invalid("vda5050/v0/KIT/0001/state")
}

///|
test "hardening topic parse rejects wildcard serial" {
  hardening_assert_topic_invalid("vda5050/v3/KIT/BAD*/state")
}

///|
test "hardening topic parse rejects empty manufacturer" {
  hardening_assert_topic_invalid("vda5050/v3//0001/state")
}

///|
test "hardening topic parse rejects unknown topic" {
  hardening_assert_topic_invalid("vda5050/v3/KIT/0001/unknown")
}

///|
test "hardening topic parse rejects empty interface" {
  hardening_assert_topic_invalid("/v3/KIT/0001/state")
}

///|
test "hardening topic parse rejects wildcard topic" {
  hardening_assert_topic_invalid("vda5050/v3/KIT/0001/+")
}

///|
test "hardening timestamp accepts leap day 2024" {
  hardening_assert_timestamp_valid("2024-02-29T00:00:00.000Z")
}

///|
test "hardening timestamp rejects non-leap day 2025" {
  hardening_assert_timestamp_invalid("2025-02-29T00:00:00.000Z")
}

///|
test "hardening timestamp accepts leap day 2000" {
  hardening_assert_timestamp_valid("2000-02-29T00:00:00.000Z")
}

///|
test "hardening timestamp rejects non-leap day 1900" {
  hardening_assert_timestamp_invalid("1900-02-29T00:00:00.000Z")
}

///|
test "hardening timestamp accepts year zero boundary" {
  hardening_assert_timestamp_valid("0000-01-01T00:00:00.000Z")
}

///|
test "hardening timestamp accepts year 9999 boundary" {
  hardening_assert_timestamp_valid("9999-12-31T23:59:59.999Z")
}

///|
test "hardening timestamp rejects hour twenty four" {
  hardening_assert_timestamp_invalid("2026-12-16T24:00:00.000Z")
}

///|
test "hardening timestamp rejects April thirty first" {
  hardening_assert_timestamp_invalid("2026-04-31T00:00:00.000Z")
}

///|
test "hardening headerId accepts zero boundary" {
  hardening_assert_header_id_valid("order", Json::number(0.0))
}

///|
test "hardening headerId accepts uint32 maximum" {
  hardening_assert_header_id_valid("order", Json::number(4_294_967_295.0))
}

///|
test "hardening headerId rejects negative value" {
  hardening_assert_field_fails("order", "headerId", Json::number(-1.0))
}

///|
test "hardening headerId rejects overflow value" {
  hardening_assert_field_fails(
    "order",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening headerId rejects fractional value" {
  hardening_assert_field_fails("order", "headerId", Json::number(1.5))
}

///|
test "hardening headerId rejects string value" {
  hardening_assert_field_fails("order", "headerId", Json::string("1"))
}

///|
test "hardening operating mode STARTUP rejects orders" {
  hardening_assert_mode("STARTUP", false)
}

///|
test "hardening operating mode AUTOMATIC accepts orders" {
  hardening_assert_mode("AUTOMATIC", true)
}

///|
test "hardening operating mode SEMIAUTOMATIC accepts orders" {
  hardening_assert_mode("SEMIAUTOMATIC", true)
}

///|
test "hardening operating mode INTERVENED rejects orders" {
  hardening_assert_mode("INTERVENED", false)
}

///|
test "hardening operating mode MANUAL rejects orders" {
  hardening_assert_mode("MANUAL", false)
}

///|
test "hardening operating mode SERVICE rejects orders" {
  hardening_assert_mode("SERVICE", false)
}

///|
test "hardening operating mode TEACH_IN rejects orders" {
  hardening_assert_mode("TEACH_IN", false)
}

///|
test "hardening operating mode rejects unknown name" {
  assert_eq(@moonfleetlink.OperatingMode::parse("UNKNOWN"), None)
}

///|
test "hardening zone type parses BLOCKED" {
  hardening_assert_zone_type("BLOCKED")
}

///|
test "hardening zone type parses LINE_GUIDED" {
  hardening_assert_zone_type("LINE_GUIDED")
}

///|
test "hardening zone type parses RELEASE" {
  hardening_assert_zone_type("RELEASE")
}

///|
test "hardening zone type parses COORDINATED_REPLANNING" {
  hardening_assert_zone_type("COORDINATED_REPLANNING")
}

///|
test "hardening zone type parses SPEED_LIMIT" {
  hardening_assert_zone_type("SPEED_LIMIT")
}

///|
test "hardening zone type parses ACTION" {
  hardening_assert_zone_type("ACTION")
}

///|
test "hardening zone type parses PRIORITY" {
  hardening_assert_zone_type("PRIORITY")
}

///|
test "hardening zone type parses PENALTY" {
  hardening_assert_zone_type("PENALTY")
}

///|
test "hardening zone type parses DIRECTED" {
  hardening_assert_zone_type("DIRECTED")
}

///|
test "hardening zone type parses BIDIRECTED" {
  hardening_assert_zone_type("BIDIRECTED")
}
