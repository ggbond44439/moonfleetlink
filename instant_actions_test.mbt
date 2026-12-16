///|
fn instant_json(actions : String) -> Json raise {
  @json.parse(
    "{\"headerId\":8,\"timestamp\":\"2026-12-16T04:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"actions\":[\{actions}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("instant action test JSON is invalid")
  }
}

///|
test "instant actions decode typed predefined kinds and round-trip" {
  let message = @moonfleetlink.InstantActionsMessage::from_json(
    instant_json(
      "{\"actionType\":\"startPause\",\"actionId\":\"a1\",\"blockingType\":\"NONE\"},{\"actionType\":\"initializePosition\",\"actionId\":\"a2\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"x\",\"value\":1.5},{\"key\":\"y\",\"value\":-2},{\"key\":\"theta\",\"value\":0.5},{\"key\":\"mapId\",\"value\":\"map-1\"},{\"key\":\"lastNodeId\",\"value\":\"n0\"}]}",
    ),
  ).unwrap()
  assert_eq(message.actions.length(), 2)
  assert_eq(
    message.actions[0].instant_kind(),
    @moonfleetlink.InstantActionKind::StartPause,
  )
  assert_eq(
    message.actions[1].instant_kind(),
    @moonfleetlink.InstantActionKind::InitializePosition,
  )
  assert_eq(message.actions[1].instant_kind().required_parameters(), [
    "x", "y", "theta", "mapId", "lastNodeId",
  ])
  assert_true(message.actions[0].instant_kind().is_predefined())
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(message.to_json()),
    Ok(message),
  )
  assert_eq(message.validate(), Ok(()))
}

///|
test "instant actions reject empty messages duplicate ids and non-NONE blocking" {
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(instant_json("")),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction("actions must not be empty"),
    ),
  )
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"startPause\",\"actionId\":\"dup\",\"blockingType\":\"NONE\"},{\"actionType\":\"stopPause\",\"actionId\":\"dup\",\"blockingType\":\"NONE\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::DuplicateActionId("dup")),
  )
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"startPause\",\"actionId\":\"bad-block\",\"blockingType\":\"HARD\"}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction(
        "bad-block must use blockingType NONE",
      ),
    ),
  )
}

///|
test "position initialization validates numeric angle and string parameters" {
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"initializePosition\",\"actionId\":\"init\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"x\",\"value\":\"1\"},{\"key\":\"y\",\"value\":0},{\"key\":\"theta\",\"value\":0},{\"key\":\"mapId\",\"value\":\"m1\"},{\"key\":\"lastNodeId\",\"value\":\"n0\"}]}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction(
        "init parameter 'x' must be a number",
      ),
    ),
  )
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"initializePosition\",\"actionId\":\"init\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"x\",\"value\":0},{\"key\":\"y\",\"value\":0},{\"key\":\"theta\",\"value\":4},{\"key\":\"mapId\",\"value\":\"m1\"},{\"key\":\"lastNodeId\",\"value\":\"n0\"}]}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction(
        "init parameter 'theta' is out of range",
      ),
    ),
  )
}

///|
test "map and zone set control actions require identifying parameters" {
  let message = @moonfleetlink.InstantActionsMessage::from_json(
    instant_json(
      "{\"actionType\":\"downloadMap\",\"actionId\":\"map1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"mapId\",\"value\":\"m1\"},{\"key\":\"mapVersion\",\"value\":\"v2\"},{\"key\":\"mapDownloadLink\",\"value\":\"https://example.test/map\"},{\"key\":\"mapHash\",\"value\":\"abc123\"}]},{\"actionType\":\"enableZoneSet\",\"actionId\":\"zone1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"zoneSetId\",\"value\":\"z1\"}]}",
    ),
  ).unwrap()
  assert_eq(message.actions.length(), 2)
  assert_eq(message.actions[0].instant_kind().required_parameters(), [
    "mapId", "mapVersion", "mapDownloadLink",
  ])
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"downloadMap\",\"actionId\":\"map-bad\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"mapId\",\"value\":\"m1\"},{\"key\":\"mapVersion\",\"value\":\"v2\"}]}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction(
        "map-bad misses required parameter 'mapDownloadLink'",
      ),
    ),
  )
}

///|
test "hibernation wake time and cancellation order id are type checked" {
  let message = @moonfleetlink.InstantActionsMessage::from_json(
    instant_json(
      "{\"actionType\":\"startHibernation\",\"actionId\":\"sleep\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"wakeUpTime\",\"value\":\"2026-12-17T06:00:00.000Z\"}]},{\"actionType\":\"cancelOrder\",\"actionId\":\"cancel\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"orderId\",\"value\":\"order-1\"}]}",
    ),
  ).unwrap()
  assert_eq(
    message.actions[0].instant_kind(),
    @moonfleetlink.InstantActionKind::StartHibernation,
  )
  assert_eq(
    message.actions[1].instant_kind(),
    @moonfleetlink.InstantActionKind::CancelOrder,
  )
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"startHibernation\",\"actionId\":\"sleep\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"wakeUpTime\",\"value\":\"tomorrow\"}]}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction(
        "sleep wakeUpTime is invalid",
      ),
    ),
  )
  assert_eq(
    @moonfleetlink.InstantActionsMessage::from_json(
      instant_json(
        "{\"actionType\":\"cancelOrder\",\"actionId\":\"cancel\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"orderId\",\"value\":7}]}",
      ),
    ),
    Err(
      @moonfleetlink.VdaError::InvalidInstantAction(
        "cancel parameter 'orderId' must be a string",
      ),
    ),
  )
}

///|
test "certificate update retry and custom instant actions are supported" {
  let message = @moonfleetlink.InstantActionsMessage::from_json(
    instant_json(
      "{\"actionType\":\"retry\",\"actionId\":\"retry1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"actionId\",\"value\":\"failed-action\"}]},{\"actionType\":\"updateCertificate\",\"actionId\":\"cert1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"service\",\"value\":\"MQTT\"},{\"key\":\"keyDownloadLink\",\"value\":\"https://example.test/key\"},{\"key\":\"certificateDownloadLink\",\"value\":\"https://example.test/cert\"}]},{\"actionType\":\"vendorPrecheck\",\"actionId\":\"vendor1\",\"blockingType\":\"NONE\",\"actionParameters\":[{\"key\":\"profile\",\"value\":{\"level\":2}}]}",
    ),
  ).unwrap()
  assert_eq(
    message.actions[1].instant_kind(),
    @moonfleetlink.InstantActionKind::UpdateCertificate,
  )
  assert_eq(message.actions[1].instant_kind().required_parameters(), [
    "service", "keyDownloadLink", "certificateDownloadLink",
  ])
  assert_false(message.actions[2].instant_kind().is_predefined())
  assert_eq(
    message.actions[2].instant_kind(),
    @moonfleetlink.InstantActionKind::Custom("vendorPrecheck"),
  )
}
