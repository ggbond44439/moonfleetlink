///|
fn main raise {
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let policy = @moonfleetlink.ConnectionRetryPolicy::new(100, 1_000).unwrap()
  let runtime = @moonfleetlink.VdaRuntime::new(identity, policy, 8).unwrap()
  let connection = runtime.process_connection(
    @moonfleetlink.ConnectionEvent::Connect,
  )
  let order_json = @json.parse(
    "{\"headerId\":30,\"timestamp\":\"2026-12-16T13:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\"}]},{\"nodeId\":\"n2\",\"sequenceId\":2,\"released\":false,\"actions\":[]}],\"edges\":[{\"edgeId\":\"e1\",\"sequenceId\":1,\"released\":false,\"actions\":[]}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded runtime order JSON is invalid")
  }
  let order = @moonfleetlink.VdaOrder::from_json(order_json).unwrap()
  let accepted = runtime.submit_order(order).unwrap()
  println(
    "connection_actions=\{connection.length()} accepted=\{accepted.acceptance.order_id} admitted=\{accepted.admitted_actions.join(",")} ready=\{accepted.ready_actions.join(",")}",
  )
  ignore(runtime.begin_action("a1"))
  ignore(runtime.mark_action_running("a1"))
  ignore(runtime.finish_action("a1"))
  let canceled = runtime.cancel_order(None).unwrap()
  println(
    "canceled=\{canceled.cancellation.order_id} failed_actions=\{canceled.failed_actions.length()} runtime_ready=\{runtime.ready_actions().length()}",
  )
}
