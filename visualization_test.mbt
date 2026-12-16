///|
fn visualization_json(
  manufacturer : String,
  reference : Int32,
  body : String,
) -> Json raise {
  let suffix = if body.is_empty() { "" } else { ",\{body}" }
  @json.parse(
    "{\"headerId\":20,\"timestamp\":\"2026-12-16T11:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"\{manufacturer}\",\"serialNumber\":\"0001\",\"referenceStateHeaderId\":\{reference}\{suffix}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("visualization test JSON is invalid")
  }
}

///|
fn visualization_state(header_id : Int32, manufacturer : String) -> Json raise {
  @json.parse(
    "{\"headerId\":\{header_id},\"timestamp\":\"2026-12-16T10:59:59.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"\{manufacturer}\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":true,\"paused\":false,\"mobileRobotPosition\":{\"x\":1,\"y\":2,\"theta\":0.2,\"mapId\":\"map-1\",\"localized\":true},\"velocity\":{\"vx\":0.5,\"vy\":0,\"omega\":0.1},\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":75,\"charging\":false},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("visualization state JSON is invalid")
  }
}

///|
fn shared_path_body() -> String {
  "\"plannedPath\":{\"trajectory\":{\"degree\":1,\"controlPoints\":[{\"x\":1,\"y\":2},{\"x\":4,\"y\":2}]},\"traversedNodes\":[\"n0\",\"n2\"]},\"intermediatePath\":{\"polyline\":[{\"x\":2,\"y\":2,\"theta\":0,\"eta\":\"2026-12-16T11:00:02.000Z\"},{\"x\":3,\"y\":2,\"theta\":0,\"eta\":\"2026-12-16T11:00:04.000Z\"}]},\"mobileRobotPosition\":{\"x\":1.1,\"y\":2,\"theta\":0.2,\"mapId\":\"map-1\",\"localized\":true},\"velocity\":{\"vx\":0.6,\"vy\":0,\"omega\":0.1}"
}

///|
test "visualization round-trips planned path intermediate ETA and pose" {
  let message = @moonfleetlink.VisualizationMessage::from_json(
    visualization_json("KIT", 13, shared_path_body()),
  ).unwrap()
  assert_eq(message.reference_state_header_id, 13U)
  assert_eq(message.planned_path.unwrap().traversed_nodes, ["n0", "n2"])
  assert_eq(
    message.intermediate_path.unwrap().polyline[1].eta,
    "2026-12-16T11:00:04.000Z",
  )
  assert_eq(message.mobile_robot_position.unwrap().x, 1.1)
  assert_eq(
    @moonfleetlink.VisualizationMessage::from_json(message.to_json()),
    Ok(message),
  )
}

///|
test "visualization tracker binds updates to the latest matching state" {
  let tracker = @moonfleetlink.VisualizationTracker::new()
  assert_eq(
    tracker.apply_visualization(
      @moonfleetlink.VisualizationMessage::from_json(
        visualization_json("KIT", 13, ""),
      ).unwrap(),
    ),
    Err(@moonfleetlink.VisualizationError::NoReferenceState),
  )
  let state = @moonfleetlink.RobotStateMessage::from_json(
    visualization_state(13, "KIT"),
  ).unwrap()
  tracker.update_state(state)
  assert_eq(tracker.latest_state_header_id(), Some(13U))
  let view = tracker
    .apply_visualization(
      @moonfleetlink.VisualizationMessage::from_json(
        visualization_json("KIT", 13, shared_path_body()),
      ).unwrap(),
    )
    .unwrap()
  assert_eq(view.state_header_id, 13U)
  assert_eq(view.order_id, "order-1")
  assert_eq(view.planned_path.unwrap().trajectory.control_points.length(), 2)
  assert_eq(tracker.last_visualization_header_id(), Some(20U))
}

