///|
#derive(Eq, @debug.Debug)
pub(all) enum OrderLifecycleState {
  Idle
  Active
  Completed
  Canceled
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum OrderLifecycleError {
  ActiveOrderConflict(String)
  NewOrderUpdateMustBeZero(UInt32)
  DuplicateUpdate(String, UInt32)
  DeprecatedUpdate(String, UInt32, UInt32)
  NonSequentialUpdate(String, UInt32, UInt32)
  UpdateFollowingCancel(String)
  DecisionPointMismatch(String, UInt32)
  DecisionPointChanged(String, UInt32)
  NoActiveOrder
  NoOrderToCancel
  CancelOrderMismatch(String, String)
  CompletionOrderMismatch(String, String)
}

///|
pub fn OrderLifecycleError::reason_code(self : OrderLifecycleError) -> String {
  match self {
    ActiveOrderConflict(_) => "ORDER_REJECTED"
    NewOrderUpdateMustBeZero(_) => "ORDER_UPDATE_ID_INVALID"
    DuplicateUpdate(_, _) => "ORDER_UPDATE_REDUNDANT"
    DeprecatedUpdate(_, _, _) => "ORDER_UPDATE_DEPRECATED"
    NonSequentialUpdate(_, _, _) => "ORDER_UPDATE_ID_INVALID"
    UpdateFollowingCancel(_) => "ORDER_UPDATE_FOLLOWING_CANCEL"
    DecisionPointMismatch(_, _) => "ORDER_UPDATE_DECISION_POINT_MISMATCH"
    DecisionPointChanged(_, _) => "ORDER_UPDATE_DECISION_POINT_CHANGED"
    NoActiveOrder => "NO_ACTIVE_ORDER"
    NoOrderToCancel => "NO_ORDER_TO_CANCEL"
    CancelOrderMismatch(_, _) => "CANCEL_ORDER_ID_MISMATCH"
    CompletionOrderMismatch(_, _) => "ACTIVE_ORDER_MISMATCH"
  }
}

///|
pub fn OrderLifecycleError::message(self : OrderLifecycleError) -> String {
  match self {
    ActiveOrderConflict(order_id) =>
      "cannot replace active order '\{order_id}' with a different order"
    NewOrderUpdateMustBeZero(update_id) =>
      "a new order must use orderUpdateId 0, got \{update_id}"
    DuplicateUpdate(order_id, update_id) =>
      "order '\{order_id}' update \{update_id} is already active"
    DeprecatedUpdate(order_id, received, current) =>
      "order '\{order_id}' update \{received} is older than \{current}"
    NonSequentialUpdate(order_id, expected, received) =>
      "order '\{order_id}' update must be \{expected}, got \{received}"
    UpdateFollowingCancel(order_id) =>
      "order '\{order_id}' cannot be updated after cancellation"
    DecisionPointMismatch(order_id, sequence_id) =>
      "order '\{order_id}' update must start at decision sequence \{sequence_id}"
    DecisionPointChanged(node_id, sequence_id) =>
      "decision node '\{node_id}' at sequence \{sequence_id} was modified"
    NoActiveOrder => "there is no active order"
    NoOrderToCancel => "there is no order to cancel"
    CancelOrderMismatch(expected, actual) =>
      "cannot cancel order '\{actual}'; active order is '\{expected}'"
    CompletionOrderMismatch(expected, actual) =>
      "cannot complete order '\{actual}'; active order is '\{expected}'"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct OrderAcceptance {
  order_id : String
  previous_update_id : UInt32?
  accepted_update_id : UInt32
  decision_node_id : String
  decision_sequence_id : UInt32
  replaced_horizon : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct OrderCancellation {
  order_id : String
  kept_update_id : UInt32
  decision_node_id : String
  decision_sequence_id : UInt32
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct OrderLifecycle {
  mut state : OrderLifecycleState
  mut current_order : VdaOrder?
  mut last_order_id : String?
  mut last_update_id : UInt32?
  mut last_canceled_order_id : String?
  mut current_decision_point : OrderNode?
}

///|
pub fn OrderLifecycle::new() -> OrderLifecycle {
  {
    state: Idle,
    current_order: None,
    last_order_id: None,
    last_update_id: None,
    last_canceled_order_id: None,
    current_decision_point: None,
  }
}

///|
fn last_released_node(order : VdaOrder) -> OrderNode? {
  let mut last = None
  for node in order.nodes {
    if node.released {
      last = Some(node)
    }
  }
  last
}

///|
fn OrderLifecycle::validate_order_transition_base(
  self : OrderLifecycle,
  order : VdaOrder,
) -> Result[OrderNode, OrderLifecycleError] {
  let expected_node = match self.current_decision_point {
    Some(node) => node
    None => return Err(NoActiveOrder)
  }
  let first = order.nodes[0]
  if first.node_id != expected_node.node_id ||
    first.sequence_id != expected_node.sequence_id {
    return Err(DecisionPointMismatch(order.order_id, expected_node.sequence_id))
  }
  if first != expected_node {
    return Err(
      DecisionPointChanged(expected_node.node_id, expected_node.sequence_id),
    )
  }
  match last_released_node(order) {
    Some(node) => Ok(node)
    None => Err(OrderLifecycleError::UpdateFollowingCancel(order.order_id))
  }
}

///|
pub fn OrderLifecycle::accept(
  self : OrderLifecycle,
  order : VdaOrder,
) -> Result[OrderAcceptance, OrderLifecycleError] {
  match order.validate() {
    Ok(_) => ()
    Err(_) => return Err(DecisionPointChanged(order.order_id, 0U))
  }
  match self.state {
    Active =>
      match self.last_order_id {
        Some(order_id) if order_id == order.order_id =>
          match self.last_update_id {
            Some(current_update) => {
              if order.order_update_id < current_update {
                return Err(
                  DeprecatedUpdate(
                    order.order_id,
                    order.order_update_id,
                    current_update,
                  ),
                )
              }
              if order.order_update_id == current_update {
                return Err(
                  DuplicateUpdate(order.order_id, order.order_update_id),
                )
              }
              let expected = current_update + 1U
              if order.order_update_id != expected {
                return Err(
                  NonSequentialUpdate(
                    order.order_id,
                    expected,
                    order.order_update_id,
                  ),
                )
              }
              let decision = match self.validate_order_transition_base(order) {
                Ok(node) => node
                Err(error) => return Err(error)
              }
              let acceptance = {
                order_id: order.order_id,
                previous_update_id: Some(current_update),
                accepted_update_id: order.order_update_id,
                decision_node_id: decision.node_id,
                decision_sequence_id: decision.sequence_id,
                replaced_horizon: true,
              }
              self.last_update_id = Some(order.order_update_id)
              self.current_decision_point = Some(decision)
              self.current_order = Some(order)
              Ok(acceptance)
            }
            None => Err(NoActiveOrder)
          }
        Some(active) => Err(ActiveOrderConflict(active))
        None => Err(NoActiveOrder)
      }
    Completed | Canceled | Idle => {
      match self.last_canceled_order_id {
        Some(canceled) if canceled == order.order_id &&
          order.order_update_id > 0U =>
          return Err(UpdateFollowingCancel(order.order_id))
        _ => ()
      }
      if order.order_update_id != 0U {
        return Err(NewOrderUpdateMustBeZero(order.order_update_id))
      }
      let decision = match last_released_node(order) {
        Some(node) => node
        None => return Err(NoActiveOrder)
      }
      let acceptance = {
        order_id: order.order_id,
        previous_update_id: None,
        accepted_update_id: 0U,
        decision_node_id: decision.node_id,
        decision_sequence_id: decision.sequence_id,
        replaced_horizon: false,
      }
      self.state = Active
      self.last_order_id = Some(order.order_id)
      self.last_update_id = Some(0U)
      self.current_decision_point = Some(decision)
      self.current_order = Some(order)
      Ok(acceptance)
    }
  }
}

///|
pub fn OrderLifecycle::complete(
  self : OrderLifecycle,
  order_id : String,
) -> Result[Unit, OrderLifecycleError] {
  if self.state != Active {
    return Err(NoActiveOrder)
  }
  match self.last_order_id {
    Some(active) if active == order_id => {
      self.state = Completed
      self.current_order = None
      Ok(())
    }
    Some(active) => Err(CompletionOrderMismatch(active, order_id))
    None => Err(NoActiveOrder)
  }
}

///|
pub fn OrderLifecycle::cancel(
  self : OrderLifecycle,
  expected_order_id : String?,
) -> Result[OrderCancellation, OrderLifecycleError] {
  if self.state != Active {
    return Err(NoOrderToCancel)
  }
  let active = match self.last_order_id {
    Some(order_id) => order_id
    None => return Err(NoOrderToCancel)
  }
  match expected_order_id {
    Some(requested) if requested != active =>
      return Err(CancelOrderMismatch(active, requested))
    _ => ()
  }
  let update_id = self.last_update_id.unwrap_or(0U)
  let decision = match self.current_decision_point {
    Some(node) => node
    None => return Err(NoOrderToCancel)
  }
  let cancellation = {
    order_id: active,
    kept_update_id: update_id,
    decision_node_id: decision.node_id,
    decision_sequence_id: decision.sequence_id,
  }
  self.state = Canceled
  self.current_order = None
  self.current_decision_point = None
  self.last_canceled_order_id = Some(active)
  Ok(cancellation)
}

///|
pub fn OrderLifecycle::current_order(self : OrderLifecycle) -> VdaOrder? {
  self.current_order
}

///|
pub fn OrderLifecycle::decision_point(self : OrderLifecycle) -> OrderNode? {
  self.current_decision_point
}

///|
pub fn OrderLifecycle::state(self : OrderLifecycle) -> OrderLifecycleState {
  self.state
}
