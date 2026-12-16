///|
fn factsheet_text() -> String {
  "\"headerId\":14,\"timestamp\":\"2026-12-16T09:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"typeSpecification\":{\"seriesName\":\"Carrier-X\",\"seriesDescription\":\"Warehouse carrier\",\"mobileRobotKinematics\":\"DIFFERENTIAL\",\"mobileRobotClass\":\"CARRIER\",\"maximumLoadMass\":300,\"localizationTypes\":[\"NATURAL\",\"REFLECTOR\"],\"navigationTypes\":[\"FREELY_NAVIGATING\",\"VIRTUAL_LINE_GUIDED\"],\"supportedZones\":[\"SPEED_LIMIT\",\"BLOCKED\"]},\"physicalParameters\":{\"minimumSpeed\":0.05,\"maximumSpeed\":2,\"minimumAngularSpeed\":0.1,\"maximumAngularSpeed\":1.5,\"maximumAcceleration\":1.2,\"maximumDeceleration\":1.5,\"minimumHeight\":0.2,\"maximumHeight\":1.4,\"width\":0.8,\"length\":1.2},\"protocolLimits\":{\"maximumStringLengths\":{\"maximumMessageLength\":65536,\"maximumIdLength\":64,\"idNumericalOnly\":false},\"maximumArrayLengths\":{\"order.nodes\":4,\"order.edges\":3,\"instantActions\":4,\"state.actionStates\":5},\"timing\":{\"minimumOrderInterval\":1,\"minimumStateInterval\":0.2,\"defaultStateInterval\":1}},\"protocolFeatures\":{\"optionalParameters\":[{\"parameter\":\"order.orderDescription\",\"support\":\"SUPPORTED\"}],\"mobileRobotActions\":[{\"actionType\":\"pick\",\"actionDescription\":\"Pick load\",\"actionScopes\":[\"NODE\",\"EDGE\"],\"actionParameters\":[{\"key\":\"loadId\",\"valueDataType\":\"STRING\",\"isOptional\":false},{\"key\":\"height\",\"valueDataType\":\"NUMBER\",\"isOptional\":true}],\"blockingTypes\":[\"HARD\",\"SOFT\"],\"pauseAllowed\":true,\"cancelAllowed\":true},{\"actionType\":\"stateRequest\",\"actionScopes\":[\"INSTANT\"],\"blockingTypes\":[\"NONE\"],\"pauseAllowed\":false,\"cancelAllowed\":true}]},\"mobileRobotGeometry\":{\"envelopes2d\":[]},\"loadSpecification\":{\"loadPositions\":[\"front\"],\"loadSets\":[{\"setName\":\"DEFAULT\",\"loadType\":\"EURO\",\"loadPositions\":[\"front\"],\"maximumWeight\":250}]}"
}

///|
fn factsheet_json(text : String) -> Json raise {
  @json.parse("{\{text}}", max_nesting_depth=128) catch {
    _ => fail("factsheet test JSON is invalid")
  }
}

///|
fn capability_order(action_parameters : String) -> String {
  "{\"headerId\":15,\"timestamp\":\"2026-12-16T09:01:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-1\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[{\"actionType\":\"pick\",\"actionId\":\"a1\",\"blockingType\":\"HARD\",\"actionParameters\":[\{action_parameters}]}]}],\"edges\":[]}"
}

///|
test "factsheet decodes type physical protocol feature and load capabilities" {
  let factsheet = @moonfleetlink.FactsheetMessage::from_json(
    factsheet_json(factsheet_text()),
  ).unwrap()
  assert_eq(factsheet.type_specification.series_name, "Carrier-X")
  assert_eq(factsheet.type_specification.maximum_load_mass, 300.0)
  assert_eq(factsheet.physical_parameters.maximum_speed, 2.0)
  assert_eq(factsheet.protocol_limits.maximum_order_nodes, Some(4U))
  assert_eq(factsheet.protocol_limits.default_state_interval, Some(1.0))
  assert_eq(factsheet.protocol_features.actions.length(), 2)
  assert_eq(factsheet.protocol_features.actions[0].scopes, [
    @moonfleetlink.ActionScope::Node,
    @moonfleetlink.ActionScope::Edge,
  ])
  assert_eq(factsheet.load_specification.load_sets[0].load_type, "EURO")
  assert_eq(
    @moonfleetlink.FactsheetMessage::from_json(factsheet.to_json()),
    Ok(factsheet),
  )
}

///|
test "capability matching accepts a supported payload navigation and actions" {
  let factsheet = @moonfleetlink.FactsheetMessage::from_json(
    factsheet_json(factsheet_text()),
  ).unwrap()
  let requirements : @moonfleetlink.CapabilityRequirements = {
    payload_mass_kg: Some(180),
    load_type: Some("EURO"),
    navigation_type: Some("FREELY_NAVIGATING"),
    zone_types: ["SPEED_LIMIT"],
    actions: [
      {
        action_type: "pick",
        scope: @moonfleetlink.ActionScope::Node,
        blocking_type: Some(@moonfleetlink.BlockingType::Hard),
      },
    ],
  }
  let report = factsheet.match_requirements(requirements)
  assert_true(report.compatible())
  assert_eq(report.issues, [])
}

