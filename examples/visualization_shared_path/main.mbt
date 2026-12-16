///|
fn main raise {
  let state_json = @json.parse(
    "{\"headerId\":13,\"timestamp\":\"2026-12-16T10:59:59.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":true,\"paused\":false,\"mobileRobotPosition\":{\"x\":1,\"y\":2,\"theta\":0.2,\"mapId\":\"map-1\",\"localized\":true},\"velocity\":{\"vx\":0.5,\"vy\":0,\"omega\":0},\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":75,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded state JSON is invalid")
  }
  let visualization_json = @json.parse(
    "{\"headerId\":20,\"timestamp\":\"2026-12-16T11:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"referenceStateHeaderId\":13,\"plannedPath\":{\"trajectory\":{\"degree\":1,\"controlPoints\":[{\"x\":1,\"y\":2},{\"x\":4,\"y\":2}]},\"traversedNodes\":[\"n0\",\"n2\"]},\"intermediatePath\":{\"polyline\":[{\"x\":2,\"y\":2,\"theta\":0,\"eta\":\"2026-12-16T11:00:02.000Z\"},{\"x\":3,\"y\":2,\"theta\":0,\"eta\":\"2026-12-16T11:00:04.000Z\"}]},\"mobileRobotPosition\":{\"x\":1.1,\"y\":2,\"theta\":0.2,\"mapId\":\"map-1\",\"localized\":true},\"velocity\":{\"vx\":0.6,\"vy\":0,\"omega\":0}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded visualization JSON is invalid")
  }
  let tracker = @moonfleetlink.VisualizationTracker::new()
  tracker.update_state(
    @moonfleetlink.RobotStateMessage::from_json(state_json).unwrap(),
  )
  let view = tracker
    .apply_visualization(
      @moonfleetlink.VisualizationMessage::from_json(visualization_json).unwrap(),
    )
    .unwrap()
  println(
    "state=\{view.state_header_id} order=\{view.order_id} planned_points=\{view.planned_path.unwrap().trajectory.control_points.length()} waypoints=\{view.intermediate_path.unwrap().polyline.length()}",
  )
  println(
    "traversed=\{view.planned_path.unwrap().traversed_nodes.join(",")} eta=\{view.intermediate_path.unwrap().polyline[1].eta} velocity=\{view.velocity.unwrap().vx.unwrap()}",
  )
}
