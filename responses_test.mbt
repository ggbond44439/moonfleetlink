///|
fn responses_json(responses : String) -> Json raise {
  @json.parse(
    "{\"headerId\":21,\"timestamp\":\"2026-12-16T12:00:00.000Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\",\"responses\":[\{responses}]}",
    max_nesting_depth=128,
  ) catch {
    _ => fail("responses test JSON is invalid")
  }
}

///|
test "response messages round-trip grants queues revocations and rejections" {
  let message = @moonfleetlink.ResponsesMessage::from_json(
    responses_json(
      "{\"requestId\":\"r1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"2026-12-16T12:01:00.000Z\"},{\"requestId\":\"r2\",\"grantType\":\"QUEUED\"},{\"requestId\":\"r3\",\"grantType\":\"REJECTED\"},{\"requestId\":\"r4\",\"grantType\":\"REVOKED\"}",
    ),
  ).unwrap()
  assert_eq(message.responses.length(), 4)
  assert_eq(
    message.responses[0].grant_type,
    @moonfleetlink.ResponseGrantType::Granted,
  )
  assert_eq(message.responses[0].lease_expiry, Some("2026-12-16T12:01:00.000Z"))
  assert_eq(
    @moonfleetlink.ResponsesMessage::from_json(message.to_json()),
    Ok(message),
  )
}

///|
test "responses require unique ids and leases only on grants" {
  assert_eq(
    @moonfleetlink.ResponsesMessage::from_json(responses_json("")),
    Err(@moonfleetlink.VdaError::InvalidField("responses")),
  )
  assert_eq(
    @moonfleetlink.ResponsesMessage::from_json(
      responses_json(
        "{\"requestId\":\"r1\",\"grantType\":\"QUEUED\"},{\"requestId\":\"r1\",\"grantType\":\"REVOKED\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("requestId")),
  )
  assert_eq(
    @moonfleetlink.ResponsesMessage::from_json(
      responses_json(
        "{\"requestId\":\"r1\",\"grantType\":\"REJECTED\",\"leaseExpiry\":\"2026-12-16T12:01:00.000Z\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("leaseExpiry")),
  )
  assert_eq(
    @moonfleetlink.ResponsesMessage::from_json(
      responses_json(
        "{\"requestId\":\"r1\",\"grantType\":\"GRANTED\",\"leaseExpiry\":\"next minute\"}",
      ),
    ),
    Err(@moonfleetlink.VdaError::InvalidField("leaseExpiry")),
  )
}

///|
test "request tracker correlates queued granted extended and revoked decisions" {
  let tracker = @moonfleetlink.RequestTracker::new()
  assert_eq(tracker.register("r1"), Ok(()))
  assert_eq(tracker.status("r1"), Some(@moonfleetlink.RequestStatus::Requested))
  let queued = tracker
    .apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Queued,
        lease_expiry: None,
      },
      "2026-12-16T12:00:00.000Z",
    )
    .unwrap()
  assert_eq(queued.outcome, @moonfleetlink.RequestOutcomeKind::Queued)
  let granted = tracker
    .apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Granted,
        lease_expiry: Some("2026-12-16T12:01:00.000Z"),
      },
      "2026-12-16T12:00:00.000Z",
    )
    .unwrap()
  assert_eq(granted.outcome, @moonfleetlink.RequestOutcomeKind::Granted)
  let extended = tracker
    .apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Granted,
        lease_expiry: Some("2026-12-16T12:02:00.000Z"),
      },
      "2026-12-16T12:00:10.000Z",
    )
    .unwrap()
  assert_eq(extended.outcome, @moonfleetlink.RequestOutcomeKind::LeaseExtended)
  let revoked = tracker
    .apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Revoked,
        lease_expiry: None,
      },
      "2026-12-16T12:00:20.000Z",
    )
    .unwrap()
  assert_eq(revoked.outcome, @moonfleetlink.RequestOutcomeKind::Revoked)
  assert_eq(tracker.status("r1"), Some(@moonfleetlink.RequestStatus::Revoked))
}

