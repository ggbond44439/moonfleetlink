///|
fn outcome_name(value : @moonfleetlink.RequestOutcomeKind) -> String {
  match value {
    @moonfleetlink.RequestOutcomeKind::Granted => "GRANTED"
    @moonfleetlink.RequestOutcomeKind::LeaseExtended => "LEASE_EXTENDED"
    @moonfleetlink.RequestOutcomeKind::Queued => "QUEUED"
    @moonfleetlink.RequestOutcomeKind::Revoked => "REVOKED"
    @moonfleetlink.RequestOutcomeKind::Expired => "EXPIRED"
    @moonfleetlink.RequestOutcomeKind::Rejected => "REJECTED"
  }
}

///|
fn main raise {
  let queued_json = @json.parse(
    "{\"headerId\":22,\"timestamp\":\"2026-12-16T12:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"zone-request-1\",\"grantType\":\"QUEUED\"}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded queued response is invalid")
  }
  let granted_json = @json.parse(
    "{\"headerId\":23,\"timestamp\":\"2026-12-16T12:00:01.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[{\"requestId\":\"zone-request-1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T12:05:00.000Z\"}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("embedded granted response is invalid")
  }
  let tracker = @moonfleetlink.RequestTracker::new()
  tracker.register("zone-request-1").unwrap()
  let queued = tracker
    .apply_message(
      @moonfleetlink.ResponsesMessage::from_json(queued_json).unwrap(),
      "2026-12-16T12:00:00.000Z",
    )
    .unwrap()
  let granted = tracker
    .apply_message(
      @moonfleetlink.ResponsesMessage::from_json(granted_json).unwrap(),
      "2026-12-16T12:00:01.000Z",
    )
    .unwrap()
  let expired = tracker.expire_leases("2026-12-16T12:05:00.000Z").unwrap()
  println(
    "queued=\{outcome_name(queued[0].outcome)} granted=\{outcome_name(granted[0].outcome)} expired=\{expired.length()} tracked=\{tracker.tracked_count()}",
  )
}
