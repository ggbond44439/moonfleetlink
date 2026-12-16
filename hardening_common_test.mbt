///|
fn hardening_topic(name : String) -> @moonfleetlink.MessageTopic {
  @moonfleetlink.MessageTopic::parse(name).unwrap()
}

///|
fn hardening_base(topic : @moonfleetlink.MessageTopic) -> Json raise {
  match topic {
    @moonfleetlink.MessageTopic::Order => conformance_parse(conformance_order())
    @moonfleetlink.MessageTopic::InstantActions =>
      conformance_parse(conformance_instant())
    @moonfleetlink.MessageTopic::State => conformance_parse(conformance_state())
    @moonfleetlink.MessageTopic::Visualization =>
      conformance_parse(conformance_visualization())
    @moonfleetlink.MessageTopic::Connection =>
      conformance_parse(conformance_connection())
    @moonfleetlink.MessageTopic::Factsheet =>
      conformance_parse(conformance_factsheet())
    @moonfleetlink.MessageTopic::ZoneSet =>
      conformance_parse(conformance_zone())
    @moonfleetlink.MessageTopic::Responses =>
      conformance_parse(conformance_responses())
  }
}

///|
fn hardening_object(
  topic : @moonfleetlink.MessageTopic,
) -> Map[String, Json] raise {
  match hardening_base(topic) {
    Json::Object(fields) => fields
    _ => fail("hardening base must be an object")
  }
}

///|
fn hardening_audit(
  topic_text : String,
  fields : Map[String, Json],
) -> Result[@moonfleetlink.ConformanceAudit, @moonfleetlink.VdaError] {
  @moonfleetlink.audit_protocol_message(
    hardening_topic(topic_text),
    Json::object(fields),
  )
}

///|
fn hardening_assert_missing(topic_text : String, field : String) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  ignore(fields.remove(field))
  match hardening_audit(topic_text, fields) {
    Err(@moonfleetlink.VdaError::MissingField(name)) if name == field => ()
    Err(error) =>
      fail("expected missing field \{field}, got \{error.message()}")
    Ok(_) => fail("missing field \{field} was accepted")
  }
}

///|
fn hardening_assert_field_fails(
  topic_text : String,
  field : String,
  value : Json,
) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  fields.set(field, value)
  match hardening_audit(topic_text, fields) {
    Err(_) => ()
    Ok(_) => fail("invalid \{topic_text}.\{field} was accepted")
  }
}

///|
fn hardening_assert_nested_fails(
  topic_text : String,
  outer : String,
  inner : String,
  value : Json,
) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  let outer_json = match fields.get(outer) {
    Some(value) => value
    None => fail("missing hardening outer field \{outer}")
  }
  let nested = match outer_json {
    Json::Object(nested) => nested
    _ => fail("hardening outer field must be an object")
  }
  nested.set(inner, value)
  fields.set(outer, Json::object(nested))
  match hardening_audit(topic_text, fields) {
    Err(_) => ()
    Ok(_) => fail("invalid nested \{outer}.\{inner} was accepted")
  }
}

///|
fn hardening_assert_array_item_fails(
  topic_text : String,
  array_field : String,
  index : Int32,
  field : String,
  value : Json,
) -> Unit raise {
  let fields = hardening_object(hardening_topic(topic_text))
  let array_json = match fields.get(array_field) {
    Some(value) => value
    None => fail("missing hardening array field \{array_field}")
  }
  let readonly_items = match array_json {
    Json::Array(items) => items
    _ => fail("hardening array field must be an array")
  }
  let items = []
  for existing in readonly_items {
    items.push(existing)
  }
  let item = match items[index] {
    Json::Object(item) => item
    _ => fail("hardening array item must be an object")
  }
  item.set(field, value)
  items[index] = Json::object(item)
  fields.set(array_field, Json::array(items))
  match hardening_audit(topic_text, fields) {
    Err(_) => ()
    Ok(_) => fail("invalid array item field \{field} was accepted")
  }
}

