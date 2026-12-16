///|
fn base_end(order : @moonfleetlink.VdaOrder) -> String {
  match order.base_end_sequence() {
    Some(value) => value.to_string()
    None => "none"
  }
}

///|
fn blocking_type(value : @moonfleetlink.BlockingType) -> String {
  match value {
    @moonfleetlink.BlockingType::NoBlocking => "NONE"
    @moonfleetlink.BlockingType::Single => "SINGLE"
    @moonfleetlink.BlockingType::Soft => "SOFT"
    @moonfleetlink.BlockingType::Hard => "HARD"
  }
}

///|
fn main raise {
  let value = @json.parse(
    "{\"headerId\":4,\"timestamp\":\"2026-12-16T03:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"pick-42\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"home\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"action-1\",\"blockingType\":\"HARD\",\"actionParameters\":[{\"key\":\"loadId\",\"value\":\"load-7\"}]}]},{\"nodeId\":\"drop\",\"sequenceId\":2,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"route-1\",\"sequenceId\":1,\"released\":false,\"trajectory\":{\"degree\":1,\"controlPoints\":[{\"x\":0,\"y\":0},{\"x\":4,\"y\":0}]},\"actions\":[]}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded order JSON is invalid")
  }
  let order = @moonfleetlink.VdaOrder::from_json(value).unwrap()
  println(
    "order=\{order.order_id} nodes=\{order.nodes.length()} edges=\{order.edges.length()} base_end=\{base_end(order)} valid=\{order.validate() == Ok(())}",
  )
  println(
    "first_action=\{order.nodes[0].actions[0].action_type} blocking=\{blocking_type(order.nodes[0].actions[0].blocking_type)} trajectory_points=\{order.edges[0].trajectory.unwrap().control_points.length()}",
  )
}
