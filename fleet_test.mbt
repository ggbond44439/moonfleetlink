///|
fn fleet_bool(value : Bool) -> String {
  if value {
    "true"
  } else {
    "false"
  }
}

///|
fn fleet_state(
  serial : String,
  header_id : Int32,
  timestamp : String,
  order_id : String,
  driving : Bool,
  charge : Int32,
  charging : Bool,
  actions : String,
  errors : String,
  safety : String,
) -> String {
  "{\"headerId\":\{header_id},\"timestamp\":\"\{timestamp}\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"orderId\":\"\{order_id}\",\"orderUpdateId\":0,\"lastNodeId\":\"n0\",\"lastNodeSequenceId\":0,\"nodeStates\":[],\"edgeStates\":[],\"driving\":\{fleet_bool(driving)},\"paused\":false,\"newBaseRequest\":false,\"actionStates\":\{actions},\"instantActionStates\":[],\"powerSupply\":{\"stateOfCharge\":\{charge},\"charging\":\{fleet_bool(charging)}},\"operatingMode\":\"AUTOMATIC\",\"errors\":\{errors},\"safetyState\":\{safety}}"
}

///|
fn fleet_state_message(
  serial : String,
  header_id : Int32,
  timestamp : String,
  order_id : String,
  driving : Bool,
  charge : Int32,
  charging : Bool,
  actions : String,
  errors : String,
  safety : String,
) -> @moonfleetlink.RobotStateMessage raise {
  let text = fleet_state(
    serial, header_id, timestamp, order_id, driving, charge, charging, actions, errors,
    safety,
  )
  let json = @json.parse(text, max_nesting_depth=128) catch {
    _ => fail("fleet state JSON is invalid")
  }
  @moonfleetlink.RobotStateMessage::from_json(json).unwrap()
}

///|
fn fleet_connection(
  serial : String,
  header_id : Int32,
  timestamp : String,
  state : String,
) -> @moonfleetlink.ConnectionStateMessage raise {
  let text = "{\"headerId\":\{header_id},\"timestamp\":\"\{timestamp}\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"\{serial}\",\"connectionState\":\"\{state}\"}"
  let json = @json.parse(text, max_nesting_depth=64) catch {
    _ => fail("fleet connection JSON is invalid")
  }
  @moonfleetlink.ConnectionStateMessage::from_json(json).unwrap()
}

///|
fn fleet_identity(serial : String) -> @moonfleetlink.RobotIdentity {
  @moonfleetlink.RobotIdentity::new("KIT", serial).unwrap()
}

///|
test "VDA timestamps convert to deterministic Unix milliseconds" {
  assert_eq(
    @moonfleetlink.vda_timestamp_to_unix_ms("1970-01-01T00:00:00.000Z"),
    Ok(0L),
  )
  assert_eq(
    @moonfleetlink.vda_timestamp_to_unix_ms("1970-01-01T00:00:01.250Z"),
    Ok(1_250L),
  )
  assert_eq(
    @moonfleetlink.vda_timestamp_to_unix_ms("1969-12-31T23:59:59.999Z"),
    Ok(-1L),
  )
  let day_start = @moonfleetlink.vda_timestamp_to_unix_ms(
    "2026-12-16T00:00:00.000Z",
  ).unwrap()
  let next_day = @moonfleetlink.vda_timestamp_to_unix_ms(
    "2026-12-17T00:00:00.000Z",
  ).unwrap()
  assert_eq(next_day - day_start, 86_400_000L)
}

