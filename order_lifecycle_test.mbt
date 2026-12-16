///|
fn lifecycle_decode(
  order_id : String,
  update_id : Int32,
  nodes : String,
  edges : String,
) -> @moonfleetlink.VdaOrder raise {
  let text = "{\"headerId\":1,\"timestamp\":\"2026-12-16T02:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"\{order_id}\",\"orderUpdateId\":\{update_id},\"nodes\":[\{nodes}],\"edges\":[\{edges}]}"
  let value = @json.parse(text, max_nesting_depth=128) catch {
    _ => fail("lifecycle test JSON is invalid")
  }
  @moonfleetlink.VdaOrder::from_json(value).unwrap()
}

///|
fn lifecycle_node(
  id : String,
  sequence : Int32,
  released : Bool,
  actions : String,
) -> String {
  "{\"nodeId\":\"\{id}\",\"sequenceId\":\{sequence},\"released\":\{released},\"actions\":[\{actions}]}"
}

///|
fn lifecycle_edge(id : String, sequence : Int32, released : Bool) -> String {
  "{\"edgeId\":\"\{id}\",\"sequenceId\":\{sequence},\"released\":\{released},\"actions\":[]}"
}

///|
fn lifecycle_initial(id : String) -> @moonfleetlink.VdaOrder raise {
  lifecycle_decode(
    id,
    0,
    "\{lifecycle_node("n0", 0, true, "")},\{lifecycle_node("n2", 2, true, "")},\{lifecycle_node("n4", 4, false, "")}",
    "\{lifecycle_edge("e1", 1, true)},\{lifecycle_edge("e3", 3, false)}",
  )
}

///|
fn lifecycle_update(
  id : String,
  update_id : Int32,
) -> @moonfleetlink.VdaOrder raise {
  lifecycle_decode(
    id,
    update_id,
    "\{lifecycle_node("n2", 2, true, "")},\{lifecycle_node("n4", 4, true, "")},\{lifecycle_node("n6", 6, false, "")}",
    "\{lifecycle_edge("e3", 3, true)},\{lifecycle_edge("e5", 5, false)}",
  )
}

///|
test "lifecycle accepts a new order and increments through stitching updates" {
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  let initial = lifecycle_initial("order-1")
  let first = lifecycle.accept(initial).unwrap()
  assert_eq(first.order_id, "order-1")
  assert_eq(first.previous_update_id, None)
  assert_eq(first.accepted_update_id, 0U)
  assert_eq(first.decision_node_id, "n2")
  assert_eq(first.decision_sequence_id, 2U)
  assert_eq(lifecycle.state(), @moonfleetlink.OrderLifecycleState::Active)
  assert_eq(lifecycle.decision_point().unwrap().node_id, "n2")

  let update = lifecycle_update("order-1", 1)
  let accepted = lifecycle.accept(update).unwrap()
  assert_eq(accepted.previous_update_id, Some(0U))
  assert_eq(accepted.accepted_update_id, 1U)
  assert_eq(accepted.decision_node_id, "n4")
  assert_eq(accepted.decision_sequence_id, 4U)
  assert_true(accepted.replaced_horizon)
  assert_eq(lifecycle.current_order().unwrap().order_update_id, 1U)
}

///|
test "lifecycle rejects duplicate deprecated and non-sequential updates" {
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  ignore(lifecycle.accept(lifecycle_initial("order-1")).unwrap())
  assert_eq(
    lifecycle.accept(lifecycle_initial("order-1")),
    Err(@moonfleetlink.OrderLifecycleError::DuplicateUpdate("order-1", 0U)),
  )
  ignore(lifecycle.accept(lifecycle_update("order-1", 1)))
  assert_eq(
    lifecycle.accept(lifecycle_initial("order-1")),
    Err(@moonfleetlink.OrderLifecycleError::DeprecatedUpdate("order-1", 0U, 1U)),
  )
  assert_eq(
    lifecycle.accept(lifecycle_update("order-1", 3)),
    Err(
      @moonfleetlink.OrderLifecycleError::NonSequentialUpdate("order-1", 2U, 3U),
    ),
  )
  assert_eq(lifecycle.current_order().unwrap().order_update_id, 1U)
}

