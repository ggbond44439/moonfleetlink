///|
fn order_header_fields() -> String {
  "\"headerId\":1,\"timestamp\":\"2026-12-16T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\""
}

///|
type OrderDecodeResult = Result[
  @moonfleetlink.VdaOrder,
  @moonfleetlink.VdaError,
]

///|
fn decode_order(body : String) -> OrderDecodeResult {
  let value = @json.parse(
    "{\{order_header_fields()},\{body}}",
    max_nesting_depth=128,
  ) catch {
    _ => return Err(@moonfleetlink.VdaError::InvalidField("testJson"))
  }
  @moonfleetlink.VdaOrder::from_json(value)
}

///|
fn minimal_node(sequence : String, released : Bool) -> String {
  "{\"nodeId\":\"n\{sequence}\",\"sequenceId\":\{sequence},\"released\":\{released},\"actions\":[]}"
}

///|
test "complete order graph round-trips positions trajectories corridors and actions" {
  let body = "\"orderId\":\"order-1\",\"orderUpdateId\":0,\"orderDescription\":\"pick and deliver\",\"nodes\":[{\"nodeId\":\"home\",\"sequenceId\":0,\"released\":true,\"nodePosition\":{\"x\":0,\"y\":0,\"theta\":0,\"allowedDeviationXY\":{\"a\":0.1,\"b\":0.05,\"theta\":0},\"allowedDeviationTheta\":0.2,\"mapId\":\"map-1\"},\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"action-1\",\"blockingType\":\"HARD\",\"actionParameters\":[{\"key\":\"loadId\",\"value\":\"load-1\"}],\"retriable\":true}]},{\"nodeId\":\"goal\",\"sequenceId\":2,\"nodeDescriptor\":\"Delivery station\",\"released\":true,\"actions\":[]}],\"edges\":[{\"edgeId\":\"route-1\",\"sequenceId\":1,\"released\":true,\"maximumSpeed\":1.5,\"orientation\":0,\"orientationType\":\"TANGENTIAL\",\"reachOrientationBeforeEntering\":true,\"trajectory\":{\"degree\":2,\"knotVector\":[0,0,0,1,1,1],\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":1,\"weight\":2},{\"x\":2,\"y\":0}]},\"length\":3.2,\"corridor\":{\"leftWidth\":0.5,\"rightWidth\":0.4,\"corridorReferencePoint\":\"CONTOUR\",\"releaseRequired\":true,\"releaseLossBehavior\":\"RETURN\"},\"actions\":[]}]"
  let order = decode_order(body).unwrap()
  assert_eq(order.order_id, "order-1")
  assert_eq(order.nodes.length(), 2)
  assert_eq(order.edges.length(), 1)
  assert_eq(order.nodes[0].sequence_id, 0U)
  assert_eq(order.edges[0].sequence_id, 1U)
  assert_eq(order.nodes[1].sequence_id, 2U)
  assert_eq(
    order.nodes[0].actions[0].blocking_type,
    @moonfleetlink.BlockingType::Hard,
  )
  assert_eq(order.nodes[0].actions[0].action_parameters.length(), 1)
  assert_eq(order.edges[0].trajectory.unwrap().control_points.length(), 3)
  assert_eq(order.edges[0].corridor.unwrap().left_width, 0.5)
  assert_eq(@moonfleetlink.VdaOrder::from_json(order.to_json()), Ok(order))
  assert_eq(order.validate(), Ok(()))
  assert_eq(order.base_end_sequence(), Some(2U))
}

///|
test "single-node order is valid and has no open edge" {
  let body = "\"orderId\":\"single\",\"orderUpdateId\":3,\"nodes\":[\{minimal_node("0", true)}],\"edges\":[]"
  let order = decode_order(body).unwrap()
  assert_eq(order.nodes.length(), 1)
  assert_eq(order.edges.length(), 0)
  assert_eq(order.base_end_sequence(), Some(0U))
  assert_eq(@moonfleetlink.VdaOrder::from_json(order.to_json()), Ok(order))
}

///|
test "order graph rejects non-alternating nodes and edges" {
  let missing_edge = "\"orderId\":\"bad\",\"orderUpdateId\":0,\"nodes\":[\{minimal_node("0", true)},\{minimal_node("2", true)}],\"edges\":[]"
  assert_eq(
    decode_order(missing_edge),
    Err(@moonfleetlink.VdaError::InvalidGraph("nodes and edges must alternate")),
  )
  let empty = "\"orderId\":\"empty\",\"orderUpdateId\":0,\"nodes\":[],\"edges\":[]"
  assert_eq(
    decode_order(empty),
    Err(
      @moonfleetlink.VdaError::InvalidGraph(
        "an order requires at least one node",
      ),
    ),
  )
}

///|
test "order graph enforces contiguous node and edge sequence ids" {
  let body = "\"orderId\":\"bad-seq\",\"orderUpdateId\":0,\"nodes\":[\{minimal_node("0", true)},\{minimal_node("4", true)}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":true,\"actions\":[]}]"
  assert_eq(
    decode_order(body),
    Err(
      @moonfleetlink.VdaError::InvalidGraph(
        "node sequenceId values must increase by 2",
      ),
    ),
  )
}

