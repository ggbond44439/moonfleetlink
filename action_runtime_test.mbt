///|
fn runtime_action(
  id : String,
  blocking : @moonfleetlink.BlockingType,
  retriable : Bool,
) -> @moonfleetlink.VdaAction {
  {
    action_type: "testAction",
    action_id: id,
    action_descriptor: None,
    blocking_type: blocking,
    action_parameters: [],
    retriable,
  }
}

///|
test "action runtime enforces capacity and unique action ids" {
  assert_eq(
    @moonfleetlink.ActionRuntime::new(0),
    Err(@moonfleetlink.ActionRuntimeError::InvalidCapacity(0)),
  )
  let runtime = @moonfleetlink.ActionRuntime::new(1).unwrap()
  let action = runtime_action(
    "a1",
    @moonfleetlink.BlockingType::NoBlocking,
    false,
  )
  assert_eq(runtime.admit(action), Ok(()))
  assert_eq(
    runtime.admit(action),
    Err(@moonfleetlink.ActionRuntimeError::DuplicateAction("a1")),
  )
  assert_eq(
    runtime.admit(
      runtime_action("a2", @moonfleetlink.BlockingType::Soft, false),
    ),
    Err(@moonfleetlink.ActionRuntimeError::CapacityExceeded(1)),
  )
}

///|
test "NONE and SOFT actions run in parallel while SINGLE and HARD wait" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit(
      runtime_action("none", @moonfleetlink.BlockingType::NoBlocking, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("single", @moonfleetlink.BlockingType::Single, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("soft", @moonfleetlink.BlockingType::Soft, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("hard", @moonfleetlink.BlockingType::Hard, false),
    ),
  )
  assert_eq(runtime.set_driving(true), Ok(()))
  assert_eq(runtime.ready_actions(), ["none", "single"])
  assert_eq(runtime.begin("none"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(
    runtime.begin("single"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("none")),
  )
  assert_eq(
    runtime.mark_running("single"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("none")),
  )
  assert_eq(
    runtime.begin("hard"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("none")),
  )
  assert_eq(
    runtime.mark_running("hard"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("none")),
  )
  assert_eq(runtime.set_driving(false), Ok(()))
  assert_eq(runtime.ready_actions(), ["soft"])
  assert_eq(runtime.begin("soft"), Ok(()))
  assert_eq(
    runtime.status("none"),
    Some(@moonfleetlink.ActionStatus::Initializing),
  )
  assert_eq(
    runtime.status("soft"),
    Some(@moonfleetlink.ActionStatus::Initializing),
  )
}

///|
test "active SINGLE blocks every other action while allowing driving" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit(
      runtime_action("single", @moonfleetlink.BlockingType::Single, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("none", @moonfleetlink.BlockingType::NoBlocking, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("soft", @moonfleetlink.BlockingType::Soft, false),
    ),
  )
  assert_eq(runtime.set_driving(true), Ok(()))
  assert_eq(runtime.begin("single"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(
    runtime.begin("none"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("single")),
  )
  assert_eq(
    runtime.begin("soft"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("single")),
  )
}

///|
test "active HARD blocks NONE and prevents driving" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit(
      runtime_action("hard", @moonfleetlink.BlockingType::Hard, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("none", @moonfleetlink.BlockingType::NoBlocking, false),
    ),
  )
  assert_eq(runtime.begin("hard"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(
    runtime.begin("none"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("hard")),
  )
  assert_eq(
    runtime.set_driving(true),
    Err(
      @moonfleetlink.ActionRuntimeError::DrivingBlocked(
        "hard",
        @moonfleetlink.BlockingType::Hard,
      ),
    ),
  )
}

///|
test "unreleased order actions remain waiting until explicitly released" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit_order_action(
      runtime_action("horizon", @moonfleetlink.BlockingType::NoBlocking, false),
      false,
      "order-1",
    ),
  )
  assert_eq(runtime.ready_actions(), [])
  assert_eq(
    runtime.begin("horizon"),
    Err(@moonfleetlink.ActionRuntimeError::ActionNotReleased("horizon")),
  )
  assert_eq(
    runtime.mark_running("horizon"),
    Err(@moonfleetlink.ActionRuntimeError::ActionNotReleased("horizon")),
  )
  assert_eq(runtime.release("horizon"), Ok(()))
  assert_eq(runtime.ready_actions(), ["horizon"])
  assert_eq(runtime.begin("horizon"), Ok(()))
}

///|
test "HARD action blocks a following NONE action in the same group" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action("hard-first", @moonfleetlink.BlockingType::Hard, false),
      true,
      "order-1",
      "order-1/node/0",
      0,
    ),
  )
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action(
        "none-after",
        @moonfleetlink.BlockingType::NoBlocking,
        false,
      ),
      true,
      "order-1",
      "order-1/node/0",
      1,
    ),
  )
  assert_eq(runtime.ready_actions(), ["hard-first"])
  assert_eq(
    runtime.begin("none-after"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("hard-first")),
  )
  assert_eq(
    runtime.mark_running("none-after"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("hard-first")),
  )
  assert_eq(runtime.begin("hard-first"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(runtime.finish("hard-first"), Ok(()))
  assert_eq(runtime.ready_actions(), ["none-after"])
  assert_eq(runtime.begin("none-after"), Ok(()))
}

///|
test "SINGLE and HARD actions wait for every preceding group action" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action(
        "none-first",
        @moonfleetlink.BlockingType::NoBlocking,
        false,
      ),
      true,
      "order-2",
      "order-2/node/0",
      0,
    ),
  )
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action("hard-second", @moonfleetlink.BlockingType::Hard, false),
      true,
      "order-2",
      "order-2/node/0",
      1,
    ),
  )
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action(
        "none-third",
        @moonfleetlink.BlockingType::NoBlocking,
        false,
      ),
      true,
      "order-2",
      "order-2/node/0",
      2,
    ),
  )
  assert_eq(runtime.ready_actions(), ["none-first"])
  assert_eq(
    runtime.begin("hard-second"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("none-first")),
  )
  assert_eq(
    runtime.begin("none-third"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("hard-second")),
  )
  assert_eq(runtime.begin("none-first"), Ok(()))
  assert_eq(runtime.finish("none-first"), Ok(()))
  assert_eq(runtime.ready_actions(), ["hard-second"])
  assert_eq(runtime.begin("hard-second"), Ok(()))
  assert_eq(runtime.finish("hard-second"), Ok(()))
  assert_eq(runtime.ready_actions(), ["none-third"])
}

