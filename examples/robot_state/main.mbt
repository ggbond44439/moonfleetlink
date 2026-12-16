///|
fn main raise {
  let value = @json.parse(
    "{\"headerId\":13,\"timestamp\":\"2026-12-16T06:10:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"pick-42\",\"orderUpdateId\":1,\"lastNodeId\":\"n2\",\"lastNodeSequenceId\":2,\"nodeStates\":[{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":true},{\"nodeId\":\"n6\",\"sequenceId\":6,\"released\":false}],\"edgeStates\":[{\"edgeId\":\"e5\",\"sequenceId\":5,\"released\":false}],\"driving\":false,\"paused\":false,\"mobileRobotPosition\":{\"x\":3.2,\"y\":1.1,\"theta\":0.25,\"mapId\":\"map-1\",\"localized\":true,\"localizationScore\":0.98},\"velocity\":{\"vx\":0,\"vy\":0,\"omega\":0},\"loads\":[{\"loadId\":\"load-7\",\"loadType\":\"EURO\",\"weight\":120}],\"actionStates\":[{\"actionId\":\"a1\",\"actionType\":\"pick\",\"actionStatus\":\"FINISHED\"}],\"instantActionStates\":[{\"actionId\":\"i1\",\"actionType\":\"stateRequest\",\"actionStatus\":\"RUNNING\"}],\"powerSupply\":{\"stateOfCharge\":76.5,\"batteryVoltage\":48.2,\"batteryHealth\":94,\"charging\":false,\"range\":4200},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded state JSON is invalid")
  }
  let state = @moonfleetlink.RobotStateMessage::from_json(value).unwrap()
  println(
    "order=\{state.order_id} update=\{state.order_update_id} driving=\{state.driving} node_states=\{state.node_states.length()} edge_states=\{state.edge_states.length()}",
  )
  println(
    "map=\{state.mobile_robot_position.unwrap().map_id} localized=\{state.mobile_robot_position.unwrap().localized} battery=\{state.power_supply.state_of_charge}% safe=\{state.safety_state.field_violation == false}",
  )
}
