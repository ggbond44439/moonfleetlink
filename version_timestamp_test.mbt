///|
test "current version targets VDA 5050 3.0.1" {
  let version = @moonfleetlink.VdaVersion::current()
  assert_eq(version.major, 3U)
  assert_eq(version.minor, 0U)
  assert_eq(version.patch, 1U)
  assert_eq(version.to_string(), "3.0.1")
  assert_eq(version.major_topic(), "v3")
  assert_true(version.is_supported())
}

///|
test "version parser requires three canonical decimal components" {
  assert_eq(
    @moonfleetlink.VdaVersion::parse("3.0.1"),
    Ok({ major: 3U, minor: 0U, patch: 1U, }),
  )
  assert_eq(
    @moonfleetlink.VdaVersion::parse("3.1.0"),
    Ok({ major: 3U, minor: 1U, patch: 0U, }),
  )
  for
    invalid in [
      "", "3", "3.0", "3.0.1.0", "03.0.1", "3.00.1", "3..1", "3.0.-1", "3.x.1",
    ] {
    assert_eq(
      @moonfleetlink.VdaVersion::parse(invalid),
      Err(@moonfleetlink.VdaError::InvalidVersion(invalid)),
    )
  }
}

///|
test "version support is fail closed by major version" {
  let legacy = @moonfleetlink.VdaVersion::parse("2.1.0").unwrap()
  let current = @moonfleetlink.VdaVersion::parse("3.2.5").unwrap()
  assert_false(legacy.is_supported())
  assert_true(current.is_supported())
}

///|
test "VDA timestamp accepts leap day and millisecond precision" {
  assert_eq(
    @moonfleetlink.validate_vda_timestamp("2024-02-29T23:59:59.999Z"),
    Ok(()),
  )
  assert_eq(
    @moonfleetlink.validate_vda_timestamp("2017-04-15T11:40:03.123Z"),
    Ok(()),
  )
}

///|
test "VDA timestamp rejects calendar and formatting errors" {
  for
    invalid in [
      "2023-02-29T00:00:00.000Z", "2024-13-01T00:00:00.000Z", "2024-04-31T00:00:00.000Z",
      "2024-01-01T24:00:00.000Z", "2024-01-01T00:60:00.000Z", "2024-01-01T00:00:60.000Z",
      "2024-01-01T00:00:00Z", "2024-01-01T00:00:00.000+08:00", "2024-01-01t00:00:00.000Z",
      "2024-01-01T00:00:00.00aZ",
    ] {
    assert_eq(
      @moonfleetlink.validate_vda_timestamp(invalid),
      Err(@moonfleetlink.VdaError::InvalidTimestamp(invalid)),
    )
  }
}

///|
test "protocol limits reject non-positive dimensions" {
  assert_eq(
    @moonfleetlink.ProtocolLimits::new(max_interface_bytes=0),
    Err(@moonfleetlink.VdaError::InvalidLimits("max_interface_bytes")),
  )
  assert_eq(
    @moonfleetlink.ProtocolLimits::new(max_manufacturer_bytes=-1),
    Err(@moonfleetlink.VdaError::InvalidLimits("max_manufacturer_bytes")),
  )
  assert_eq(
    @moonfleetlink.ProtocolLimits::new(max_serial_bytes=0),
    Err(@moonfleetlink.VdaError::InvalidLimits("max_serial_bytes")),
  )
}