// Common header required fields across all eight VDA message topics.

///|
test "hardening order rejects missing headerId" {
  hardening_assert_missing("order", "headerId")
}

///|
test "hardening order rejects missing timestamp" {
  hardening_assert_missing("order", "timestamp")
}

///|
test "hardening order rejects missing version" {
  hardening_assert_missing("order", "version")
}

///|
test "hardening order rejects missing manufacturer" {
  hardening_assert_missing("order", "manufacturer")
}

///|
test "hardening order rejects missing serialNumber" {
  hardening_assert_missing("order", "serialNumber")
}

///|
test "hardening instant actions rejects missing headerId" {
  hardening_assert_missing("instantActions", "headerId")
}

///|
test "hardening instant actions rejects missing timestamp" {
  hardening_assert_missing("instantActions", "timestamp")
}

///|
test "hardening instant actions rejects missing version" {
  hardening_assert_missing("instantActions", "version")
}

///|
test "hardening instant actions rejects missing manufacturer" {
  hardening_assert_missing("instantActions", "manufacturer")
}

///|
test "hardening instant actions rejects missing serialNumber" {
  hardening_assert_missing("instantActions", "serialNumber")
}

///|
test "hardening state rejects missing headerId" {
  hardening_assert_missing("state", "headerId")
}

///|
test "hardening state rejects missing timestamp" {
  hardening_assert_missing("state", "timestamp")
}

///|
test "hardening state rejects missing version" {
  hardening_assert_missing("state", "version")
}

///|
test "hardening state rejects missing manufacturer" {
  hardening_assert_missing("state", "manufacturer")
}

///|
test "hardening state rejects missing serialNumber" {
  hardening_assert_missing("state", "serialNumber")
}

///|
test "hardening visualization rejects missing headerId" {
  hardening_assert_missing("visualization", "headerId")
}

///|
test "hardening visualization rejects missing timestamp" {
  hardening_assert_missing("visualization", "timestamp")
}

///|
test "hardening visualization rejects missing version" {
  hardening_assert_missing("visualization", "version")
}

///|
test "hardening visualization rejects missing manufacturer" {
  hardening_assert_missing("visualization", "manufacturer")
}

///|
test "hardening visualization rejects missing serialNumber" {
  hardening_assert_missing("visualization", "serialNumber")
}

///|
test "hardening connection rejects missing headerId" {
  hardening_assert_missing("connection", "headerId")
}

///|
test "hardening connection rejects missing timestamp" {
  hardening_assert_missing("connection", "timestamp")
}

///|
test "hardening connection rejects missing version" {
  hardening_assert_missing("connection", "version")
}

///|
test "hardening connection rejects missing manufacturer" {
  hardening_assert_missing("connection", "manufacturer")
}

///|
test "hardening connection rejects missing serialNumber" {
  hardening_assert_missing("connection", "serialNumber")
}

///|
test "hardening factsheet rejects missing headerId" {
  hardening_assert_missing("factsheet", "headerId")
}

///|
test "hardening factsheet rejects missing timestamp" {
  hardening_assert_missing("factsheet", "timestamp")
}

///|
test "hardening factsheet rejects missing version" {
  hardening_assert_missing("factsheet", "version")
}

///|
test "hardening factsheet rejects missing manufacturer" {
  hardening_assert_missing("factsheet", "manufacturer")
}

///|
test "hardening factsheet rejects missing serialNumber" {
  hardening_assert_missing("factsheet", "serialNumber")
}

///|
test "hardening zone set rejects missing headerId" {
  hardening_assert_missing("zoneSet", "headerId")
}

///|
test "hardening zone set rejects missing timestamp" {
  hardening_assert_missing("zoneSet", "timestamp")
}

///|
test "hardening zone set rejects missing version" {
  hardening_assert_missing("zoneSet", "version")
}