///|
test "parallel NONE and SOFT actions stop at a following group barrier" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action("none-a", @moonfleetlink.BlockingType::NoBlocking, false),
      true,
      "order-3",
      "order-3/edge/1",
      0,
    ),
  )
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action("soft-b", @moonfleetlink.BlockingType::Soft, false),
      true,
      "order-3",
      "order-3/edge/1",
      1,
    ),
  )
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action("hard-barrier", @moonfleetlink.BlockingType::Hard, false),
      true,
      "order-3",
      "order-3/edge/1",
      2,
    ),
  )
  ignore(
    runtime.admit_grouped_order_action(
      runtime_action(
        "none-tail",
        @moonfleetlink.BlockingType::NoBlocking,
        false,
      ),
      true,
      "order-3",
      "order-3/edge/1",
      3,
    ),
  )
  assert_eq(runtime.ready_actions(), ["none-a", "soft-b"])
  assert_eq(runtime.begin("none-a"), Ok(()))
  assert_eq(runtime.begin("soft-b"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(runtime.finish("none-a"), Ok(()))
  assert_eq(runtime.ready_actions(), [])
  assert_eq(runtime.finish("soft-b"), Ok(()))
  assert_eq(runtime.ready_actions(), ["hard-barrier"])
  assert_eq(
    runtime.begin("none-tail"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("hard-barrier")),
  )
}

///|
test "active SOFT and HARD actions block driving while NONE may still start" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit(
      runtime_action("soft", @moonfleetlink.BlockingType::Soft, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("hard", @moonfleetlink.BlockingType::Hard, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("instant", @moonfleetlink.BlockingType::NoBlocking, false),
    ),
  )
  assert_eq(runtime.begin("soft"), Ok(()))
  assert_eq(
    runtime.set_driving(true),
    Err(
      @moonfleetlink.ActionRuntimeError::DrivingBlocked(
        "soft",
        @moonfleetlink.BlockingType::Soft,
      ),
    ),
  )
  assert_eq(runtime.begin("instant"), Ok(()))
  assert_eq(
    runtime.begin("hard"),
    Err(@moonfleetlink.ActionRuntimeError::ActionBlocked("soft")),
  )
}

///|
test "action runtime pauses resumes finishes and rejects illegal transitions" {
  let runtime = @moonfleetlink.ActionRuntime::new(2).unwrap()
  ignore(
    runtime.admit(
      runtime_action("move", @moonfleetlink.BlockingType::Single, false),
    ),
  )
  assert_eq(runtime.begin("move"), Ok(()))
  assert_eq(runtime.mark_running("move"), Ok(()))
  assert_eq(runtime.pause("move"), Ok(()))
  assert_eq(runtime.status("move"), Some(@moonfleetlink.ActionStatus::Paused))
  assert_eq(runtime.resume_action("move"), Ok(()))
  assert_eq(runtime.finish("move"), Ok(()))
  assert_eq(runtime.status("move"), Some(@moonfleetlink.ActionStatus::Finished))
  assert_eq(
    runtime.finish("move"),
    Err(
      @moonfleetlink.ActionRuntimeError::InvalidTransition(
        "move",
        @moonfleetlink.ActionStatus::Finished,
        @moonfleetlink.ActionStatus::Finished,
      ),
    ),
  )
  assert_eq(runtime.clear_terminal(), 1)
  assert_eq(runtime.tracked_count(), 0)
}

///|
test "retriable failures wait for retry or skip and preserve diagnostics" {
  let runtime = @moonfleetlink.ActionRuntime::new(4).unwrap()
  ignore(
    runtime.admit(
      runtime_action("pick", @moonfleetlink.BlockingType::Hard, true),
    ),
  )
  assert_eq(runtime.mark_running("pick"), Ok(()))
  assert_eq(runtime.fail("pick", true, "station busy"), Ok(()))
  assert_eq(
    runtime.status("pick"),
    Some(@moonfleetlink.ActionStatus::Retriable),
  )
  let execution = runtime.execution("pick").unwrap()
  assert_eq(execution.result_code, Some("RETRIABLE"))
  assert_eq(execution.result_description, Some("station busy"))
  assert_eq(runtime.retry("pick"), Ok(()))
  assert_eq(
    runtime.status("pick"),
    Some(@moonfleetlink.ActionStatus::Initializing),
  )
  assert_eq(runtime.mark_running("pick"), Ok(()))
  assert_eq(runtime.fail("pick", true, "still busy"), Ok(()))
  assert_eq(runtime.skip_retry("pick"), Ok(()))
  assert_eq(runtime.status("pick"), Some(@moonfleetlink.ActionStatus::Failed))
}

///|
test "non-retriable actions fail directly and cancellation marks unfinished work failed" {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit(
      runtime_action("hard", @moonfleetlink.BlockingType::Hard, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("pause", @moonfleetlink.BlockingType::NoBlocking, false),
    ),
  )
  ignore(
    runtime.admit(
      runtime_action("done", @moonfleetlink.BlockingType::NoBlocking, false),
    ),
  )
  assert_eq(runtime.mark_running("hard"), Ok(()))
  assert_eq(runtime.fail("hard", true, "not available"), Ok(()))
  assert_eq(runtime.status("hard"), Some(@moonfleetlink.ActionStatus::Failed))
  assert_eq(runtime.begin("pause"), Ok(()))
  assert_eq(runtime.mark_running("pause"), Ok(()))
  assert_eq(
    runtime.finish("done"),
    Err(
      @moonfleetlink.ActionRuntimeError::InvalidTransition(
        "done",
        @moonfleetlink.ActionStatus::Waiting,
        @moonfleetlink.ActionStatus::Finished,
      ),
    ),
  )
  let canceled = runtime.cancel_all()
  assert_eq(canceled, ["pause", "done"])
  assert_eq(runtime.status("pause"), Some(@moonfleetlink.ActionStatus::Failed))
  assert_eq(runtime.status("done"), Some(@moonfleetlink.ActionStatus::Failed))
}
