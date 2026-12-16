///|
pub(all) struct CliOutput {
  stdout : String
  stderr : String
  exit_code : Int32
}

///|
fn cli_ok(stdout : String) -> CliOutput {
  { stdout, stderr: "", exit_code: 0, }
}

///|
fn cli_error(stderr : String) -> CliOutput {
  { stdout: "", stderr, exit_code: 2, }
}

///|
fn usage() -> String {
  (
    #|moonfleetlink header <message-json>
    #|moonfleetlink topic <interface> <major-version> <manufacturer> <serial> <topic>
    #|moonfleetlink topic-parse <full-topic>
    #|moonfleetlink topics
    #|moonfleetlink order <order-message-json>
    #|moonfleetlink instant <instant-actions-message-json>
    #|moonfleetlink blocking-types
    #|moonfleetlink state <robot-state-json>
    #|moonfleetlink connection <connection-state-json>
    #|moonfleetlink operating-modes
    #|moonfleetlink factsheet <factsheet-json>
    #|moonfleetlink zone <zone-set-json>
    #|moonfleetlink visualization <visualization-json>
    #|moonfleetlink responses <responses-json>
    #|moonfleetlink audit <topic> <message-json>
    #|moonfleetlink canonical <topic> <message-json>
    #|moonfleetlink coverage
    #|moonfleetlink integration <manufacturer> <serial>
  )
}

///|
fn publisher_name(value : TopicPublisher) -> String {
  match value {
    FleetControl => "fleet-control"
    MobileRobot => "mobile-robot"
    BrokerOrMobileRobot => "broker-or-mobile-robot"
  }
}

///|
fn subscriber_name(value : TopicSubscriber) -> String {
  match value {
    FleetControl => "fleet-control"
    MobileRobot => "mobile-robot"
    VisualizationSystem => "visualization-system"
  }
}

///|
fn qos_name(value : QosLevel) -> String {
  match value {
    AtMostOnce => "0"
    AtLeastOnce => "1"
  }
}

///|
fn parse_major_version(value : String) -> Result[UInt32, VdaError] {
  if value.is_empty() {
    return Err(InvalidTopic("major version must be greater than zero"))
  }
  let major = @string.parse_uint(value) catch {
    _ => return Err(InvalidTopic("major version must be an unsigned integer"))
  }
  if major == 0U {
    Err(InvalidTopic("major version must be greater than zero"))
  } else {
    Ok(major)
  }
}

