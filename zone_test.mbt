///|
fn zone_message_text(zones : String) -> String {
  "\"headerId\":16,\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zoneSetDescriptor\":\"Warehouse zones\",\"zones\":[\{zones}]}"
}

///|
fn zone_json(text : String) -> Json raise {
  @json.parse("{\{text}}", max_nesting_depth=128) catch {
    _ => fail("zone test JSON is invalid")
  }
}

///|
fn speed_zone() -> String {
  "{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10},{\"x\":0,\"y\":10}],\"maximumSpeed\":0.5}"
}

///|
fn action_zone() -> String {
  "{\"zoneId\":\"load-zone\",\"zoneType\":\"ACTION\",\"vertices\":[{\"x\":2,\"y\":2},{\"x\":4,\"y\":2},{\"x\":4,\"y\":4},{\"x\":2,\"y\":4}],\"entryActions\":[{\"actionType\":\"finePositioning\",\"blockingType\":\"SOFT\"}],\"duringActions\":[],\"exitActions\":[{\"actionType\":\"trigger\",\"blockingType\":\"NONE\"}]}"
}

///|
test "zone set decodes ten-type model actions and round-trips" {
  let message = @moonfleetlink.ZoneSetMessage::from_json(
    zone_json(zone_message_text("\{speed_zone()},\{action_zone()}")),
  ).unwrap()
  assert_eq(message.zone_set.map_id, "map-1")
  assert_eq(message.zone_set.zones.length(), 2)
  assert_eq(
    message.zone_set.zones[0].zone_type,
    @moonfleetlink.ZoneType::SpeedLimit,
  )
  assert_eq(message.zone_set.zones[0].maximum_speed, Some(0.5))
  assert_eq(
    message.zone_set.zones[1].zone_type,
    @moonfleetlink.ZoneType::Action,
  )
  assert_eq(
    message.zone_set.zones[1].entry_actions.unwrap()[0].action_type,
    "finePositioning",
  )
  assert_eq(
    @moonfleetlink.ZoneSetMessage::from_json(message.to_json()),
    Ok(message),
  )
  assert_eq(message.zone_set.validate(), Ok(()))
}

///|
test "zone conditional requirements fail closed" {
  let missing_speed = "\"headerId\":16,\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"m\",\"zoneSetId\":\"z\",\"zones\":[{\"zoneId\":\"speed\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":0},{\"x\":1,\"y\":1}]}]}"
  assert_eq(
    @moonfleetlink.ZoneSetMessage::from_json(zone_json(missing_speed)),
    Err(@moonfleetlink.VdaError::InvalidField("maximumSpeed")),
  )
  let missing_exit = "\"headerId\":16,\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"m\",\"zoneSetId\":\"z\",\"zones\":[{\"zoneId\":\"action\",\"zoneType\":\"ACTION\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":0},{\"x\":1,\"y\":1}],\"entryActions\":[],\"duringActions\":[]}]}"
  assert_eq(
    @moonfleetlink.ZoneSetMessage::from_json(zone_json(missing_exit)),
    Err(
      @moonfleetlink.VdaError::InvalidField(
        "entryActions/duringActions/exitActions",
      ),
    ),
  )
  let priority_bad = "\"headerId\":16,\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"m\",\"zoneSetId\":\"z\",\"zones\":[{\"zoneId\":\"priority\",\"zoneType\":\"PRIORITY\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":0},{\"x\":1,\"y\":1}],\"priorityFactor\":1.5}]}"
  assert_eq(
    @moonfleetlink.ZoneSetMessage::from_json(zone_json(priority_bad)),
    Err(@moonfleetlink.VdaError::InvalidField("priorityFactor")),
  )
}