///|
test "fleet monitor aggregates online orders actions battery and errors" {
  let monitor = @moonfleetlink.FleetMonitor::new(
    stale_after_ms=Some(5_000L),
    low_battery_percent=25.0,
  ).unwrap()
  ignore(
    monitor
    .update_state(
      fleet_state_message(
        "0001", 10, "2026-12-16T13:00:00.000Z", "order-1", true, 15, false, "[{\"actionId\":\"a1\",\"actionStatus\":\"RUNNING\"},{\"actionId\":\"a2\",\"actionStatus\":\"FAILED\"}]",
        "[{\"errorType\":\"TRAFFIC\",\"errorLevel\":\"WARNING\"}]", "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}",
      ),
    )
    .unwrap(),
  )
  ignore(
    monitor
    .update_connection(
      fleet_connection("0001", 1, "2026-12-16T13:00:01.000Z", "ONLINE"),
    )
    .unwrap(),
  )
  ignore(
    monitor
    .update_state(
      fleet_state_message(
        "0002", 10, "2026-12-16T13:00:00.000Z", "", false, 80, true, "[]", "[]",
        "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}",
      ),
    )
    .unwrap(),
  )
  ignore(
    monitor
    .update_connection(
      fleet_connection("0002", 1, "2026-12-16T13:00:01.000Z", "OFFLINE"),
    )
    .unwrap(),
  )
  let report = monitor.report("2026-12-16T13:00:02.000Z").unwrap()
  assert_eq(report.total_robots, 2)
  assert_eq(report.online_robots, 1)
  assert_eq(report.offline_robots, 1)
  assert_eq(report.busy_robots, 1)
  assert_eq(report.active_orders, 1)
  assert_eq(report.driving_robots, 1)
  assert_eq(report.charging_robots, 1)
  assert_eq(report.robots_with_errors, 1)
  assert_eq(report.low_battery_robots, 1)
  assert_eq(report.active_actions, 1)
  assert_eq(report.failed_actions, 1)
  assert_eq(report.average_state_of_charge, Some(47.5))
  assert_eq(report.minimum_state_of_charge, Some(15.0))
  assert_eq(report.robots[0].health, @moonfleetlink.FleetHealth::Error)
  assert_eq(report.robots[1].health, @moonfleetlink.FleetHealth::Offline)
}

///|
test "fleet monitor rejects stale-order and duplicate-header updates" {
  let monitor = @moonfleetlink.FleetMonitor::new().unwrap()
  let safety = "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}"
  ignore(
    monitor
    .update_state(
      fleet_state_message(
        "0001", 20, "2026-12-16T13:00:02.000Z", "", false, 50, false, "[]", "[]",
        safety,
      ),
    )
    .unwrap(),
  )
  assert_eq(
    monitor.update_state(
      fleet_state_message(
        "0001", 21, "2026-12-16T13:00:01.000Z", "", false, 50, false, "[]", "[]",
        safety,
      ),
    ),
    Err(
      @moonfleetlink.FleetMonitorError::StateOutOfOrder(
        "KIT/0001", "2026-12-16T13:00:02.000Z", "2026-12-16T13:00:01.000Z",
      ),
    ),
  )
  assert_eq(
    monitor.update_state(
      fleet_state_message(
        "0001", 20, "2026-12-16T13:00:02.000Z", "", false, 50, false, "[]", "[]",
        safety,
      ),
    ),
    Err(
      @moonfleetlink.FleetMonitorError::StateHeaderNotIncreasing(
        "KIT/0001", 20U, 20U,
      ),
    ),
  )
  ignore(
    monitor
    .update_connection(
      fleet_connection("0001", 1, "2026-12-16T13:00:02.000Z", "ONLINE"),
    )
    .unwrap(),
  )
  assert_eq(
    monitor.update_connection(
      fleet_connection("0001", 1, "2026-12-16T13:00:02.000Z", "OFFLINE"),
    ),
    Err(
      @moonfleetlink.FleetMonitorError::ConnectionHeaderNotIncreasing(
        "KIT/0001", 1U, 1U,
      ),
    ),
  )
}

///|
test "fleet monitor marks old telemetry stale and takes it offline" {
  let monitor = @moonfleetlink.FleetMonitor::new(stale_after_ms=Some(5_000L)).unwrap()
  ignore(
    monitor
    .update_state(
      fleet_state_message(
        "0001", 1, "2026-12-16T13:00:00.000Z", "", false, 50, false, "[]", "[]",
        "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}",
      ),
    )
    .unwrap(),
  )
  ignore(
    monitor
    .update_connection(
      fleet_connection("0001", 1, "2026-12-16T13:00:00.000Z", "ONLINE"),
    )
    .unwrap(),
  )
  let report = monitor.report("2026-12-16T13:00:06.000Z").unwrap()
  assert_eq(report.stale_robots, 1)
  assert_eq(report.online_robots, 0)
  assert_eq(report.robots[0].state_stale, true)
  assert_eq(report.robots[0].connection_stale, true)
  assert_eq(report.robots[0].health, @moonfleetlink.FleetHealth::Stale)
}

