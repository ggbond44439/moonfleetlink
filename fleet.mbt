///|
#derive(Eq, @debug.Debug)
pub(all) enum FleetMonitorError {
  InvalidStaleThreshold(Int64)
  InvalidBatteryThreshold(Double)
  InvalidTimestamp(String)
  StateValidation(VdaError)
  StateOutOfOrder(String, String, String)
  StateHeaderNotIncreasing(String, UInt32, UInt32)
  ConnectionOutOfOrder(String, String, String)
  ConnectionHeaderNotIncreasing(String, UInt32, UInt32)
}

///|
pub fn FleetMonitorError::message(self : FleetMonitorError) -> String {
  match self {
    InvalidStaleThreshold(value) =>
      "stale threshold must be positive, got \{value} ms"
    InvalidBatteryThreshold(value) =>
      "low-battery threshold must be within [0, 100], got \{value}"
    InvalidTimestamp(value) => "invalid VDA timestamp '\{value}'"
    StateValidation(error) => error.message()
    StateOutOfOrder(robot, previous, incoming) =>
      "state for '\{robot}' moved backwards from \{previous} to \{incoming}"
    StateHeaderNotIncreasing(robot, previous, incoming) =>
      "state headerId for '\{robot}' did not increase after \{previous}, got \{incoming}"
    ConnectionOutOfOrder(robot, previous, incoming) =>
      "connection for '\{robot}' moved backwards from \{previous} to \{incoming}"
    ConnectionHeaderNotIncreasing(robot, previous, incoming) =>
      "connection headerId for '\{robot}' did not increase after \{previous}, got \{incoming}"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FleetRobotShadow {
  identity : RobotIdentity
  mut state : RobotStateMessage?
  mut connection : ConnectionStateMessage?
  mut state_updates : UInt32
  mut connection_updates : UInt32
}

///|
pub fn FleetRobotShadow::key(self : FleetRobotShadow) -> String {
  "\{self.identity.manufacturer}/\{self.identity.serial_number}"
}

///|
pub fn FleetRobotShadow::state_timestamp(self : FleetRobotShadow) -> String? {
  match self.state {
    Some(message) => Some(message.header.timestamp)
    None => None
  }
}

///|
pub fn FleetRobotShadow::connection_timestamp(
  self : FleetRobotShadow,
) -> String? {
  match self.connection {
    Some(message) => Some(message.header.timestamp)
    None => None
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum FleetHealth {
  Unknown
  Offline
  Hibernating
  Stale
  EmergencyStop
  SafetyStop
  Error
  Charging
  Busy
  Idle
}

///|
pub fn FleetHealth::name(self : FleetHealth) -> String {
  match self {
    Unknown => "UNKNOWN"
    Offline => "OFFLINE"
    Hibernating => "HIBERNATING"
    Stale => "STALE"
    EmergencyStop => "EMERGENCY_STOP"
    SafetyStop => "SAFETY_STOP"
    Error => "ERROR"
    Charging => "CHARGING"
    Busy => "BUSY"
    Idle => "IDLE"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FleetRobotSummary {
  robot_id : String
  identity : RobotIdentity
  connection : VdaConnectionState?
  connection_online : Bool
  state_stale : Bool
  connection_stale : Bool
  order_id : String?
  active_order : Bool
  operating_mode : OperatingMode?
  accepts_orders : Bool
  driving : Bool
  paused : Bool
  state_of_charge : Double?
  charging : Bool
  battery_health : UInt32?
  active_actions : Int32
  failed_actions : Int32
  error_count : Int32
  worst_error : ErrorLevel?
  emergency_stop : Bool
  field_violation : Bool
  state_updates : UInt32
  connection_updates : UInt32
  last_state_timestamp : String?
  last_connection_timestamp : String?
  health : FleetHealth
}

///|
pub fn FleetRobotSummary::to_json(self : FleetRobotSummary) -> Json {
  let fields : Map[String, Json] = {
    "robotId": Json::string(self.robot_id),
    "connectionOnline": Json::boolean(self.connection_online),
    "stateStale": Json::boolean(self.state_stale),
    "connectionStale": Json::boolean(self.connection_stale),
    "activeOrder": Json::boolean(self.active_order),
    "acceptsOrders": Json::boolean(self.accepts_orders),
    "driving": Json::boolean(self.driving),
    "paused": Json::boolean(self.paused),
    "charging": Json::boolean(self.charging),
    "activeActions": @json.to_json(self.active_actions),
    "failedActions": @json.to_json(self.failed_actions),
    "errorCount": @json.to_json(self.error_count),
    "emergencyStop": Json::boolean(self.emergency_stop),
    "fieldViolation": Json::boolean(self.field_violation),
    "stateUpdates": @json.to_json(self.state_updates),
    "connectionUpdates": @json.to_json(self.connection_updates),
    "health": Json::string(self.health.name()),
  }
  match self.connection {
    Some(value) =>
      fields.set("connectionState", Json::string(connection_state_name(value)))
    None => ()
  }
  match self.order_id {
    Some(value) => fields.set("orderId", Json::string(value))
    None => ()
  }
  match self.operating_mode {
    Some(value) => fields.set("operatingMode", Json::string(value.name()))
    None => ()
  }
  match self.state_of_charge {
    Some(value) => fields.set("stateOfCharge", number_json(value))
    None => ()
  }
  match self.battery_health {
    Some(value) => fields.set("batteryHealth", @json.to_json(value))
    None => ()
  }
  match self.worst_error {
    Some(value) =>
      fields.set("worstError", Json::string(error_level_name(value)))
    None => ()
  }
  match self.last_state_timestamp {
    Some(value) => fields.set("lastStateTimestamp", Json::string(value))
    None => ()
  }
  match self.last_connection_timestamp {
    Some(value) => fields.set("lastConnectionTimestamp", Json::string(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FleetAggregateReport {
  generated_at : String
  total_robots : Int32
  online_robots : Int32
  offline_robots : Int32
  hibernating_robots : Int32
  stale_robots : Int32
  busy_robots : Int32
  idle_robots : Int32
  active_orders : Int32
  driving_robots : Int32
  charging_robots : Int32
  robots_with_errors : Int32
  critical_robots : Int32
  emergency_stop_robots : Int32
  low_battery_robots : Int32
  active_actions : Int32
  failed_actions : Int32
  average_state_of_charge : Double?
  minimum_state_of_charge : Double?
  robots : Array[FleetRobotSummary]
}

///|
pub fn FleetAggregateReport::to_json(self : FleetAggregateReport) -> Json {
  let fields : Map[String, Json] = {
    "generatedAt": Json::string(self.generated_at),
    "totalRobots": @json.to_json(self.total_robots),
    "onlineRobots": @json.to_json(self.online_robots),
    "offlineRobots": @json.to_json(self.offline_robots),
    "hibernatingRobots": @json.to_json(self.hibernating_robots),
    "staleRobots": @json.to_json(self.stale_robots),
    "busyRobots": @json.to_json(self.busy_robots),
    "idleRobots": @json.to_json(self.idle_robots),
    "activeOrders": @json.to_json(self.active_orders),
    "drivingRobots": @json.to_json(self.driving_robots),
    "chargingRobots": @json.to_json(self.charging_robots),
    "robotsWithErrors": @json.to_json(self.robots_with_errors),
    "criticalRobots": @json.to_json(self.critical_robots),
    "emergencyStopRobots": @json.to_json(self.emergency_stop_robots),
    "lowBatteryRobots": @json.to_json(self.low_battery_robots),
    "activeActions": @json.to_json(self.active_actions),
    "failedActions": @json.to_json(self.failed_actions),
    "robots": Json::array(self.robots.map(fn(item) { item.to_json() })),
  }
  match self.average_state_of_charge {
    Some(value) => fields.set("averageStateOfCharge", number_json(value))
    None => ()
  }
  match self.minimum_state_of_charge {
    Some(value) => fields.set("minimumStateOfCharge", number_json(value))
    None => ()
  }
  Json::object(fields)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FleetMonitor {
  stale_after_ms : Int64?
  low_battery_percent : Double
  mut robots : Map[String, FleetRobotShadow]
  mut order : Array[String]
}

///|
pub fn FleetMonitor::new(
  stale_after_ms~ : Int64? = None,
  low_battery_percent~ : Double = 20.0,
) -> Result[FleetMonitor, FleetMonitorError] {
  match stale_after_ms {
    Some(value) if value <= 0L => return Err(InvalidStaleThreshold(value))
    _ => ()
  }
  if low_battery_percent < 0.0 || low_battery_percent > 100.0 {
    return Err(InvalidBatteryThreshold(low_battery_percent))
  }
  Ok({ stale_after_ms, low_battery_percent, robots: Map([]), order: [], })
}

///|
fn fleet_key(identity : RobotIdentity) -> String {
  "\{identity.manufacturer}/\{identity.serial_number}"
}

///|
fn FleetMonitor::shadow_for(
  self : FleetMonitor,
  identity : RobotIdentity,
) -> FleetRobotShadow {
  let key = fleet_key(identity)
  match self.robots.get(key) {
    Some(shadow) => shadow
    None => {
      let shadow : FleetRobotShadow = {
        identity,
        state: None,
        connection: None,
        state_updates: 0U,
        connection_updates: 0U,
      }
      self.robots.set(key, shadow)
      self.order.push(key)
      shadow
    }
  }
}

///|
pub fn FleetMonitor::update_state(
  self : FleetMonitor,
  message : RobotStateMessage,
) -> Result[FleetRobotShadow, FleetMonitorError] {
  match message.validate() {
    Ok(_) => ()
    Err(error) => return Err(StateValidation(error))
  }
  let key = fleet_key(message.header.identity)
  let shadow = self.shadow_for(message.header.identity)
  match shadow.state {
    Some(previous) => {
      if message.header.timestamp < previous.header.timestamp {
        return Err(
          StateOutOfOrder(
            key,
            previous.header.timestamp,
            message.header.timestamp,
          ),
        )
      }
      if message.header.timestamp == previous.header.timestamp &&
        message.header.header_id <= previous.header.header_id {
        return Err(
          StateHeaderNotIncreasing(
            key,
            previous.header.header_id,
            message.header.header_id,
          ),
        )
      }
    }
    None => ()
  }
  shadow.state = Some(message)
  shadow.state_updates = shadow.state_updates + 1U
  Ok(shadow)
}

///|
pub fn FleetMonitor::update_connection(
  self : FleetMonitor,
  message : ConnectionStateMessage,
) -> Result[FleetRobotShadow, FleetMonitorError] {
  match validate_vda_timestamp(message.header.timestamp) {
    Ok(_) => ()
    Err(_) => return Err(InvalidTimestamp(message.header.timestamp))
  }
  let key = fleet_key(message.header.identity)
  let shadow = self.shadow_for(message.header.identity)
  match shadow.connection {
    Some(previous) => {
      if message.header.timestamp < previous.header.timestamp {
        return Err(
          ConnectionOutOfOrder(
            key,
            previous.header.timestamp,
            message.header.timestamp,
          ),
        )
      }
      if message.header.timestamp == previous.header.timestamp &&
        message.header.header_id <= previous.header.header_id {
        return Err(
          ConnectionHeaderNotIncreasing(
            key,
            previous.header.header_id,
            message.header.header_id,
          ),
        )
      }
    }
    None => ()
  }
  shadow.connection = Some(message)
  shadow.connection_updates = shadow.connection_updates + 1U
  Ok(shadow)
}

///|
pub fn FleetMonitor::shadow(
  self : FleetMonitor,
  identity : RobotIdentity,
) -> FleetRobotShadow? {
  self.robots.get(fleet_key(identity))
}

///|
pub fn FleetMonitor::remove(
  self : FleetMonitor,
  identity : RobotIdentity,
) -> Bool {
  let key = fleet_key(identity)
  if !self.robots.contains(key) {
    return false
  }
  self.robots.remove(key)
  let remaining = []
  for item in self.order {
    if item != key {
      remaining.push(item)
    }
  }
  self.order.clear()
  for item in remaining {
    self.order.push(item)
  }
  true
}

///|
pub fn FleetMonitor::robot_count(self : FleetMonitor) -> Int32 {
  self.robots.length()
}

///|
fn error_severity(level : ErrorLevel) -> Int32 {
  match level {
    Warning => 1
    Urgent => 2
    Critical => 3
    Fatal => 4
  }
}

///|
fn is_stale_age(age_ms : Int64, threshold : Int64?) -> Bool {
  match threshold {
    Some(limit) => age_ms > limit
    None => false
  }
}

///|
fn timestamp_age(
  now_ms : Int64,
  timestamp : String,
) -> Result[Int64, FleetMonitorError] {
  match vda_timestamp_to_unix_ms(timestamp) {
    Ok(value) => {
      let age = now_ms - value
      if age < 0L {
        Ok(0L)
      } else {
        Ok(age)
      }
    }
    Err(_) => Err(InvalidTimestamp(timestamp))
  }
}

///|
pub fn FleetMonitor::report(
  self : FleetMonitor,
  now_timestamp : String,
) -> Result[FleetAggregateReport, FleetMonitorError] {
  let now_ms = match vda_timestamp_to_unix_ms(now_timestamp) {
    Ok(value) => value
    Err(_) => return Err(InvalidTimestamp(now_timestamp))
  }
  let summaries = []
  let mut online_robots = 0
  let mut offline_robots = 0
  let mut hibernating_robots = 0
  let mut stale_robots = 0
  let mut busy_robots = 0
  let mut idle_robots = 0
  let mut active_orders = 0
  let mut driving_robots = 0
  let mut charging_robots = 0
  let mut robots_with_errors = 0
  let mut critical_robots = 0
  let mut emergency_stop_robots = 0
  let mut low_battery_robots = 0
  let mut active_actions = 0
  let mut failed_actions = 0
  let mut charge_sum = 0.0
  let mut charge_count = 0
  let mut minimum_charge : Double? = None
  for key in self.order {
    match self.robots.get(key) {
      None => ()
      Some(shadow) => {
        let mut connection_online = false
        let mut is_offline = false
        let mut is_hibernating = false
        let mut connection_stale = false
        match shadow.connection {
          Some(connection) => {
            let age = match timestamp_age(now_ms, connection.header.timestamp) {
              Ok(value) => value
              Err(error) => return Err(error)
            }
            connection_stale = is_stale_age(age, self.stale_after_ms)
            connection_online = connection.state == VdaConnectionState::Online &&
              !connection_stale
            is_offline = connection.state == VdaConnectionState::Offline ||
              connection.state == VdaConnectionState::ConnectionBroken
            is_hibernating = connection.state == VdaConnectionState::Hibernating
          }
          None => ()
        }
        let mut state_stale = false
        let mut order_id : String? = None
        let mut active_order = false
        let mut operating_mode : OperatingMode? = None
        let mut accepts_orders = false
        let mut driving = false
        let mut paused = false
        let mut state_of_charge : Double? = None
        let mut charging = false
        let mut battery_health : UInt32? = None
        let mut active_action_count = 0
        let mut failed_action_count = 0
        let mut error_count = 0
        let mut worst_error : ErrorLevel? = None
        let mut emergency_stop = false
        let mut field_violation = false
        let mut last_state_timestamp : String? = None
        match shadow.state {
          Some(state) => {
            let age = match timestamp_age(now_ms, state.header.timestamp) {
              Ok(value) => value
              Err(error) => return Err(error)
            }
            state_stale = is_stale_age(age, self.stale_after_ms)
            last_state_timestamp = Some(state.header.timestamp)
            if !state.order_id.is_empty() {
              order_id = Some(state.order_id)
              active_order = true
            }
            operating_mode = OperatingMode::parse(state.operating_mode)
            accepts_orders = match operating_mode {
              Some(mode) => mode.accepts_orders()
              None => false
            }
            driving = state.driving
            paused = state.paused
            state_of_charge = Some(state.power_supply.state_of_charge)
            charging = state.power_supply.charging
            battery_health = state.power_supply.battery_health
            emergency_stop = state.safety_state.active_emergency_stop !=
              EmergencyStop::NoStop
            field_violation = state.safety_state.field_violation
            error_count = state.errors.length()
            for error in state.errors {
              match worst_error {
                None => worst_error = Some(error.level)
                Some(current) =>
                  if error_severity(error.level) > error_severity(current) {
                    worst_error = Some(error.level)
                  }
              }
            }
            for action in state.action_states {
              if action.status == ActionStatus::Failed {
                failed_action_count = failed_action_count + 1
              } else if !action.status.is_terminal() {
                active_action_count = active_action_count + 1
              }
            }
            for action in state.instant_action_states {
              if action.status == ActionStatus::Failed {
                failed_action_count = failed_action_count + 1
              } else if !action.status.is_terminal() {
                active_action_count = active_action_count + 1
              }
            }
          }
          None => ()
        }
        let any_stale = state_stale || connection_stale
        let health = if shadow.state is None && shadow.connection is None {
          FleetHealth::Unknown
        } else if is_offline {
          FleetHealth::Offline
        } else if is_hibernating {
          FleetHealth::Hibernating
        } else if any_stale {
          FleetHealth::Stale
        } else if emergency_stop {
          FleetHealth::EmergencyStop
        } else if field_violation {
          FleetHealth::SafetyStop
        } else if error_count > 0 {
          FleetHealth::Error
        } else if charging {
          FleetHealth::Charging
        } else if driving || active_order || active_action_count > 0 {
          FleetHealth::Busy
        } else if shadow.state is Some(_) {
          FleetHealth::Idle
        } else {
          FleetHealth::Unknown
        }
        let summary : FleetRobotSummary = {
          robot_id: key,
          identity: shadow.identity,
          connection: match shadow.connection {
            Some(value) => Some(value.state)
            None => None
          },
          connection_online,
          state_stale,
          connection_stale,
          order_id,
          active_order,
          operating_mode,
          accepts_orders,
          driving,
          paused,
          state_of_charge,
          charging,
          battery_health,
          active_actions: active_action_count,
          failed_actions: failed_action_count,
          error_count,
          worst_error,
          emergency_stop,
          field_violation,
          state_updates: shadow.state_updates,
          connection_updates: shadow.connection_updates,
          last_state_timestamp,
          last_connection_timestamp: match shadow.connection {
            Some(value) => Some(value.header.timestamp)
            None => None
          },
          health,
        }
        summaries.push(summary)
        if connection_online {
          online_robots = online_robots + 1
        }
        if is_offline {
          offline_robots = offline_robots + 1
        }
        if is_hibernating {
          hibernating_robots = hibernating_robots + 1
        }
        if any_stale {
          stale_robots = stale_robots + 1
        }
        if driving || active_order || active_action_count > 0 {
          busy_robots = busy_robots + 1
        }
        if health == FleetHealth::Idle {
          idle_robots = idle_robots + 1
        }
        if active_order {
          active_orders = active_orders + 1
        }
        if driving {
          driving_robots = driving_robots + 1
        }
        if charging {
          charging_robots = charging_robots + 1
        }
        if error_count > 0 {
          robots_with_errors = robots_with_errors + 1
        }
        match worst_error {
          Some(level) if error_severity(level) >= error_severity(Critical) =>
            critical_robots = critical_robots + 1
          _ => ()
        }
        if emergency_stop {
          emergency_stop_robots = emergency_stop_robots + 1
        }
        if state_of_charge is Some(charge) {
          charge_sum = charge_sum + charge
          charge_count = charge_count + 1
          match minimum_charge {
            None => minimum_charge = Some(charge)
            Some(current) =>
              if charge < current {
                minimum_charge = Some(charge)
              }
          }
          if charge < self.low_battery_percent && !charging {
            low_battery_robots = low_battery_robots + 1
          }
        }
        active_actions = active_actions + active_action_count
        failed_actions = failed_actions + failed_action_count
      }
    }
  }
  let average_charge = if charge_count > 0 {
    Some(charge_sum / charge_count.to_double())
  } else {
    None
  }
  Ok({
    generated_at: now_timestamp,
    total_robots: self.robots.length(),
    online_robots,
    offline_robots,
    hibernating_robots,
    stale_robots,
    busy_robots,
    idle_robots,
    active_orders,
    driving_robots,
    charging_robots,
    robots_with_errors,
    critical_robots,
    emergency_stop_robots,
    low_battery_robots,
    active_actions,
    failed_actions,
    average_state_of_charge: average_charge,
    minimum_state_of_charge: minimum_charge,
    robots: summaries,
  })
}
