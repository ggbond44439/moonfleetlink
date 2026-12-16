///|
fn state_body(
  nodes : String,
  edges : String,
  driving : String,
  paused : String,
) -> String {
  "\"orderId\":\"order-1\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[\{nodes}],\"edgeStates\":[\{edges}],\"driving\":\{driving},\"paused\":\{paused},\"newBaseRequest\":false,\"mobileRobotPosition\":{\"x\":1.5,\"y\":2.5,\"theta\":0.25,\"mapId\":\"map-1\",\"localized\":true,\"localizationScore\":0.95,\"deviationRange\":0.1},\"velocity\":{\"vx\":0.8,\"vy\":0,\"omega\":0.1},\"loads\":[{\"loadId\":\"load-1\",\"loadType\":\"EURO\",\"loadPosition\":\"front\",\"weight\":120}],\"distanceSinceLastNode\":0.4,\"actionStates\":[{\"actionId\":\"a1\",\"actionType\":\"pick\",\"actionStatus\":\"FINISHED\",\"actionResult\":\"ok\"}],\"instantActionStates\":[{\"actionId\":\"i1\",\"actionType\":\"stateRequest\",\"actionStatus\":\"RUNNING\"}],\"powerSupply\":{\"stateOfCharge\":76.5,\"batteryVoltage\":48.2,\"batteryCurrent\":-2.1,\"batteryHealth\":94,\"charging\":false,\"range\":4200},\"operatingMode\":\"AUTOMATIC\",\"errors\":[{\"errorType\":\"TRAFFIC_BLOCKED\",\"errorLevel\":\"WARNING\",\"errorDescription\":\"waiting\",\"errorHint\":\"retry later\",\"errorReferences\":[{\"referenceKey\":\"nodeId\",\"referenceValue\":\"n2\"}]}],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}"
}

///|
fn state_json(body : String) -> Json raise {
  @json.parse(
    "{\"headerId\":12,\"timestamp\":\"2026-12-16T06:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\{body}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("state test JSON is invalid")
  }
}

///|
fn state_node(id : String, sequence : Int32, released : Bool) -> String {
  "{\"nodeId\":\"\{id}\",\"sequenceId\":\{sequence},\"released\":\{released}}"
}

///|
fn state_edge(id : String, sequence : Int32, released : Bool) -> String {
  "{\"edgeId\":\"\{id}\",\"sequenceId\":\{sequence},\"released\":\{released}}"
}

///|
test "robot state message round-trips operational telemetry" {
  let message = @moonfleetlink.RobotStateMessage::from_json(
    state_json(
      state_body(
        "\{state_node("n2", 2, true)},\{state_node("n4", 4, false)}",
        state_edge("e3", 3, false),
        "false",
        "false",
      ),
    ),
  ).unwrap()
  assert_eq(message.order_id, "order-1")
  assert_eq(message.node_states.length(), 2)
  assert_eq(
    message.mobile_robot_position.unwrap().localization_score,
    Some(0.95),
  )
  assert_eq(message.power_supply.state_of_charge, 76.5)
  assert_eq(
    message.action_states[0].status,
    @moonfleetlink.ActionStatus::Finished,
  )
  assert_eq(
    message.instant_action_states[0].status,
    @moonfleetlink.ActionStatus::Running,
  )
  assert_eq(message.errors[0].level, @moonfleetlink.ErrorLevel::Warning)
  assert_eq(message.errors[0].references[0].value, "n2")
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(message.to_json()),
    Ok(message),
  )
  assert_eq(message.validate(), Ok(()))
}

///|
test "robot may drive on an empty node horizon without safety conflicts" {
  let message = @moonfleetlink.RobotStateMessage::from_json(
    state_json(state_body("", "", "true", "false")),
  ).unwrap()
  assert_true(message.driving)
  assert_false(message.paused)
}

///|
test "state traversal arrays must alternate and use contiguous sequences" {
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(
      state_json(
        state_body(
          "\{state_node("n2", 2, true)},\{state_node("n4", 4, false)}",
          "",
          "false",
          "false",
        ),
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("nodeStates")),
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(
      state_json(
        state_body(
          "\{state_node("n2", 2, true)},\{state_node("n6", 6, false)}",
          state_edge("e3", 3, false),
          "false",
          "false",
        ),
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("nodeStates")),
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(
      state_json(
        state_body(
          "\{state_node("n2", 2, true)},\{state_node("n4", 4, true)}",
          state_edge("e3", 3, false),
          "false",
          "false",
        ),
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("nodeStates")),
  )
}

///|
test "action state arrays reject duplicates and unknown statuses" {
  let duplicate = state_body("", "", "false", "false").replace(
    old="\"actionStates\":[{\"actionId\":\"a1\",\"actionType\":\"pick\",\"actionStatus\":\"FINISHED\",\"actionResult\":\"ok\"}]",
    new="\"actionStates\":[{\"actionId\":\"a1\",\"actionStatus\":\"FINISHED\"},{\"actionId\":\"a1\",\"actionStatus\":\"RUNNING\"}]",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(duplicate)),
    Err(@moonfleetlink.VdaError::InvalidField("actionStates")),
  )
  let unknown = state_body("", "", "false", "false").replace(
    old="\"actionStatus\":\"FINISHED\"",
    new="\"actionStatus\":\"DONE\"",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(unknown)),
    Err(@moonfleetlink.VdaError::InvalidField("actionStatus")),
  )
}

///|
test "position score angle map and load weight are validated" {
  assert_eq(
    @moonfleetlink.RobotPosition::from_json(
      @json.parse(
        "{\"x\":0,\"y\":0,\"theta\":4,\"mapId\":\"m1\",\"localized\":true}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("theta")),
  )
  assert_eq(
    @moonfleetlink.RobotPosition::from_json(
      @json.parse(
        "{\"x\":0,\"y\":0,\"theta\":0,\"mapId\":\"m1\",\"localized\":true,\"localizationScore\":1.1}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("localizationScore")),
  )
  let bad_load = state_body("", "", "false", "false").replace(
    old="\"weight\":120",
    new="\"weight\":-1",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(bad_load)),
    Err(@moonfleetlink.VdaError::InvalidField("weight")),
  )
}

///|
test "driving conflicts with pause emergency stop and protective field violation" {
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(
      state_json(state_body("", "", "true", "true")),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("driving")),
  )
  let emergency = state_body("", "", "true", "false").replace(
    old="\"activeEmergencyStop\":\"NONE\"",
    new="\"activeEmergencyStop\":\"REMOTE\"",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(emergency)),
    Err(@moonfleetlink.VdaError::InvalidField("driving")),
  )
  let field = state_body("", "", "true", "false").replace(
    old="\"fieldViolation\":false",
    new="\"fieldViolation\":true",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(field)),
    Err(@moonfleetlink.VdaError::InvalidField("driving")),
  )
}

///|
test "power supply and error levels use bounded or fail-closed values" {
  let low_charge = state_body("", "", "false", "false").replace(
    old="\"stateOfCharge\":76.5",
    new="\"stateOfCharge\":101",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(low_charge)),
    Err(@moonfleetlink.VdaError::InvalidField("stateOfCharge")),
  )
  let bad_level = state_body("", "", "false", "false").replace(
    old="\"errorLevel\":\"WARNING\"",
    new="\"errorLevel\":\"INFO\"",
  )
  assert_eq(
    @moonfleetlink.RobotStateMessage::from_json(state_json(bad_level)),
    Err(@moonfleetlink.VdaError::InvalidField("errorLevel")),
  )
}
