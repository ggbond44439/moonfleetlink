///|
fn main raise {
  let coverage = @moonfleetlink.protocol_coverage()
  let order = @json.parse(
    "{\"headerId\":1,\"timestamp\":\"2026-12-16T16:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"orderId\":\"order-9\",\"orderUpdateId\":0,\"nodes\":[{\"nodeId\":\"n0\",\"sequenceId\":0,\"released\":true,\"actions\":[]}],\"edges\":[]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded conformance JSON is invalid")
  }
  let audit = @moonfleetlink.audit_protocol_message(
    @moonfleetlink.MessageTopic::Order,
    order,
  ).unwrap()
  println(
    "covered_topics=\{coverage.length()} audited_topic=\{audit.topic.name()} direction=\{audit.direction.name()} round_trip=\{audit.round_trip_equal} canonical_bytes=\{audit.canonical_json.length()}",
  )
}
