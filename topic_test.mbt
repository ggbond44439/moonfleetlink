///|
fn topic_identity() -> @moonfleetlink.RobotIdentity {
  @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
}

///|
test "all eight VDA topics expose publisher subscriber and QoS metadata" {
  let topics = [
    @moonfleetlink.MessageTopic::Order,
    @moonfleetlink.MessageTopic::InstantActions,
    @moonfleetlink.MessageTopic::State,
    @moonfleetlink.MessageTopic::Visualization,
    @moonfleetlink.MessageTopic::Connection,
    @moonfleetlink.MessageTopic::Factsheet,
    @moonfleetlink.MessageTopic::ZoneSet,
    @moonfleetlink.MessageTopic::Responses,
  ]
  assert_eq(topics.map(fn(topic) { topic.name() }), [
    "order", "instantActions", "state", "visualization", "connection", "factsheet",
    "zoneSet", "responses",
  ])
  assert_eq(
    @moonfleetlink.MessageTopic::Order.publisher(),
    @moonfleetlink.TopicPublisher::FleetControl,
  )
  assert_eq(
    @moonfleetlink.MessageTopic::State.subscriber(),
    @moonfleetlink.TopicSubscriber::FleetControl,
  )
  assert_eq(
    @moonfleetlink.MessageTopic::Connection.publisher(),
    @moonfleetlink.TopicPublisher::BrokerOrMobileRobot,
  )
  assert_eq(
    @moonfleetlink.MessageTopic::Connection.qos(),
    @moonfleetlink.QosLevel::AtLeastOnce,
  )
  assert_eq(
    @moonfleetlink.MessageTopic::Order.qos(),
    @moonfleetlink.QosLevel::AtMostOnce,
  )
}

///|
test "topic mandatory flags and schema names match VDA 5050 3.0.1" {
  assert_true(@moonfleetlink.MessageTopic::Order.mandatory())
  assert_true(@moonfleetlink.MessageTopic::InstantActions.mandatory())
  assert_true(@moonfleetlink.MessageTopic::State.mandatory())
  assert_true(@moonfleetlink.MessageTopic::Connection.mandatory())
  assert_true(@moonfleetlink.MessageTopic::Factsheet.mandatory())
  assert_false(@moonfleetlink.MessageTopic::Visualization.mandatory())
  assert_false(@moonfleetlink.MessageTopic::ZoneSet.mandatory())
  assert_false(@moonfleetlink.MessageTopic::Responses.mandatory())
  assert_eq(
    @moonfleetlink.MessageTopic::InstantActions.schema_name(),
    "instantActions.schema",
  )
}

///|
test "default topic route round-trips exactly" {
  let route = @moonfleetlink.TopicRoute::new(
    @moonfleetlink.DEFAULT_INTERFACE_NAME,
    3U,
    topic_identity(),
    @moonfleetlink.MessageTopic::Order,
  ).unwrap()
  assert_eq(route.to_string(), "vda5050/v3/KIT/0001/order")
  assert_eq(@moonfleetlink.TopicRoute::parse(route.to_string()), Ok(route))
}

///|
test "topic route accepts deployment-specific interface names" {
  let identity = topic_identity()
  let route = @moonfleetlink.TopicRoute::new(
    "factory-west",
    3U,
    identity,
    @moonfleetlink.MessageTopic::State,
  ).unwrap()
  assert_eq(route.to_string(), "factory-west/v3/KIT/0001/state")
  assert_eq(
    @moonfleetlink.TopicRoute::parse(route.to_string()).unwrap().interface_name,
    "factory-west",
  )
}

///|
test "topic route derives major version from VDA version" {
  let route = @moonfleetlink.TopicRoute::from_version(
    @moonfleetlink.VdaVersion::current(),
    topic_identity(),
    @moonfleetlink.MessageTopic::Factsheet,
  ).unwrap()
  assert_eq(route.major_version, 3U)
  assert_eq(route.to_string(), "vda5050/v3/KIT/0001/factsheet")
}

///|
test "identity validation enforces topic-safe manufacturer and serial" {
  match @moonfleetlink.RobotIdentity::new("ACME-ROBOTICS", "A_01:line.2-9.x") {
    Ok(_) => ()
    Err(_) => fail("expected a valid robot identity")
  }
  for manufacturer in ["", "bad/name", "bad+name", "bad#name", "bad$name"] {
    assert_eq(
      @moonfleetlink.validate_manufacturer(manufacturer),
      Err(@moonfleetlink.VdaError::InvalidManufacturer(manufacturer)),
    )
  }
  for serial in ["", "bad/name", "bad@name", "bad name", "序列号"] {
    assert_eq(
      @moonfleetlink.validate_serial_number(serial),
      Err(@moonfleetlink.VdaError::InvalidSerialNumber(serial)),
    )
  }
}

///|
test "topic parser rejects malformed structures and unknown names" {
  for
    invalid in [
      "vda5050/v3/KIT/0001", "vda5050/v3/KIT/0001/order/extra", "vda5050/3/KIT/0001/order",
      "vda5050/v0/KIT/0001/order", "bad+interface/v3/KIT/0001/order", "vda5050/v3/KIT/0001/orders",
    ] {
    let parsed = @moonfleetlink.TopicRoute::parse(invalid)
    assert_true(parsed is Err(_))
  }
  assert_eq(
    @moonfleetlink.TopicRoute::parse("vda5050/v3/KIT/0001/orders"),
    Err(@moonfleetlink.VdaError::UnknownTopic("orders")),
  )
}

///|
test "topic limits use UTF-8 byte lengths" {
  let limits = @moonfleetlink.ProtocolLimits::new(max_serial_bytes=6).unwrap()
  assert_eq(
    @moonfleetlink.RobotIdentity::new("KIT", "1234567", limits~),
    Err(@moonfleetlink.VdaError::FieldTooLong("serialNumber", 6, 7)),
  )
  let manufacturer_limits = @moonfleetlink.ProtocolLimits::new(
    max_manufacturer_bytes=5,
  ).unwrap()
  assert_eq(
    @moonfleetlink.validate_manufacturer(
      "机器人",
      limits=manufacturer_limits,
    ),
    Err(@moonfleetlink.VdaError::FieldTooLong("manufacturer", 5, 9)),
  )
}