///|
test "request tracker rejects expired and non-extending leases" {
  let tracker = @moonfleetlink.RequestTracker::new()
  ignore(tracker.register("r1"))
  assert_eq(
    tracker.apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Granted,
        lease_expiry: Some("2026-12-16T12:00:00.000Z"),
      },
      "2026-12-16T12:00:00.000Z",
    ),
    Err(
      @moonfleetlink.RequestCorrelationError::LeaseExpired(
        "r1", "2026-12-16T12:00:00.000Z",
      ),
    ),
  )
  ignore(
    tracker.apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Granted,
        lease_expiry: Some("2026-12-16T12:05:00.000Z"),
      },
      "2026-12-16T12:00:00.000Z",
    ),
  )
  assert_eq(
    tracker.apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Granted,
        lease_expiry: Some("2026-12-16T12:04:00.000Z"),
      },
      "2026-12-16T12:00:10.000Z",
    ),
    Err(
      @moonfleetlink.RequestCorrelationError::LeaseNotExtended(
        "r1", "2026-12-16T12:05:00.000Z", "2026-12-16T12:04:00.000Z",
      ),
    ),
  )
}

///|
test "granted leases expire and terminal requests can be removed" {
  let tracker = @moonfleetlink.RequestTracker::new()
  ignore(tracker.register("r1"))
  ignore(
    tracker.apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Granted,
        lease_expiry: Some("2026-12-16T12:01:00.000Z"),
      },
      "2026-12-16T12:00:00.000Z",
    ),
  )
  assert_eq(tracker.expire_leases("2026-12-16T12:00:30.000Z"), Ok([]))
  assert_eq(tracker.expire_leases("2026-12-16T12:01:00.000Z"), Ok(["r1"]))
  assert_eq(tracker.status("r1"), Some(@moonfleetlink.RequestStatus::Expired))
  assert_true(tracker.complete("r1"))
  assert_eq(tracker.tracked_count(), 0)
  assert_false(tracker.complete("r1"))
}

///|
test "rejected and unknown responses update or preserve tracker state safely" {
  let tracker = @moonfleetlink.RequestTracker::new()
  ignore(tracker.register("r1"))
  let rejected = tracker
    .apply_response(
      {
        request_id: "r1",
        grant_type: @moonfleetlink.ResponseGrantType::Rejected,
        lease_expiry: None,
      },
      "2026-12-16T12:00:00.000Z",
    )
    .unwrap()
  assert_eq(rejected.outcome, @moonfleetlink.RequestOutcomeKind::Rejected)
  assert_eq(tracker.status("r1"), None)
  assert_eq(
    tracker.apply_response(
      {
        request_id: "missing",
        grant_type: @moonfleetlink.ResponseGrantType::Queued,
        lease_expiry: None,
      },
      "2026-12-16T12:00:00.000Z",
    ),
    Err(@moonfleetlink.RequestCorrelationError::UnknownRequest("missing")),
  )
}

///|
test "request tracker applies response batches with a validated timestamp" {
  let tracker = @moonfleetlink.RequestTracker::new()
  ignore(tracker.register("r1"))
  ignore(tracker.register("r2"))
  let message = @moonfleetlink.ResponsesMessage::from_json(
    responses_json(
      "{\"requestId\":\"r1\",\"grantType\":\"QUEUED\"},{\"requestId\":\"r2\",\"grantType\":\"GRANTED\"}",
    ),
  ).unwrap()
  assert_eq(
    tracker.apply_message(message, "not-a-time"),
    Err(@moonfleetlink.RequestCorrelationError::InvalidNowTimestamp),
  )
  let outcomes = tracker
    .apply_message(message, "2026-12-16T12:00:00.000Z")
    .unwrap()
  assert_eq(outcomes.length(), 2)
  assert_eq(tracker.status("r1"), Some(@moonfleetlink.RequestStatus::Queued))
  assert_eq(tracker.status("r2"), Some(@moonfleetlink.RequestStatus::Granted))
}
