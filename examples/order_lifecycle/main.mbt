///|
fn decode_order(text : String) -> @moonfleetlink.VdaOrder raise {
  let value = @json.parse(text, max_nesting_depth=128) catch {
    _ => fail("example order JSON is invalid")
  }
  @moonfleetlink.VdaOrder::from_json(value).unwrap()
}

///|
fn state_name(value : @moonfleetlink.OrderLifecycleState) -> String {
  match value {
    @moonfleetlink.OrderLifecycleState::Idle => "Idle"
    @moonfleetlink.OrderLifecycleState::Active => "Active"
    @moonfleetlink.OrderLifecycleState::Completed => "Completed"
    @moonfleetlink.OrderLifecycleState::Canceled => "Canceled"
  }
}

///|
fn main raise {
  let initial = decode_order(
    "{\"headerId\":1,\"timestamp\":\"2026-12-16T02:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true,\"actions\":[]},{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":true,\"actions\":[]},{\"edgeId\":\"e3\",\"sequenceId\":3,\"released\":false,\"actions\":[]}]}",
  )
  let update = decode_order(
    "{\"headerId\":2,\"timestamp\":\"2026-12-16T02:00:01.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":1,\"nodes\":[{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":true,\"actions\":[]},{\"nodeId\":\"n4\",\"sequenceId\":4,\"released\":true,\"actions\":[]},{\"nodeId\":\"n6\",\"sequenceId\":6,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"e3\",\"sequenceId\":3,\"released\":true,\"actions\":[]},{\"edgeId\":\"e5\",\"sequenceId\":5,\"released\":false,\"actions\":[]}]}",
  )
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  let accepted = lifecycle.accept(initial).unwrap()
  println(
    "initial=\{accepted.order_id} update=\{accepted.accepted_update_id} decision=\{accepted.decision_node_id}@\{accepted.decision_sequence_id}",
  )
  let advanced = lifecycle.accept(update).unwrap()
  let duplicate_rejected = match lifecycle.accept(update) {
    Err(@moonfleetlink.OrderLifecycleError::DuplicateUpdate(_, _)) => true
    _ => false
  }
  println(
    "updated=true previous=\{advanced.previous_update_id.unwrap()} decision=\{advanced.decision_node_id}@\{advanced.decision_sequence_id} duplicate_rejected=\{duplicate_rejected} state=\{state_name(lifecycle.state())}",
  )
  let canceled = lifecycle.cancel(None).unwrap()
  println(
    "canceled=\{canceled.order_id} kept_update=\{canceled.kept_update_id} state=\{state_name(lifecycle.state())}",
  )
}
