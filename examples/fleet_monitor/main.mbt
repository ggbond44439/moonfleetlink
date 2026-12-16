///|
fn monitor_state(
  serial : String,
  header_id : Int32,
  order_id : String,
  driving : Bool,
  charge : Int32,
  charging : Bool,
) -> @moonfleetlink.RobotStateMessage raise {
  let driving_text = if driving { "true" } else { "false" }
  let charging_text = if charging { "true" } else { "false" }
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"2026-12-16T14:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"orderId\":\"\{order_id}\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":\{driving_text},\"paused\":false,\"newBaseRequest\":false,\"actionStates\":[],\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":\{charge},\"charging\":\{charging_text}},\"operatingMode\":\"AUTOMATIC\",\"errors\":[],\"safetyState\":{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}}"
  let parsed = @json.parse(text, max_nesting_depth=128) catch {
    _ => fail("embedded fleet monitor JSON is invalid")
  }
  @moonfleetlink.RobotStateMessage::from_json(parsed).unwrap()
}

///|
fn monitor_connection(
  serial : String,
  header_id : Int32,
  state : String,
) -> @moonfleetlink.ConnectionStateMessage raise {
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"2026-12-16T14:00:01.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"connectionState\":\"\{state}\"}"
  let parsed = @json.parse(text, max_nesting_depth=64) catch {
    _ => fail("embedded fleet connection JSON is invalid")
  }
  @moonfleetlink.ConnectionStateMessage::from_json(parsed).unwrap()
}

///|
fn main raise {
  let monitor = @moonfleetlink.FleetMonitor::new(
    stale_after_ms=Some(10_000L),
    low_battery_percent=20.0,
  ).unwrap()
  ignore(
    monitor
    .update_state(monitor_state("0001", 10, "order-1", true, 18, false))
    .unwrap(),
  )
  ignore(
    monitor.update_connection(monitor_connection("0001", 1, "ONLINE")).unwrap(),
  )
  ignore(
    monitor
    .update_state(monitor_state("0002", 10, "", false, 88, true))
    .unwrap(),
  )
  ignore(
    monitor.update_connection(monitor_connection("0002", 1, "ONLINE")).unwrap(),
  )
  let report = monitor.report("2026-12-16T14:00:02.000Z").unwrap()
  println(
    "robots=\{report.total_robots} online=\{report.online_robots} busy=\{report.busy_robots} charging=\{report.charging_robots} low_battery=\{report.low_battery_robots} average_soc=\{report.average_state_of_charge.unwrap()}",
  )
}