///|
test "hardening zone set rejects missing manufacturer" {
  hardening_assert_missing("zoneSet", "manufacturer")
}

///|
test "hardening zone set rejects missing serialNumber" {
  hardening_assert_missing("zoneSet", "serialNumber")
}

///|
test "hardening responses rejects missing headerId" {
  hardening_assert_missing("responses", "headerId")
}

///|
test "hardening responses rejects missing timestamp" {
  hardening_assert_missing("responses", "timestamp")
}

///|
test "hardening responses rejects missing version" {
  hardening_assert_missing("responses", "version")
}

///|
test "hardening responses rejects missing manufacturer" {
  hardening_assert_missing("responses", "manufacturer")
}

///|
test "hardening responses rejects missing serialNumber" {
  hardening_assert_missing("responses", "serialNumber")
}

// Common header invalid values across all topics.

///|
test "hardening order rejects negative headerId" {
  hardening_assert_field_fails("order", "headerId", Json::number(-1.0))
}

///|
test "hardening instant actions rejects negative headerId" {
  hardening_assert_field_fails("instantActions", "headerId", Json::number(-1.0))
}

///|
test "hardening state rejects negative headerId" {
  hardening_assert_field_fails("state", "headerId", Json::number(-1.0))
}

///|
test "hardening visualization rejects negative headerId" {
  hardening_assert_field_fails("visualization", "headerId", Json::number(-1.0))
}

///|
test "hardening connection rejects negative headerId" {
  hardening_assert_field_fails("connection", "headerId", Json::number(-1.0))
}

///|
test "hardening factsheet rejects negative headerId" {
  hardening_assert_field_fails("factsheet", "headerId", Json::number(-1.0))
}

///|
test "hardening zone set rejects negative headerId" {
  hardening_assert_field_fails("zoneSet", "headerId", Json::number(-1.0))
}

///|
test "hardening responses rejects negative headerId" {
  hardening_assert_field_fails("responses", "headerId", Json::number(-1.0))
}