///|
test "zone polygons require three vertices and non-zero area" {
  let too_few = zone_message_text(
    "{\"zoneId\":\"bad\",\"zoneType\":\"BLOCKED\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":1}]}",
  )
  assert_eq(
    @moonfleetlink.ZoneSetMessage::from_json(zone_json(too_few)),
    Err(@moonfleetlink.VdaError::InvalidField("vertices")),
  )
  let degenerate = zone_message_text(
    "{\"zoneId\":\"bad\",\"zoneType\":\"BLOCKED\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":1,\"y\":0},{\"x\":2,\"y\":0}]}",
  )
  assert_eq(
    @moonfleetlink.ZoneSetMessage::from_json(zone_json(degenerate)),
    Err(@moonfleetlink.VdaError::InvalidField("vertices")),
  )
}

///|
test "zone runtime installs activates and resolves point hits" {
  let message = @moonfleetlink.ZoneSetMessage::from_json(
    zone_json(zone_message_text("\{speed_zone()},\{action_zone()}")),
  ).unwrap()
  let runtime = @moonfleetlink.ZoneRuntime::new()
  assert_eq(runtime.install(message.zone_set), Ok(false))
  assert_eq(runtime.installed_count(), 1)
  assert_eq(runtime.activate("map-1", "set-1"), Ok(()))
  assert_eq(runtime.active_count(), 1)
  let hits = runtime.zones_at("map-1", 3.0, 3.0)
  assert_eq(hits.length(), 2)
  assert_eq(hits[0].zone_type, @moonfleetlink.ZoneType::SpeedLimit)
  assert_eq(hits[1].zone_id, "load-zone")
  assert_eq(runtime.zones_at("map-1", 20.0, 20.0), [])
  assert_eq(runtime.zones_at("unknown", 3.0, 3.0), [])
}

///|
test "zone action plans preserve entry during and exit phases" {
  let message = @moonfleetlink.ZoneSetMessage::from_json(
    zone_json(
      zone_message_text(
        "{\"zoneId\":\"action\",\"zoneType\":\"ACTION\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":5,\"y\":0},{\"x\":5,\"y\":5},{\"x\":0,\"y\":5}],\"entryActions\":[{\"actionType\":\"detectObject\",\"blockingType\":\"SOFT\"}],\"duringActions\":[{\"actionType\":\"finePositioning\",\"blockingType\":\"SOFT\"}],\"exitActions\":[{\"actionType\":\"trigger\",\"blockingType\":\"NONE\"}]}",
      ),
    ),
  ).unwrap()
  let runtime = @moonfleetlink.ZoneRuntime::new()
  ignore(runtime.install(message.zone_set))
  ignore(runtime.activate("map-1", "set-1"))
  let plans = runtime.action_plans_at("map-1", 1.0, 1.0)
  assert_eq(plans.length(), 3)
  assert_eq(plans[0].phase, @moonfleetlink.ZoneActionPhase::Entry)
  assert_eq(plans[1].phase, @moonfleetlink.ZoneActionPhase::During)
  assert_eq(plans[2].phase, @moonfleetlink.ZoneActionPhase::Exit)
}

///|
test "zone runtime replaces removes and reports missing sets" {
  let message = @moonfleetlink.ZoneSetMessage::from_json(
    zone_json(zone_message_text(speed_zone())),
  ).unwrap()
  let runtime = @moonfleetlink.ZoneRuntime::new()
  assert_eq(
    runtime.activate("map-1", "set-1"),
    Err(@moonfleetlink.ZoneRuntimeError::ZoneSetNotFound("map-1", "set-1")),
  )
  ignore(runtime.install(message.zone_set))
  assert_eq(runtime.install(message.zone_set), Ok(true))
  ignore(runtime.activate("map-1", "set-1"))
  assert_eq(runtime.remove("map-1", "set-1"), Ok(true))
  assert_eq(runtime.installed_count(), 0)
  assert_eq(runtime.active_count(), 0)
  assert_eq(
    runtime.remove("map-1", "set-1"),
    Err(@moonfleetlink.ZoneRuntimeError::ZoneSetNotFound("map-1", "set-1")),
  )
}