///|
test "fleet health prioritizes safety error charging busy and idle states" {
  let monitor = @moonfleetlink.FleetMonitor::new().unwrap()
  let none = "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}"
  let records = [
    (
      "0001", false, false, "[]", "[]", "{\"activeEmergencyStop\":\"REMOTE\",\"fieldViolation\":false}",
      60,
    ),
    (
      "0002", false, false, "[]", "[{\"errorType\":\"MOTOR\",\"errorLevel\":\"CRITICAL\"}]",
      none, 60,
    ),
    ("0003", false, true, "[]", "[]", none, 60),
    ("0004", true, false, "[]", "[]", none, 60),
    ("0005", false, false, "[]", "[]", none, 60),
  ]
  for index in 0..<records.length() {
    let record = records[index]
    ignore(
      monitor
      .update_state(
        fleet_state_message(
          record.0,
          index + 1,
          "2026-12-16T13:00:00.000Z",
          "",
          record.1,
          record.6,
          record.2,
          record.3,
          record.4,
          record.5,
        ),
      )
      .unwrap(),
    )
  }
  let report = monitor.report("2026-12-16T13:00:01.000Z").unwrap()
  assert_eq(report.robots[0].health, @moonfleetlink.FleetHealth::EmergencyStop)
  assert_eq(report.robots[0].emergency_stop, true)
  assert_eq(report.robots[1].health, @moonfleetlink.FleetHealth::Error)
  assert_eq(report.critical_robots, 1)
  assert_eq(report.robots[2].health, @moonfleetlink.FleetHealth::Charging)
  assert_eq(report.robots[3].health, @moonfleetlink.FleetHealth::Busy)
  assert_eq(report.robots[4].health, @moonfleetlink.FleetHealth::Idle)
  assert_eq(report.emergency_stop_robots, 1)
  assert_eq(report.idle_robots, 1)
}

///|
test "fleet monitor exposes deterministic JSON and supports removal" {
  let monitor = @moonfleetlink.FleetMonitor::new().unwrap()
  ignore(
    monitor
    .update_state(
      fleet_state_message(
        "0001", 1, "2026-12-16T13:00:00.000Z", "order-9", false, 72, false, "[]",
        "[]", "{\"activeEmergencyStop\":\"NONE\",\"fieldViolation\":false}",
      ),
    )
    .unwrap(),
  )
  let report = monitor.report("2026-12-16T13:00:01.000Z").unwrap()
  let fields = match report.to_json() {
    Json::Object(fields) => fields
    _ => fail("fleet report must serialize as an object")
  }
  assert_eq(fields.get("busyRobots"), Some(@json.to_json(1)))
  assert_eq(fields.get("totalRobots"), Some(@json.to_json(1)))
  let robot_fields = match report.robots[0].to_json() {
    Json::Object(fields) => fields
    _ => fail("robot summary must serialize as an object")
  }
  assert_eq(robot_fields.get("robotId"), Some(Json::string("KIT/0001")))
  assert_eq(robot_fields.get("health"), Some(Json::string("BUSY")))
  assert_eq(monitor.remove(fleet_identity("0001")), true)
  assert_eq(monitor.remove(fleet_identity("0001")), false)
  assert_eq(monitor.robot_count(), 0)
}

///|
test "fleet monitor validates configuration and report timestamps" {
  assert_eq(
    @moonfleetlink.FleetMonitor::new(stale_after_ms=Some(0L)),
    Err(@moonfleetlink.FleetMonitorError::InvalidStaleThreshold(0L)),
  )
  assert_eq(
    @moonfleetlink.FleetMonitor::new(low_battery_percent=101.0),
    Err(@moonfleetlink.FleetMonitorError::InvalidBatteryThreshold(101.0)),
  )
  let monitor = @moonfleetlink.FleetMonitor::new().unwrap()
  assert_eq(
    monitor.report("not-a-timestamp"),
    Err(@moonfleetlink.FleetMonitorError::InvalidTimestamp("not-a-timestamp")),
  )
}
