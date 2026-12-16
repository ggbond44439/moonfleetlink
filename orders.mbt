///|
fn validate_action_parameters(action : VdaAction) -> Unit raise VdaFailure {
  let seen : Map[String, Unit] = Map([])
  for parameter in action.action_parameters {
    if parameter.key.is_empty() {
      refuse(InvalidField("actionParameters"))
    }
    if parameter.value is Json::Null {
      refuse(InvalidField("actionParameters"))
    }
    if seen.contains(parameter.key) {
      refuse(InvalidField("actionParameters"))
    }
    seen.set(parameter.key, ())
  }
}

///|
fn validate_order_actions(
  actions : Array[VdaAction],
  seen_ids : Map[String, Unit],
) -> Unit raise VdaFailure {
  for action in actions {
    if action.action_id.is_empty() || action.action_type.is_empty() {
      refuse(InvalidField("actions"))
    }
    if seen_ids.contains(action.action_id) {
      refuse(DuplicateActionId(action.action_id))
    }
    seen_ids.set(action.action_id, ())
    validate_action_parameters(action)
  }
}

///|
fn validate_order_graph(order : VdaOrder) -> Unit raise VdaFailure {
  if order.order_id.is_empty() {
    refuse(InvalidField("orderId"))
  }
  if order.nodes.is_empty() {
    refuse(InvalidGraph("an order requires at least one node"))
  }
  let node_count = order.nodes.length()
  let edge_count = order.edges.length()
  if edge_count != node_count && edge_count != node_count - 1 {
    refuse(InvalidGraph("nodes and edges must alternate"))
  }
  let first_node_sequence = order.nodes[0].sequence_id
  if order.order_update_id == 0U && first_node_sequence != 0U {
    refuse(InvalidGraph("node sequenceId must be 0, 2, 4, ..."))
  }
  let action_ids : Map[String, Unit] = Map([])
  let mut horizon_seen = false
  for index in 0..<node_count {
    let node = order.nodes[index]
    let expected_node_sequence : UInt32 = first_node_sequence +
      (index * 2).reinterpret_as_uint()
    if node.sequence_id != expected_node_sequence {
      refuse(InvalidGraph("node sequenceId values must increase by 2"))
    }
    if index == 0 && !node.released {
      refuse(InvalidGraph("the first node must be released"))
    }
    if node.released {
      if horizon_seen {
        refuse(InvalidGraph("released items cannot follow the horizon"))
      }
    } else {
      horizon_seen = true
    }
    validate_order_actions(node.actions, action_ids)
    if index < edge_count {
      let edge = order.edges[index]
      let expected_edge_sequence : UInt32 = first_node_sequence +
        (index * 2 + 1).reinterpret_as_uint()
      if edge.sequence_id != expected_edge_sequence {
        refuse(InvalidGraph("edge sequenceId must follow its preceding node"))
      }
      if edge.released {
        if horizon_seen {
          refuse(InvalidGraph("released items cannot follow the horizon"))
        }
        if index + 1 < node_count && !order.nodes[index + 1].released {
          refuse(InvalidGraph("a released edge must lead to a released node"))
        }
      } else {
        horizon_seen = true
      }
      validate_order_actions(edge.actions, action_ids)
    }
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VdaOrder {
  header : ProtocolHeader
  order_id : String
  order_update_id : UInt32
  order_description : String?
  nodes : Array[OrderNode]
  edges : Array[OrderEdge]
}

///|
pub fn VdaOrder::new(
  header : ProtocolHeader,
  order_id : String,
  order_update_id : UInt32,
  order_description : String?,
  nodes : Array[OrderNode],
  edges : Array[OrderEdge],
) -> Result[VdaOrder, VdaError] {
  vda_result(() => {
    let order = {
      header,
      order_id,
      order_update_id,
      order_description,
      nodes,
      edges,
    }
    validate_order_graph(order)
    order
  })
}

///|
fn parse_order(
  value : Json,
  limits : ProtocolLimits,
) -> VdaOrder raise VdaFailure {
  let header = match ProtocolHeader::from_json(value, limits~) {
    Ok(header) => header
    Err(error) => refuse(error)
  }
  let order_id = model_required_nonempty_string(value, "orderId")
  let order_update_id = model_required_uint32(value, "orderUpdateId")
  let order_description = model_optional_string(value, "orderDescription")
  let nodes = []
  for item in model_required_array(value, "nodes") {
    nodes.push(parse_order_node(item))
  }
  let edges = []
  for item in model_required_array(value, "edges") {
    edges.push(parse_order_edge(item))
  }
  let order = {
    header,
    order_id,
    order_update_id,
    order_description,
    nodes,
    edges,
  }
  validate_order_graph(order)
  order
}

///|
pub fn VdaOrder::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[VdaOrder, VdaError] {
  vda_result(() => parse_order(value, limits))
}

///|
pub fn VdaOrder::to_json(self : VdaOrder) -> Json {
  let fields = match self.header.to_json() {
    Json::Object(fields) => fields
    _ => Map([])
  }
  fields.set("orderId", Json::string(self.order_id))
  fields.set("orderUpdateId", @json.to_json(self.order_update_id))
  match self.order_description {
    Some(value) => fields.set("orderDescription", Json::string(value))
    None => ()
  }
  fields.set("nodes", Json::array(self.nodes.map(fn(node) { node.to_json() })))
  fields.set("edges", Json::array(self.edges.map(fn(edge) { edge.to_json() })))
  Json::object(fields)
}

///|
pub fn VdaOrder::validate(self : VdaOrder) -> Result[Unit, VdaError] {
  vda_result(() => validate_order_graph(self))
}

///|
pub fn VdaOrder::base_end_sequence(self : VdaOrder) -> UInt32? {
  let mut last = None
  for node in self.nodes {
    if node.released {
      last = Some(node.sequence_id)
    }
  }
  for edge in self.edges {
    if edge.released {
      let current = edge.sequence_id
      match last {
        Some(previous) if previous > current => ()
        _ => last = Some(current)
      }
    }
  }
  last
}