///|
test "hardening order rejects overflowing headerId" {
  hardening_assert_field_fails(
    "order",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening instant actions rejects overflowing headerId" {
  hardening_assert_field_fails(
    "instantActions",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening state rejects overflowing headerId" {
  hardening_assert_field_fails(
    "state",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening visualization rejects overflowing headerId" {
  hardening_assert_field_fails(
    "visualization",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening connection rejects overflowing headerId" {
  hardening_assert_field_fails(
    "connection",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening factsheet rejects overflowing headerId" {
  hardening_assert_field_fails(
    "factsheet",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening zone set rejects overflowing headerId" {
  hardening_assert_field_fails(
    "zoneSet",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening responses rejects overflowing headerId" {
  hardening_assert_field_fails(
    "responses",
    "headerId",
    Json::number(4_294_967_296.0),
  )
}

///|
test "hardening order rejects malformed timestamp" {
  hardening_assert_field_fails(
    "order",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening instant actions rejects malformed timestamp" {
  hardening_assert_field_fails(
    "instantActions",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening state rejects malformed timestamp" {
  hardening_assert_field_fails(
    "state",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening visualization rejects malformed timestamp" {
  hardening_assert_field_fails(
    "visualization",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening connection rejects malformed timestamp" {
  hardening_assert_field_fails(
    "connection",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening factsheet rejects malformed timestamp" {
  hardening_assert_field_fails(
    "factsheet",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening zone set rejects malformed timestamp" {
  hardening_assert_field_fails(
    "zoneSet",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening responses rejects malformed timestamp" {
  hardening_assert_field_fails(
    "responses",
    "timestamp",
    Json::string("2026-12-16 01:02:03.004Z"),
  )
}

///|
test "hardening order rejects unsupported version" {
  hardening_assert_field_fails("order", "version", Json::string("2.0.0"))
}

///|
test "hardening instant actions rejects unsupported version" {
  hardening_assert_field_fails(
    "instantActions",
    "version",
    Json::string("2.0.0"),
  )
}

///|
test "hardening state rejects unsupported version" {
  hardening_assert_field_fails("state", "version", Json::string("2.0.0"))
}

///|
test "hardening visualization rejects unsupported version" {
  hardening_assert_field_fails(
    "visualization",
    "version",
    Json::string("2.0.0"),
  )
}

///|
test "hardening connection rejects unsupported version" {
  hardening_assert_field_fails("connection", "version", Json::string("2.0.0"))
}

///|
test "hardening factsheet rejects unsupported version" {
  hardening_assert_field_fails("factsheet", "version", Json::string("2.0.0"))
}

///|
test "hardening zone set rejects unsupported version" {
  hardening_assert_field_fails("zoneSet", "version", Json::string("2.0.0"))
}

///|
test "hardening responses rejects unsupported version" {
  hardening_assert_field_fails("responses", "version", Json::string("2.0.0"))
}

///|
test "hardening order rejects unsafe manufacturer" {
  hardening_assert_field_fails("order", "manufacturer", Json::string("KIT/BAD"))
}

///|
test "hardening instant actions rejects unsafe manufacturer" {
  hardening_assert_field_fails(
    "instantActions",
    "manufacturer",
    Json::string("KIT/BAD"),
  )
}

///|
test "hardening state rejects unsafe manufacturer" {
  hardening_assert_field_fails("state", "manufacturer", Json::string("KIT/BAD"))
}

///|
test "hardening visualization rejects unsafe manufacturer" {
  hardening_assert_field_fails(
    "visualization",
    "manufacturer",
    Json::string("KIT/BAD"),
  )
}

///|
test "hardening connection rejects unsafe manufacturer" {
  hardening_assert_field_fails(
    "connection",
    "manufacturer",
    Json::string("KIT/BAD"),
  )
}

///|
test "hardening factsheet rejects unsafe manufacturer" {
  hardening_assert_field_fails(
    "factsheet",
    "manufacturer",
    Json::string("KIT/BAD"),
  )
}

///|
test "hardening zone set rejects unsafe manufacturer" {
  hardening_assert_field_fails(
    "zoneSet",
    "manufacturer",
    Json::string("KIT/BAD"),
  )
}

///|
test "hardening responses rejects unsafe manufacturer" {
  hardening_assert_field_fails(
    "responses",
    "manufacturer",
    Json::string("KIT/BAD"),
  )
}

///|
test "hardening order rejects unsafe serial number" {
  hardening_assert_field_fails("order", "serialNumber", Json::string("BAD*"))
}

///|
test "hardening instant actions rejects unsafe serial number" {
  hardening_assert_field_fails(
    "instantActions",
    "serialNumber",
    Json::string("BAD*"),
  )
}

///|
test "hardening state rejects unsafe serial number" {
  hardening_assert_field_fails("state", "serialNumber", Json::string("BAD*"))
}

///|
test "hardening visualization rejects unsafe serial number" {
  hardening_assert_field_fails(
    "visualization",
    "serialNumber",
    Json::string("BAD*"),
  )
}

///|
test "hardening connection rejects unsafe serial number" {
  hardening_assert_field_fails(
    "connection",
    "serialNumber",
    Json::string("BAD*"),
  )
}

///|
test "hardening factsheet rejects unsafe serial number" {
  hardening_assert_field_fails(
    "factsheet",
    "serialNumber",
    Json::string("BAD*"),
  )
}

///|
test "hardening zone set rejects unsafe serial number" {
  hardening_assert_field_fails("zoneSet", "serialNumber", Json::string("BAD*"))
}

///|
test "hardening responses rejects unsafe serial number" {
  hardening_assert_field_fails(
    "responses",
    "serialNumber",
    Json::string("BAD*"),
  )
}
