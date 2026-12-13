///|
fn main {
  let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
  let version = @moonfleetlink.VdaVersion::current()
  let order_route = @moonfleetlink.TopicRoute::from_version(
    version,
    identity,
    @moonfleetlink.MessageTopic::Order,
  ).unwrap()
  let state_route = @moonfleetlink.TopicRoute::from_version(
    version,
    identity,
    @moonfleetlink.MessageTopic::State,
  ).unwrap()
  println("order_topic=\{order_route.to_string()}")
  println("state_topic=\{state_route.to_string()}")
  let sequence = @moonfleetlink.HeaderSequence::new()
  println(
    "order_ids=\{sequence.next(order_route)},\{sequence.next(order_route)} state_ids=\{sequence.next(state_route)},\{sequence.next(state_route)}",
  )
  let header = @moonfleetlink.ProtocolHeader::new(
    4U, "2026-12-13T01:02:03.004Z", version, identity,
  ).unwrap()
  let validation = header.validate_for_topic(order_route)
  println(
    "identity=\{header.identity.manufacturer}/\{header.identity.serial_number} topic_valid=\{validation == Ok(())}",
  )
}
