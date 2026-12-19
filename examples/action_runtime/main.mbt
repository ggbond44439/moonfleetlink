///|
fn action(
  id : String,
  blocking : @moonfleetlink.BlockingType,
) -> @moonfleetlink.VdaAction {
  {
    action_type: "demoAction",
    action_id: id,
    action_descriptor: None,
    blocking_type: blocking,
    action_parameters: [],
    retriable: true,
  }
}

///|
fn status_name(value : @moonfleetlink.ActionStatus) -> String {
  match value {
    @moonfleetlink.ActionStatus::Waiting => "WAITING"
    @moonfleetlink.ActionStatus::Initializing => "INITIALIZING"
    @moonfleetlink.ActionStatus::Running => "RUNNING"
    @moonfleetlink.ActionStatus::Paused => "PAUSED"
    @moonfleetlink.ActionStatus::Finished => "FINISHED"
    @moonfleetlink.ActionStatus::Failed => "FAILED"
    @moonfleetlink.ActionStatus::Retriable => "RETRIABLE"
  }
}

///|
fn main {
  let runtime = @moonfleetlink.ActionRuntime::new(8).unwrap()
  ignore(
    runtime.admit_order_action(
      action("pick-1", @moonfleetlink.BlockingType::Hard),
      false,
      "demo-order",
    ),
  )
  ignore(
    runtime.admit(
      action("pause-signal", @moonfleetlink.BlockingType::NoBlocking),
    ),
  )
  println("initial_ready=\{runtime.ready_actions().join(",")}")
  ignore(runtime.begin("pause-signal"))
  let hard_blocked_by_none = match runtime.begin("pick-1") {
    Ok(_) => false
    Err(_) => true
  }
  ignore(runtime.finish("pause-signal"))
  ignore(runtime.release("pick-1"))
  println(
    "released_ready=\{runtime.ready_actions().join(",")} hard_blocked_by_none=\{hard_blocked_by_none}",
  )
  ignore(runtime.begin("pick-1"))
  ignore(runtime.mark_running("pick-1"))
  ignore(runtime.fail("pick-1", true, "station busy"))
  println("failed_status=\{status_name(runtime.status("pick-1").unwrap())}")
  ignore(runtime.retry("pick-1"))
  ignore(runtime.mark_running("pick-1"))
  let driving_blocked = match runtime.set_driving(true) {
    Ok(_) => false
    Err(_) => true
  }
  ignore(runtime.finish("pick-1"))
  println(
    "finished_status=\{status_name(runtime.status("pick-1").unwrap())} driving_blocked=\{driving_blocked} tracked=\{runtime.tracked_count()}",
  )
}