///|
test "released base must precede horizon-only items" {
  let body = "\"orderId\":\"horizon\",\"orderUpdateId\":0,\"nodes\":[\{minimal_node("0", true)},\{minimal_node("2", true)}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":false,\"actions\":[]}]"
  assert_eq(
    decode_order(body),
    Err(
      @moonfleetlink.VdaError::InvalidGraph(
        "released items cannot follow the horizon",
      ),
    ),
  )
  let first_horizon = "\"orderId\":\"horizon\",\"orderUpdateId\":0,\"nodes\":[\{minimal_node("0", false)}],\"edges\":[]"
  assert_eq(
    decode_order(first_horizon),
    Err(
      @moonfleetlink.VdaError::InvalidGraph("the first node must be released"),
    ),
  )
}

///|
test "action ids are unique across the complete order" {
  let body = "\"orderId\":\"actions\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"same\",\"blockingType\":\"NONE\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true,\"actions\":[{\"actionType\":\"drop\",\"actionId\":\"same\",\"blockingType\":\"SOFT\"}]}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":true,\"actions\":[]}]"
  assert_eq(
    decode_order(body),
    Err(@moonfleetlink.VdaError::DuplicateActionId("same")),
  )
}

///|
test "action codec validates blocking types parameters and retriable" {
  let action = @moonfleetlink.VdaAction::from_json(
    @json.parse(
      "{\"actionType\":\"pick\",\"actionId\":\"a1\",\"actionDescriptor\":\"Pick load\",\"blockingType\":\"SINGLE\",\"retriable\":true,\"actionParameters\":[{\"key\":\"loadId\",\"value\":\"L-1\"},{\"key\":\"height\",\"value\":0.2}]}",
    ),
  ).unwrap()
  assert_eq(action.blocking_type, @moonfleetlink.BlockingType::Single)
  assert_true(action.retriable)
  assert_eq(action.action_parameters.length(), 2)
  assert_eq(@moonfleetlink.VdaAction::from_json(action.to_json()), Ok(action))
  assert_eq(
    @moonfleetlink.VdaAction::from_json(
      @json.parse(
        "{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"BOGUS\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("blockingType")),
  )
  assert_eq(
    @moonfleetlink.VdaAction::from_json(
      @json.parse(
        "{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\",\"actionParameters\":[{\"key\":\"x\",\"value\":null}]}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("value")),
  )
}

///|
test "action parameters reject duplicate keys" {
  assert_eq(
    @moonfleetlink.VdaAction::from_json(
      @json.parse(
        "{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\",\"actionParameters\":[{\"key\":\"id\",\"value\":\"1\"},{\"key\":\"id\",\"value\":\"2\"}]}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("actionParameters")),
  )
}

///|
test "trajectory enforces NURBS degree control point and knot invariants" {
  let trajectory = @moonfleetlink.Trajectory::from_json(
    @json.parse(
      "{\"degree\":2,\"knotVector\":[0,0,0,1,1,1],\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":1},{\"x\":2,\"y\":0}]}",
    ),
  ).unwrap()
  assert_eq(trajectory.degree, 2U)
  assert_eq(trajectory.knot_vector.unwrap().length(), 6)
  assert_eq(
    @moonfleetlink.Trajectory::from_json(
      @json.parse(
        "{\"degree\":2,\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":1}]}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("controlPoints")),
  )
  assert_eq(
    @moonfleetlink.Trajectory::from_json(
      @json.parse(
        "{\"degree\":1,\"knotVector\":[0,0.8,0.5,1],\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":1}]}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("knotVector")),
  )
}

///|
test "node positions enforce angle deviation and map identities" {
  let position = @moonfleetlink.NodePosition::from_json(
    @json.parse(
      "{\"x\":1,\"y\":2,\"theta\":0.5,\"allowedDeviationXY\":{\"a\":0.2,\"b\":0.1,\"theta\":0.2},\"allowedDeviationTheta\":0.1,\"mapId\":\"m1\"}",
    ),
  ).unwrap()
  assert_eq(position.allowed_deviation_xy.unwrap().a, 0.2)
  assert_eq(position.map_id, "m1")
  assert_eq(
    @moonfleetlink.NodePosition::from_json(
      @json.parse("{\"x\":1,\"y\":2,\"theta\":4,\"mapId\":\"m1\"}"),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("theta")),
  )
  assert_eq(
    @moonfleetlink.NodePosition::from_json(
      @json.parse("{\"x\":1,\"y\":2,\"mapId\":\"\"}"),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("mapId")),
  )
}

///|
test "order requires a supported header and non-empty order id" {
  let invalid_header = @json.parse(
    "{\"headerId\":1,\"timestamp\":\"2026-12-16T01:02:03.004Z\",\"version\":\"2.1.0\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"o\",\"orderUpdateId\":0,\"nodes\":[\{minimal_node("0", true)}],\"edges\":[]}",
  )
  assert_eq(
    @moonfleetlink.VdaOrder::from_json(invalid_header),
    Err(
      @moonfleetlink.VdaError::UnsupportedVersion(
        @moonfleetlink.VdaVersion::parse("2.1.0").unwrap(),
      ),
    ),
  )
  let empty_id = "\"orderId\":\"\",\"orderUpdateId\":0,\"nodes\":[\{minimal_node("0", true)}],\"edges\":[]"
  assert_eq(
    decode_order(empty_id),
    Err(@moonfleetlink.VdaError::InvalidField("orderId")),
  )
}
