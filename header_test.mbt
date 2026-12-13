///|
fn header_json(text : String) -> Json raise {
  @json.parse(text, max_nesting_depth=64)
}

///|
fn header_identity() -> @moonfleetlink.RobotIdentity {
  @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
}

///|
test "protocol header is decoded from top-level message fields" {
  let header = @moonfleetlink.ProtocolHeader::from_json(
    header_json(
      "{\"headerId\":7,\"timestamp\":\"2017-04-15T11:40:03.123Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"nodes\":[]}",
    ),
  ).unwrap()
  assert_eq(header.header_id, 7U)
  assert_eq(header.timestamp, "2017-04-15T11:40:03.123Z")
  assert_eq(header.version, @moonfleetlink.VdaVersion::current())
  assert_eq(header.identity.manufacturer, "KIT")
  assert_eq(header.identity.serial_number, "0001")
}

///|
test "header encoder emits only the five common fields" {
  let header = @moonfleetlink.ProtocolHeader::new(
    42U,
    "2026-12-13T01:02:03.004Z",
    @moonfleetlink.VdaVersion::current(),
    header_identity(),
  ).unwrap()
  assert_eq(
    @moonfleetlink.ProtocolHeader::from_json(header.to_json()),
    Ok(header),
  )
  match header.to_json() {
    Json::Object(fields) => assert_eq(fields.length(), 5)
    _ => fail("header must encode as an object")
  }
}

///|
test "nested header objects are rejected because VDA headers are flat" {
  assert_eq(
    @moonfleetlink.ProtocolHeader::from_json(
      header_json(
        "{\"header\":{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}}",
      ),
    ),
    Err(@moonfleetlink.VdaError::MissingField("headerId")),
  )
}

///|
test "header requires every common field" {
  for
    field in [
      "headerId", "timestamp", "version", "manufacturer", "serialNumber",
    ] {
    let text = match field {
      "headerId" =>
        "{\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}"
      "timestamp" =>
        "{\"headerId\":1,\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}"
      "version" =>
        "{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}"
      "manufacturer" =>
        "{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"serialNumber\":\"0001\"}"
      _ =>
        "{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\"}"
    }
    assert_eq(
      @moonfleetlink.ProtocolHeader::from_json(header_json(text)),
      Err(@moonfleetlink.VdaError::MissingField(field)),
    )
  }
}

///|
test "headerId accepts uint32 boundaries and rejects invalid numbers" {
  let max_header = @moonfleetlink.ProtocolHeader::from_json(
    header_json(
      "{\"headerId\":4294967295,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}",
    ),
  ).unwrap()
  assert_eq(max_header.header_id, 4294967295U)
  for invalid in ["-1", "1.5", "\"1\"", "4294967296", "true"] {
    let text = "{\"headerId\":\{invalid},\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}"
    assert_eq(
      @moonfleetlink.ProtocolHeader::from_json(header_json(text)),
      Err(@moonfleetlink.VdaError::InvalidHeaderId),
    )
  }
}

///|
test "header rejects unsupported version invalid timestamp and identity" {
  assert_eq(
    @moonfleetlink.ProtocolHeader::from_json(
      header_json(
        "{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"2.1.0\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::UnsupportedVersion(
        @moonfleetlink.VdaVersion::parse("2.1.0").unwrap(),
      ),
    ),
  )
  assert_eq(
    @moonfleetlink.ProtocolHeader::from_json(
      header_json(
        "{\"headerId\":1,\"timestamp\":\"2026-12-13 01:02:03\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidTimestamp("2026-12-13 01:02:03")),
  )
  assert_eq(
    @moonfleetlink.ProtocolHeader::from_json(
      header_json(
        "{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"bad/name\",\"serialNumber\":\"0001\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidManufacturer("bad/name")),
  )
}

///|
test "header validates topic major version and robot identity" {
  let header = @moonfleetlink.ProtocolHeader::new(
    1U,
    "2026-12-13T01:02:03.004Z",
    @moonfleetlink.VdaVersion::current(),
    header_identity(),
  ).unwrap()
  let route = @moonfleetlink.TopicRoute::from_version(
    @moonfleetlink.VdaVersion::current(),
    header_identity(),
    @moonfleetlink.MessageTopic::Order,
  ).unwrap()
  assert_eq(header.validate_for_topic(route), Ok(()))
  let wrong_identity = @moonfleetlink.TopicRoute::new(
    @moonfleetlink.DEFAULT_INTERFACE_NAME,
    3U,
    @moonfleetlink.RobotIdentity::new("KIT", "0002").unwrap(),
    @moonfleetlink.MessageTopic::Order,
  ).unwrap()
  assert_eq(
    header.validate_for_topic(wrong_identity),
    Err(@moonfleetlink.VdaError::IdentityMismatch("0002", "0001")),
  )
  let old_topic = @moonfleetlink.TopicRoute::new(
    @moonfleetlink.DEFAULT_INTERFACE_NAME,
    2U,
    header_identity(),
    @moonfleetlink.MessageTopic::Order,
  ).unwrap()
  assert_eq(
    header.validate_for_topic(old_topic),
    Err(@moonfleetlink.VdaError::MajorVersionMismatch(2U, 3U)),
  )
}

///|
test "header sequence is independent for every topic" {
  let sequence = @moonfleetlink.HeaderSequence::new()
  let order = @moonfleetlink.TopicRoute::from_version(
    @moonfleetlink.VdaVersion::current(),
    header_identity(),
    @moonfleetlink.MessageTopic::Order,
  ).unwrap()
  let state = @moonfleetlink.TopicRoute::from_version(
    @moonfleetlink.VdaVersion::current(),
    header_identity(),
    @moonfleetlink.MessageTopic::State,
  ).unwrap()
  assert_eq(sequence.next(order), 0U)
  assert_eq(sequence.next(order), 1U)
  assert_eq(sequence.next(state), 0U)
  assert_eq(sequence.next(order), 2U)
  assert_eq(sequence.current(order), Some(3U))
  assert_eq(sequence.current(state), Some(1U))
  assert_eq(sequence.tracked_topics(), 2)
  sequence.reset(order)
  assert_eq(sequence.current(order), None)
  assert_eq(sequence.next(order), 0U)
}

///|
test "header timestamp rejection is reported by constructor" {
  assert_eq(
    @moonfleetlink.ProtocolHeader::current(
      1U,
      "not-a-timestamp",
      header_identity(),
    ),
    Err(@moonfleetlink.VdaError::InvalidTimestamp("not-a-timestamp")),
  )
}
