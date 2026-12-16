///|
fn parameter_text(action : @moonfleetlink.VdaAction, key : String) -> String {
  match action.parameter(key) {
    Some(Json::String(text)) => text
    Some(_) => "<non-string>"
    None => "none"
  }
}

///|
fn main raise {
  let value = @json.parse(
    "{\"headerId\":9,\"timestamp\":\"2026-12-16T04:10:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[{\"actionType\":\"initializePosition\",\"actionId\":\"init-1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"x\",\"value\":1.5},{\"key\":\"y\",\"value\":2.0},{\"key\":\"theta\",\"value\":0.5},{\"key\":\"mapId\",\"value\":\"map-1\"},{\"key\":\"lastNodeId\",\"value\":\"n0\"}]},{\"actionType\":\"cancelOrder\",\"actionId\":\"cancel-1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"orderId\",\"value\":\"order-7\"}]}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded instant action JSON is invalid")
  }
  let message = @moonfleetlink.InstantActionsMessage::from_json(value).unwrap()
  let kinds = message.actions.map(fn(action) { action.instant_kind().name() })
  println(
    "actions=\{message.actions.length()} kinds=\{kinds.join(",")} valid=\{message.validate() == Ok(())}",
  )
  println(
    "map=\{parameter_text(message.actions[0], "mapId")} last_node=\{parameter_text(message.actions[0], "lastNodeId")} cancel_order=\{parameter_text(message.actions[1], "orderId")}",
  )
}