///|
test "visualization falls back to state position and velocity" {
  let tracker = @moonfleetlink.VisualizationTracker::new()
  tracker.update_state(
    @moonfleetlink.RobotStateMessage::from_json(visualization_state(13, "KIT")).unwrap(),
  )
  let message = @moonfleetlink.VisualizationMessage::from_json(
    visualization_json("KIT", 13, ""),
  ).unwrap()
  let view = tracker.apply_visualization(message).unwrap()
  assert_eq(view.mobile_robot_position.unwrap().x, 1.0)
  assert_eq(view.velocity.unwrap().vx, Some(0.5))
}

///|
test "visualization rejects stale references and mismatched robot identity" {
  let tracker = @moonfleetlink.VisualizationTracker::new()
  tracker.update_state(
    @moonfleetlink.RobotStateMessage::from_json(visualization_state(13, "KIT")).unwrap(),
  )
  assert_eq(
    tracker.apply_visualization(
      @moonfleetlink.VisualizationMessage::from_json(
        visualization_json("KIT", 12, ""),
      ).unwrap(),
    ),
    Err(@moonfleetlink.VisualizationError::ReferenceMismatch(13U, 12U)),
  )
  assert_eq(
    tracker.apply_visualization(
      @moonfleetlink.VisualizationMessage::from_json(
        visualization_json("OTHER", 13, ""),
      ).unwrap(),
    ),
    Err(
      @moonfleetlink.VisualizationError::IdentityMismatch(
        "KIT/0001", "OTHER/0001",
      ),
    ),
  )
  tracker.update_state(
    @moonfleetlink.RobotStateMessage::from_json(visualization_state(14, "KIT")).unwrap(),
  )
  assert_eq(
    tracker.apply_visualization(
      @moonfleetlink.VisualizationMessage::from_json(
        visualization_json("KIT", 13, ""),
      ).unwrap(),
    ),
    Err(@moonfleetlink.VisualizationError::ReferenceMismatch(14U, 13U)),
  )
}

///|
test "intermediate paths require ascending valid ETAs and increasing timestamps" {
  let invalid_eta = visualization_json(
    "KIT", 13, "\"intermediatePath\":{\"polyline\":[{\"x\":2,\"y\":2,\"eta\":\"tomorrow\"}]}",
  )
  assert_eq(
    @moonfleetlink.VisualizationMessage::from_json(invalid_eta),
    Err(@moonfleetlink.VdaError::InvalidField("eta")),
  )
  let descending = visualization_json(
    "KIT", 13, "\"intermediatePath\":{\"polyline\":[{\"x\":2,\"y\":2,\"eta\":\"2026-12-16T11:00:05.000Z\"},{\"x\":3,\"y\":2,\"eta\":\"2026-12-16T11:00:04.000Z\"}]}",
  )
  assert_eq(
    @moonfleetlink.VisualizationMessage::from_json(descending),
    Err(@moonfleetlink.VdaError::InvalidField("polyline")),
  )
  let empty = visualization_json(
    "KIT", 13, "\"intermediatePath\":{\"polyline\":[]}",
  )
  assert_eq(
    @moonfleetlink.VisualizationMessage::from_json(empty),
    Err(@moonfleetlink.VdaError::InvalidField("polyline")),
  )
}

///|
test "visualization validates planned trajectory and waypoint orientation" {
  let trajectory = visualization_json(
    "KIT", 13, "\"plannedPath\":{\"trajectory\":{\"degree\":2,\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":1}]}}",
  )
  assert_eq(
    @moonfleetlink.VisualizationMessage::from_json(trajectory),
    Err(@moonfleetlink.VdaError::InvalidField("controlPoints")),
  )
  let angle = visualization_json(
    "KIT", 13, "\"intermediatePath\":{\"polyline\":[{\"x\":2,\"y\":2,\"theta\":4,\"eta\":\"2026-12-16T11:00:02.000Z\"}]}",
  )
  assert_eq(
    @moonfleetlink.VisualizationMessage::from_json(angle),
    Err(@moonfleetlink.VdaError::InvalidField("theta")),
  )
}
