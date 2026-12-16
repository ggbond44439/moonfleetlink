///|
fn main raise {
  let value = @json.parse(
    "{\"headerId\":15,\"timestamp\":\"2026-12-16T09:10:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"typeSpecification\":{\"seriesName\":\"Carrier-X\",\"mobileRobotKinematics\":\"DIFFERENTIAL\",\"mobileRobotClass\":\"CARRIER\",\"maximumLoadMass\":300,\"localizationTypes\":[\"NATURAL\"],\"navigationTypes\":[\"FREELY_NAVIGATING\"],\"supportedZones\":[\"SPEED_LIMIT\"]},\"physicalParameters\":{\"minimumSpeed\":0.05,\"maximumSpeed\":2,\"maximumAcceleration\":1.2,\"maximumDeceleration\":1.5,\"minimumHeight\":0.2,\"maximumHeight\":1.4,\"width\":0.8,\"length\":1.2},\"protocolLimits\":{\"maximumStringLengths\":{\"idNumericalOnly\":false},\"maximumArrayLengths\":{\"order.nodes\":4,\"order.edges\":3,\"instantActions\":4},\"timing\":{\"minimumOrderInterval\":1,\"minimumStateInterval\":0.2}},\"protocolFeatures\":{\"optionalParameters\":[],\"mobileRobotActions\":[{\"actionType\":\"pick\",\"actionScopes\":[\"NODE\",\"EDGE\"],\"actionParameters\":[{\"key\":\"loadId\",\"valueDataType\":\"STRING\",\"isOptional\":false}],\"blockingTypes\":[\"HARD\",\"SOFT\"],\"pauseAllowed\":true,\"cancelAllowed\":true}]},\"mobileRobotGeometry\":{},\"loadSpecification\":{\"loadPositions\":[\"front\"],\"loadSets\":[{\"setName\":\"DEFAULT\",\"loadType\":\"EURO\",\"maximumWeight\":250}]}}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded factsheet JSON is invalid")
  }
  let factsheet = @moonfleetlink.FactsheetMessage::from_json(value).unwrap()
  let supported : @moonfleetlink.CapabilityRequirements = {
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
  let rejected : @moonfleetlink.CapabilityRequirements = {
    ..supported,
    payload_mass_kg: Some(350),
    navigation_type: Some("PHYSICAL_LINE_GUIDED"),
  }
  let accepted = factsheet.match_requirements(supported)
  let refused = factsheet.match_requirements(rejected)
  println(
    "series=\{factsheet.type_specification.series_name} compatible=\{accepted.compatible()} rejected=\{!refused.compatible()} issues=\{refused.issues.length()}",
  )
}
