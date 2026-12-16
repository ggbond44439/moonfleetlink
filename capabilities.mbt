///|
#derive(Eq, @debug.Debug)
pub(all) struct RequiredCapabilityAction {
  action_type : String
  scope : ActionScope
  blocking_type : BlockingType?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CapabilityRequirements {
  payload_mass_kg : Double?
  load_type : String?
  navigation_type : String?
  zone_types : Array[String]
  actions : Array[RequiredCapabilityAction]
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum CapabilityIssue {
  PayloadTooHeavy(Double, Double)
  UnsupportedLoadType(String)
  UnsupportedNavigation(String)
  UnsupportedZone(String)
  UnsupportedAction(String)
  UnsupportedActionScope(String, ActionScope)
  UnsupportedBlockingType(String, BlockingType)
  UnsupportedActionParameter(String, String)
  MissingRequiredParameter(String, String)
  ParameterTypeMismatch(String, String, ParameterDataType)
  OrderLimitExceeded(String, UInt32, Int32)
  NonNumericId(String, String)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CapabilityReport {
  issues : Array[CapabilityIssue]
}

///|
pub fn CapabilityReport::compatible(self : CapabilityReport) -> Bool {
  self.issues.is_empty()
}

///|
fn find_action_spec(
  factsheet : FactsheetMessage,
  action_type : String,
) -> MobileRobotActionSpec? {
  for action in factsheet.protocol_features.actions {
    if action.action_type == action_type {
      return Some(action)
    }
  }
  None
}

///|
fn find_parameter_spec(
  action : MobileRobotActionSpec,
  key : String,
) -> ActionParameterSpec? {
  for parameter in action.parameters {
    if parameter.key == key {
      return Some(parameter)
    }
  }
  None
}

///|
fn parameter_type_matches(value : Json, expected : ParameterDataType) -> Bool {
  match (value, expected) {
    (Json::True, Bool) | (Json::False, Bool) => true
    (Json::Number(_, ..), Number) => true
    (Json::Number(number, ..), Integer) => number.to_int().to_double() == number
    (Json::String(_), String) => true
    (Json::Object(_), Object) => true
    (Json::Array(_), Array) => true
    _ => false
  }
}

///|
fn check_action_parameters(
  issues : Array[CapabilityIssue],
  action : VdaAction,
  spec : MobileRobotActionSpec,
) -> Unit {
  for parameter in spec.parameters {
    if !parameter.optional && action.parameter(parameter.key) is None {
      issues.push(MissingRequiredParameter(action.action_type, parameter.key))
    }
  }
  for parameter in action.action_parameters {
    match find_parameter_spec(spec, parameter.key) {
      None =>
        issues.push(
          UnsupportedActionParameter(action.action_type, parameter.key),
        )
      Some(definition) =>
        if !parameter_type_matches(parameter.value, definition.data_type) {
          issues.push(
            ParameterTypeMismatch(
              action.action_type,
              parameter.key,
              definition.data_type,
            ),
          )
        }
    }
  }
}

///|
fn check_action_against_spec(
  issues : Array[CapabilityIssue],
  action : VdaAction,
  scope : ActionScope,
  spec : MobileRobotActionSpec,
) -> Unit {
  if !spec.scopes.contains(scope) {
    issues.push(UnsupportedActionScope(action.action_type, scope))
  }
  if !spec.blocking_types.is_empty() &&
    !spec.blocking_types.contains(action.blocking_type) {
    issues.push(
      UnsupportedBlockingType(action.action_type, action.blocking_type),
    )
  }
  check_action_parameters(issues, action, spec)
}

///|
fn check_feature_action(
  issues : Array[CapabilityIssue],
  action : VdaAction,
  scope : ActionScope,
  factsheet : FactsheetMessage,
) -> Unit {
  match find_action_spec(factsheet, action.action_type) {
    None => issues.push(UnsupportedAction(action.action_type))
    Some(spec) => check_action_against_spec(issues, action, scope, spec)
  }
}

///|
fn numeric_id(value : String) -> Bool {
  if value.is_empty() {
    return false
  }
  for index in 0..<value.length() {
    let code = value.code_unit_at(index)
    if code < '0' || code > '9' {
      return false
    }
  }
  true
}

///|
fn check_action_ids(
  issues : Array[CapabilityIssue],
  action : VdaAction,
  factsheet : FactsheetMessage,
) -> Unit {
  if factsheet.protocol_limits.numerical_ids_only &&
    !numeric_id(action.action_id) {
    issues.push(NonNumericId("actionId", action.action_id))
  }
  for parameter in action.action_parameters {
    match find_action_spec(factsheet, action.action_type) {
      None => ()
      Some(spec) =>
        match find_parameter_spec(spec, parameter.key) {
          None => ()
          Some(definition) =>
            if !parameter_type_matches(parameter.value, definition.data_type) {
              ()
            }
        }
    }
  }
}

///|
pub fn FactsheetMessage::match_requirements(
  self : FactsheetMessage,
  requirements : CapabilityRequirements,
) -> CapabilityReport {
  let issues : Array[CapabilityIssue] = []
  match requirements.payload_mass_kg {
    Some(mass) if mass > self.type_specification.maximum_load_mass =>
      issues.push(
        PayloadTooHeavy(mass, self.type_specification.maximum_load_mass),
      )
    _ => ()
  }
  match requirements.load_type {
    Some(load_type) => {
      let found = self.load_specification.load_sets.exists(fn(set) {
        set.load_type == load_type
      })
      if !found {
        issues.push(UnsupportedLoadType(load_type))
      }
    }
    None => ()
  }
  match requirements.navigation_type {
    Some(navigation) =>
      if !self.type_specification.navigation_types.contains(navigation) {
        issues.push(UnsupportedNavigation(navigation))
      }
    None => ()
  }
  for zone_type in requirements.zone_types {
    if !self.type_specification.supported_zones.contains(zone_type) {
      issues.push(UnsupportedZone(zone_type))
    }
  }
  for required in requirements.actions {
    match find_action_spec(self, required.action_type) {
      None => issues.push(UnsupportedAction(required.action_type))
      Some(spec) => {
        if !spec.scopes.contains(required.scope) {
          issues.push(
            UnsupportedActionScope(required.action_type, required.scope),
          )
        }
        match required.blocking_type {
          Some(blocking) =>
            if !spec.blocking_types.is_empty() &&
              !spec.blocking_types.contains(blocking) {
              issues.push(
                UnsupportedBlockingType(required.action_type, blocking),
              )
            }
          None => ()
        }
      }
    }
  }
  { issues, }
}

///|
pub fn FactsheetMessage::check_order(
  self : FactsheetMessage,
  order : VdaOrder,
) -> CapabilityReport {
  let issues : Array[CapabilityIssue] = []
  let limits = self.protocol_limits
  match limits.maximum_order_nodes {
    Some(max) if order.nodes.length() > max.reinterpret_as_int() =>
      issues.push(OrderLimitExceeded("order.nodes", max, order.nodes.length()))
    _ => ()
  }
  match limits.maximum_order_edges {
    Some(max) if order.edges.length() > max.reinterpret_as_int() =>
      issues.push(OrderLimitExceeded("order.edges", max, order.edges.length()))
    _ => ()
  }
  if limits.numerical_ids_only && !numeric_id(order.order_id) {
    issues.push(NonNumericId("orderId", order.order_id))
  }
  for node in order.nodes {
    if limits.numerical_ids_only && !numeric_id(node.node_id) {
      issues.push(NonNumericId("nodeId", node.node_id))
    }
    for action in node.actions {
      check_action_ids(issues, action, self)
      check_feature_action(issues, action, Node, self)
    }
  }
  for edge in order.edges {
    if limits.numerical_ids_only && !numeric_id(edge.edge_id) {
      issues.push(NonNumericId("edgeId", edge.edge_id))
    }
    for action in edge.actions {
      check_action_ids(issues, action, self)
      check_feature_action(issues, action, Edge, self)
    }
  }
  { issues, }
}

///|
pub fn FactsheetMessage::check_instant_actions(
  self : FactsheetMessage,
  message : InstantActionsMessage,
) -> CapabilityReport {
  let issues : Array[CapabilityIssue] = []
  match self.protocol_limits.maximum_instant_actions {
    Some(max) if message.actions.length() > max.reinterpret_as_int() =>
      issues.push(
        OrderLimitExceeded("instantActions", max, message.actions.length()),
      )
    _ => ()
  }
  for action in message.actions {
    check_action_ids(issues, action, self)
    check_feature_action(issues, action, Instant, self)
  }
  { issues, }
}
