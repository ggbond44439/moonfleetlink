///|
fn main raise {
  let value = @json.parse(
    "{\"headerId\":17,\"timestamp\":\"2026-12-16T10:10:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"zoneSet\":{\"mapId\":\"map-1\",\"zoneSetId\":\"set-1\",\"zones\":[{\"zoneId\":\"slow\",\"zoneType\":\"SPEED_LIMIT\",\"vertices\":[{\"x\":0,\"y\":0},{\"x\":10,\"y\":0},{\"x\":10,\"y\":10},{\"x\":0,\"y\":10}],\"maximumSpeed\":0.5},{\"zoneId\":\"fine\",\"zoneType\":\"ACTION\",\"vertices\":[{\"x\":2,\"y\":2},{\"x\":4,\"y\":2},{\"x\":4,\"y\":4},{\"x\":2,\"y\":4}],\"entryActions\":[{\"actionType\":\"finePositioning\",\"blockingType\":\"SOFT\"}],\"duringActions\":[],\"exitActions\":[{\"actionType\":\"trigger\",\"blockingType\":\"NONE\"}]}]}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded zone set JSON is invalid")
  }
  let message = @moonfleetlink.ZoneSetMessage::from_json(value).unwrap()
  let runtime = @moonfleetlink.ZoneRuntime::new()
  ignore(runtime.install(message.zone_set))
  ignore(runtime.activate("map-1", "set-1"))
  let hits = runtime.zones_at("map-1", 3.0, 3.0)
  let plans = runtime.action_plans_at("map-1", 3.0, 3.0)
  println(
    "zone_set=\{message.zone_set.zone_set_id} zones=\{message.zone_set.zones.length()} hits=\{hits.length()} action_plans=\{plans.length()}",
  )
  println(
    "first_hit=\{hits[0].zone_id} first_action=\{plans[0].actions[0].action_type}",
  )
}