///|
test "capability matching reports every unmet requirement" {
  let factsheet = @moonfleetlink.FactsheetMessage::from_json(
    factsheet_json(factsheet_text()),
  ).unwrap()
  let requirements : @moonfleetlink.CapabilityRequirements = {
    payload_mass_kg: Some(400),
    load_type: Some("PALLET-X"),
    navigation_type: Some("PHYSICAL_LINE_GUIDED"),
    zone_types: ["INTERACTIVE"],
    actions: [
      {
        action_type: "drop",
        scope: @moonfleetlink.ActionScope::Node,
        blocking_type: None,
      },
      {
        action_type: "pick",
        scope: @moonfleetlink.ActionScope::Node,
        blocking_type: Some(@moonfleetlink.BlockingType::Hard),
      },
    ],
  }
  let report = factsheet.match_requirements(requirements)
  assert_false(report.compatible())
  assert_eq(report.issues, [
    @moonfleetlink.CapabilityIssue::PayloadTooHeavy(400, 300),
    @moonfleetlink.CapabilityIssue::UnsupportedLoadType("PALLET-X"),
    @moonfleetlink.CapabilityIssue::UnsupportedNavigation(
      "PHYSICAL_LINE_GUIDED",
    ),
    @moonfleetlink.CapabilityIssue::UnsupportedZone("INTERACTIVE"),
    @moonfleetlink.CapabilityIssue::UnsupportedAction("drop"),
  ])
}

///|
test "order capability check validates action scope parameters and blocking" {
  let factsheet = @moonfleetlink.FactsheetMessage::from_json(
    factsheet_json(factsheet_text()),
  ).unwrap()
  let missing = @moonfleetlink.VdaOrder::from_json(
    @json.parse(capability_order(""), max_nesting_depth=128),
  ).unwrap()
  assert_eq(factsheet.check_order(missing).issues, [
    @moonfleetlink.CapabilityIssue::MissingRequiredParameter("pick", "loadId"),
  ])
  let wrong_type = @moonfleetlink.VdaOrder::from_json(
    @json.parse(
      capability_order("{\"key\":\"loadId\",\"value\":7}"),
      max_nesting_depth=128,
    ),
  ).unwrap()
  assert_eq(factsheet.check_order(wrong_type).issues, [
    @moonfleetlink.CapabilityIssue::ParameterTypeMismatch(
      "pick",
      "loadId",
      @moonfleetlink.ParameterDataType::String,
    ),
  ])
  let valid = @moonfleetlink.VdaOrder::from_json(
    @json.parse(
      capability_order(
        "{\"key\":\"loadId\",\"value\":\"L-1\"},{\"key\":\"height\",\"value\":0.2}",
      ),
      max_nesting_depth=128,
    ),
  ).unwrap()
  assert_true(factsheet.check_order(valid).compatible())
}

///|
test "factsheet rejects inconsistent physical and capability definitions" {
  let invalid_speed = factsheet_text().replace(
    old="\"maximumSpeed\":2",
    new="\"maximumSpeed\":0.01",
  )
  assert_eq(
    @moonfleetlink.FactsheetMessage::from_json(factsheet_json(invalid_speed)),
    Err(@moonfleetlink.VdaError::InvalidField("maximumSpeed")),
  )
  let invalid_load = factsheet_text().replace(
    old="\"maximumLoadMass\":300",
    new="\"maximumLoadMass\":-1",
  )
  assert_eq(
    @moonfleetlink.FactsheetMessage::from_json(factsheet_json(invalid_load)),
    Err(@moonfleetlink.VdaError::InvalidField("maximumLoadMass")),
  )
  let invalid_type = factsheet_text().replace(
    old="\"valueDataType\":\"STRING\"",
    new="\"valueDataType\":\"TEXT\"",
  )
  assert_eq(
    @moonfleetlink.FactsheetMessage::from_json(factsheet_json(invalid_type)),
    Err(@moonfleetlink.VdaError::InvalidField("valueDataType")),
  )
}

///|
test "numerical-only factsheet rejects non-numeric order and action ids" {
  let numerical = factsheet_text().replace(
    old="\"idNumericalOnly\":false",
    new="\"idNumericalOnly\":true",
  )
  let factsheet = @moonfleetlink.FactsheetMessage::from_json(
    factsheet_json(numerical),
  ).unwrap()
  let order = @moonfleetlink.VdaOrder::from_json(
    @json.parse(
      capability_order("{\"key\":\"loadId\",\"value\":\"L-1\"}"),
      max_nesting_depth=128,
    ),
  ).unwrap()
  let report = factsheet.check_order(order)
  assert_eq(report.issues, [
    @moonfleetlink.CapabilityIssue::NonNumericId("orderId", "order-1"),
    @moonfleetlink.CapabilityIssue::NonNumericId("nodeId", "n0"),
    @moonfleetlink.CapabilityIssue::NonNumericId("actionId", "a1"),
  ])
}