///|
pub fn run_cli(args : Array[String]) -> CliOutput {
  if args.is_empty() || args[0] == "help" || args[0] == "--help" {
    return cli_ok(usage())
  }
  match args[0] {
    "header" =>
      if args.length() != 2 {
        cli_error("header expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=64) catch {
          _ => return cli_error("header input is not valid JSON")
        }
        match ProtocolHeader::from_json(value) {
          Ok(header) =>
            cli_ok(
              "header_id=\{header.header_id} version=\{header.version.to_string()} manufacturer=\{header.identity.manufacturer} serial=\{header.identity.serial_number} timestamp=\{header.timestamp}",
            )
          Err(error) => cli_error(error.message())
        }
      }
    "topic" =>
      if args.length() != 6 {
        cli_error(
          "topic expects <interface> <major-version> <manufacturer> <serial> <topic>",
        )
      } else {
        let major_version = match parse_major_version(args[2]) {
          Ok(value) => value
          Err(error) => return cli_error(error.message())
        }
        let topic = match MessageTopic::parse(args[5]) {
          Some(topic) => topic
          None => return cli_error("unknown topic '\{args[5]}'")
        }
        let identity = match RobotIdentity::new(args[3], args[4]) {
          Ok(identity) => identity
          Err(error) => return cli_error(error.message())
        }
        let route = match
          TopicRoute::new(args[1], major_version, identity, topic) {
          Ok(route) => route
          Err(error) => return cli_error(error.message())
        }
        cli_ok(
          "\{route.to_string()} publisher=\{publisher_name(route.topic.publisher())} subscriber=\{subscriber_name(route.topic.subscriber())} qos=\{qos_name(route.topic.qos())}",
        )
      }
    "topic-parse" =>
      if args.length() != 2 {
        cli_error("topic-parse expects one full MQTT topic")
      } else {
        match TopicRoute::parse(args[1]) {
          Ok(route) =>
            cli_ok(
              "interface=\{route.interface_name} major=v\{route.major_version} manufacturer=\{route.identity.manufacturer} serial=\{route.identity.serial_number} topic=\{route.topic.name()} schema=\{route.topic.schema_name()}",
            )
          Err(error) => cli_error(error.message())
        }
      }
    "topics" =>
      if args.length() != 1 {
        cli_error("topics does not accept arguments")
      } else {
        let topics : Array[MessageTopic] = [
          MessageTopic::Order,
          MessageTopic::InstantActions,
          MessageTopic::State,
          MessageTopic::Visualization,
          MessageTopic::Connection,
          MessageTopic::Factsheet,
          MessageTopic::ZoneSet,
          MessageTopic::Responses,
        ]
        let lines = topics.map(fn(topic) {
          "\{topic.name()} publisher=\{publisher_name(topic.publisher())} subscriber=\{subscriber_name(topic.subscriber())} qos=\{qos_name(topic.qos())} mandatory=\{topic.mandatory()}"
        })
        cli_ok(lines.join("\n"))
      }
    "order" =>
      if args.length() != 2 {
        cli_error("order expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("order input is not valid JSON")
        }
        match VdaOrder::from_json(value) {
          Ok(order) => {
            let base_end = match order.base_end_sequence() {
              Some(value) => value.to_string()
              None => "none"
            }
            cli_ok(
              "order_id=\{order.order_id} update=\{order.order_update_id} nodes=\{order.nodes.length()} edges=\{order.edges.length()} base_end=\{base_end}",
            )
          }
          Err(error) => cli_error(error.message())
        }
      }
    "instant" =>
      if args.length() != 2 {
        cli_error("instant expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("instant action input is not valid JSON")
        }
        match InstantActionsMessage::from_json(value) {
          Ok(message) => {
            let kinds = message.actions.map(fn(action) {
              action.instant_kind().name()
            })
            cli_ok(
              "actions=\{message.actions.length()} kinds=\{kinds.join(",")}",
            )
          }
          Err(error) => cli_error(error.message())
        }
      }
    "blocking-types" =>
      if args.length() != 1 {
        cli_error("blocking-types does not accept arguments")
      } else {
        cli_ok(
          "NONE driving=true parallel=true\nSINGLE driving=true parallel=false\nSOFT driving=false parallel=true\nHARD driving=false parallel=false",
        )
      }
    "state" =>
      if args.length() != 2 {
        cli_error("state expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("state input is not valid JSON")
        }
        match RobotStateMessage::from_json(value) {
          Ok(state) =>
            cli_ok(
              "order=\{state.order_id} update=\{state.order_update_id} driving=\{state.driving} mode=\{state.operating_mode} battery=\{state.power_supply.state_of_charge} errors=\{state.errors.length()} action_states=\{state.action_states.length()}",
            )
          Err(error) => cli_error(error.message())
        }
      }
    "connection" =>
      if args.length() != 2 {
        cli_error("connection expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=64) catch {
          _ => return cli_error("connection input is not valid JSON")
        }
        match ConnectionStateMessage::from_json(value) {
          Ok(message) =>
            cli_ok("connection_state=\{connection_state_name(message.state)}")
          Err(error) => cli_error(error.message())
        }
      }
    "operating-modes" =>
      if args.length() != 1 {
        cli_error("operating-modes does not accept arguments")
      } else {
        let modes = [
          Startup,
          Automatic,
          Semiautomatic,
          Intervened,
          Manual,
          Service,
          TeachIn,
        ]
        let lines = modes.map(fn(mode) {
          "\{mode.name()} accepts_orders=\{mode.accepts_orders()}"
        })
        cli_ok(lines.join("\n"))
      }
    "factsheet" =>
      if args.length() != 2 {
        cli_error("factsheet expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("factsheet input is not valid JSON")
        }
        match FactsheetMessage::from_json(value) {
          Ok(factsheet) =>
            cli_ok(
              "series=\{factsheet.type_specification.series_name} max_load=\{factsheet.type_specification.maximum_load_mass} actions=\{factsheet.protocol_features.actions.length()} load_positions=\{factsheet.load_specification.positions.length()}",
            )
          Err(error) => cli_error(error.message())
        }
      }
    "zone" =>
      if args.length() != 2 {
        cli_error("zone expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("zone input is not valid JSON")
        }
        match ZoneSetMessage::from_json(value) {
          Ok(message) =>
            cli_ok(
              "map=\{message.zone_set.map_id} zone_set=\{message.zone_set.zone_set_id} zones=\{message.zone_set.zones.length()} action_zones=\{message.zone_set.zones.filter(fn(zone) { zone.zone_type == Action }).length()}",
            )
          Err(error) => cli_error(error.message())
        }
      }
    "visualization" =>
      if args.length() != 2 {
        cli_error("visualization expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("visualization input is not valid JSON")
        }
        match VisualizationMessage::from_json(value) {
          Ok(message) => {
            let planned = match message.planned_path {
              Some(path) => path.trajectory.control_points.length()
              None => 0
            }
            let waypoints = match message.intermediate_path {
              Some(path) => path.polyline.length()
              None => 0
            }
            cli_ok(
              "reference=\{message.reference_state_header_id} planned_points=\{planned} waypoints=\{waypoints} positioned=\{message.mobile_robot_position is Some(_)}",
            )
          }
          Err(error) => cli_error(error.message())
        }
      }
    "responses" =>
      if args.length() != 2 {
        cli_error("responses expects exactly one JSON message")
      } else {
        let value = @json.parse(args[1], max_nesting_depth=128) catch {
          _ => return cli_error("responses input is not valid JSON")
        }
        match ResponsesMessage::from_json(value) {
          Ok(message) => {
            let grants = message.responses
              .filter(fn(response) { response.grant_type == Granted })
              .length()
            cli_ok("responses=\{message.responses.length()} grants=\{grants}")
          }
          Err(error) => cli_error(error.message())
        }
      }
    "audit" =>
      if args.length() != 3 {
        cli_error("audit expects <topic> and one JSON message")
      } else {
        let topic = match MessageTopic::parse(args[1]) {
          Some(topic) => topic
          None => return cli_error("unknown VDA 5050 topic '\{args[1]}'")
        }
        let value = @json.parse(args[2], max_nesting_depth=256) catch {
          _ => return cli_error("audit input is not valid JSON")
        }
        match audit_protocol_message(topic, value) {
          Ok(report) => cli_ok(report.summary_line())
          Err(error) => cli_error(error.message())
        }
      }
    "canonical" =>
      if args.length() != 3 {
        cli_error("canonical expects <topic> and one JSON message")
      } else {
        let topic = match MessageTopic::parse(args[1]) {
          Some(topic) => topic
          None => return cli_error("unknown VDA 5050 topic '\{args[1]}'")
        }
        let value = @json.parse(args[2], max_nesting_depth=256) catch {
          _ => return cli_error("canonical input is not valid JSON")
        }
        match canonicalize_protocol_message(topic, value) {
          Ok(text) => cli_ok(text)
          Err(error) => cli_error(error.message())
        }
      }
    "coverage" =>
      if args.length() != 1 {
        cli_error("coverage does not accept arguments")
      } else {
        let rows = protocol_coverage()
        cli_ok(rows.map(fn(row) { row.summary_line() }).join("\n"))
      }
    "integration" =>
      if args.length() != 3 {
        cli_error("integration expects <manufacturer> <serial>")
      } else {
        let identity = match RobotIdentity::new(args[1], args[2]) {
          Ok(identity) => identity
          Err(error) => return cli_error(error.message())
        }
        let version = VdaVersion::current()
        let rows = protocol_coverage()
        let lines = rows.map(fn(row) {
          let route = TopicRoute::from_version(version, identity, row.topic).unwrap()
          "topic=\{row.topic.name()} route=\{route.to_string()} direction=\{row.direction.name()} publisher=\{row.publisher} subscriber=\{row.subscriber} qos=\{row.qos} mandatory=\{row.mandatory} schema=\{row.schema_name}"
        })
        cli_ok(
          "manufacturer=\{identity.manufacturer} serial=\{identity.serial_number} version=\{version.to_string()} topics=\{rows.length()}\n\{lines.join("\n")}",
        )
      }
    other => cli_error("unknown command '\{other}'\n\{usage()}")
  }
}