///|
test "lifecycle rejects updates that do not start at the decision point" {
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  ignore(lifecycle.accept(lifecycle_initial("order-1")).unwrap())
  let mismatch = lifecycle_decode(
    "order-1",
    1,
    "\{lifecycle_node("other", 2, true, "")},\{lifecycle_node("n4", 4, false, "")}",
    lifecycle_edge("e3", 3, false),
  )
  assert_eq(
    lifecycle.accept(mismatch),
    Err(
      @moonfleetlink.OrderLifecycleError::DecisionPointMismatch("order-1", 2U),
    ),
  )
  let changed = lifecycle_decode(
    "order-1",
    1,
    "\{lifecycle_node("n2", 2, true, "{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\"}")},\{lifecycle_node("n4", 4, true, "")}",
    lifecycle_edge("e3", 3, true),
  )
  assert_eq(
    lifecycle.accept(changed),
    Err(@moonfleetlink.OrderLifecycleError::DecisionPointChanged("n2", 2U)),
  )
}

///|
test "active order cannot be silently replaced by a different order id" {
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  ignore(lifecycle.accept(lifecycle_initial("order-1")).unwrap())
  assert_eq(
    lifecycle.accept(lifecycle_initial("order-2")),
    Err(@moonfleetlink.OrderLifecycleError::ActiveOrderConflict("order-1")),
  )
  let nonzero = lifecycle_initial("order-2")
  assert_eq(
    @moonfleetlink.OrderLifecycle::new().accept({
      ..nonzero,
      order_update_id: 2U,
    }),
    Err(@moonfleetlink.OrderLifecycleError::NewOrderUpdateMustBeZero(2U)),
  )
}

///|
test "completed order becomes idle for a new order" {
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  ignore(lifecycle.accept(lifecycle_initial("order-1")).unwrap())
  assert_eq(
    lifecycle.complete("order-2"),
    Err(
      @moonfleetlink.OrderLifecycleError::CompletionOrderMismatch(
        "order-1", "order-2",
      ),
    ),
  )
  assert_eq(lifecycle.complete("order-1"), Ok(()))
  assert_eq(lifecycle.state(), @moonfleetlink.OrderLifecycleState::Completed)
  assert_eq(lifecycle.current_order(), None)
  assert_eq(
    lifecycle.accept(lifecycle_initial("order-2")).unwrap().order_id,
    "order-2",
  )
}

///|
test "cancellation preserves identifiers and blocks updates to canceled order" {
  let lifecycle = @moonfleetlink.OrderLifecycle::new()
  ignore(lifecycle.accept(lifecycle_initial("order-1")).unwrap())
  ignore(lifecycle.accept(lifecycle_update("order-1", 1)))
  assert_eq(
    lifecycle.cancel(Some("wrong")),
    Err(
      @moonfleetlink.OrderLifecycleError::CancelOrderMismatch(
        "order-1", "wrong",
      ),
    ),
  )
  let cancellation = lifecycle.cancel(None).unwrap()
  assert_eq(cancellation.order_id, "order-1")
  assert_eq(cancellation.kept_update_id, 1U)
  assert_eq(cancellation.decision_sequence_id, 4U)
  assert_eq(lifecycle.state(), @moonfleetlink.OrderLifecycleState::Canceled)
  assert_eq(lifecycle.current_order(), None)
  assert_eq(
    lifecycle.accept(lifecycle_update("order-1", 2)),
    Err(@moonfleetlink.OrderLifecycleError::UpdateFollowingCancel("order-1")),
  )
  assert_eq(
    lifecycle.accept(lifecycle_initial("order-2")).unwrap().order_id,
    "order-2",
  )
}

///|
test "lifecycle errors expose stable VDA reason codes" {
  assert_eq(
    @moonfleetlink.OrderLifecycleError::UpdateFollowingCancel("order-1").reason_code(),
    "ORDER_UPDATE_FOLLOWING_CANCEL",
  )
  assert_eq(
    @moonfleetlink.OrderLifecycleError::NoOrderToCancel.reason_code(),
    "NO_ORDER_TO_CANCEL",
  )
  assert_eq(
    @moonfleetlink.OrderLifecycleError::DeprecatedUpdate("order-1", 1U, 2U).reason_code(),
    "ORDER_UPDATE_DEPRECATED",
  )
  assert_eq(
    @moonfleetlink.OrderLifecycle::new().cancel(None),
    Err(@moonfleetlink.OrderLifecycleError::NoOrderToCancel),
  )
}
