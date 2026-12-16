///|
/// The VDA 5050 release targeted by this module.
#derive(Eq, @debug.Debug)
pub(all) struct VdaVersion {
  major : UInt32
  minor : UInt32
  patch : UInt32
}

///|
pub fn VdaVersion::current() -> VdaVersion {
  { major: 3U, minor: 0U, patch: 1U, }
}

///|
fn decimal_component(text : String) -> UInt32? {
  if text.is_empty() {
    return None
  }
  if text.length() > 1 && text.code_unit_at(0) == '0' {
    return None
  }
  for index in 0..<text.length() {
    let code = text.code_unit_at(index)
    if code < '0' || code > '9' {
      return None
    }
  }
  let parsed = @string.parse_uint(text) catch { _ => return None }
  Some(parsed)
}

///|
pub fn VdaVersion::parse(text : String) -> Result[VdaVersion, VdaError] {
  let parts = text.split(".").collect()
  if parts.length() != 3 {
    return Err(InvalidVersion(text))
  }
  let major = match decimal_component(parts[0].to_owned()) {
    Some(value) => value
    None => return Err(InvalidVersion(text))
  }
  let minor = match decimal_component(parts[1].to_owned()) {
    Some(value) => value
    None => return Err(InvalidVersion(text))
  }
  let patch = match decimal_component(parts[2].to_owned()) {
    Some(value) => value
    None => return Err(InvalidVersion(text))
  }
  Ok({ major, minor, patch, })
}

///|
pub fn VdaVersion::to_string(self : VdaVersion) -> String {
  "\{self.major}.\{self.minor}.\{self.patch}"
}

///|
pub fn VdaVersion::major_topic(self : VdaVersion) -> String {
  "v\{self.major}"
}

///|
pub fn VdaVersion::is_supported(self : VdaVersion) -> Bool {
  self.major == 3U
}

///|
/// Parsing faults shared by the protocol header and MQTT topic layers.
#derive(Eq, @debug.Debug)
pub(all) enum VdaError {
  InvalidLimits(String)
  InvalidHeaderId
  InvalidTimestamp(String)
  InvalidVersion(String)
  UnsupportedVersion(VdaVersion)
  InvalidManufacturer(String)
  InvalidSerialNumber(String)
  InvalidInterfaceName(String)
  FieldTooLong(String, Int32, Int32)
  InvalidTopic(String)
  UnknownTopic(String)
  MissingField(String)
  InvalidField(String)
  IdentityMismatch(String, String)
  MajorVersionMismatch(UInt32, UInt32)
  InvalidGraph(String)
  DuplicateActionId(String)
  InvalidInstantAction(String)
}

///|
pub fn VdaError::message(self : VdaError) -> String {
  match self {
    InvalidLimits(name) => "invalid protocol limit '\{name}'"
    InvalidHeaderId => "headerId must be an unsigned 32-bit integer"
    InvalidTimestamp(value) =>
      "timestamp must use YYYY-MM-DDTHH:mm:ss.fffZ: '\{value}'"
    InvalidVersion(value) => "invalid VDA version '\{value}'"
    UnsupportedVersion(version) =>
      "unsupported VDA major version \{version.major}"
    InvalidManufacturer(value) => "invalid manufacturer '\{value}'"
    InvalidSerialNumber(value) => "invalid serial number '\{value}'"
    InvalidInterfaceName(value) => "invalid interface name '\{value}'"
    FieldTooLong(name, limit, actual) =>
      "\{name} exceeds limit: \{actual} > \{limit} bytes"
    InvalidTopic(value) => "invalid VDA 5050 topic '\{value}'"
    UnknownTopic(value) => "unknown VDA 5050 topic '\{value}'"
    MissingField(name) => "missing required field '\{name}'"
    InvalidField(name) => "invalid value for field '\{name}'"
    IdentityMismatch(expected, actual) =>
      "robot identity mismatch: expected '\{expected}', got '\{actual}'"
    MajorVersionMismatch(topic, header) =>
      "topic major version v\{topic} does not match header version \{header}"
    InvalidGraph(reason) => "invalid VDA 5050 order graph: \{reason}"
    DuplicateActionId(id) => "duplicate actionId '\{id}' in order"
    InvalidInstantAction(reason) => "invalid instant action: \{reason}"
  }
}

///|
priv suberror VdaFailure {
  Failure(VdaError)
}

///|
fn[T] vda_result(parse : () -> T raise VdaFailure) -> Result[T, VdaError] {
  Ok(parse()) catch {
    Failure(error) => Err(error)
  }
}

///|
fn[T] refuse(error : VdaError) -> T raise VdaFailure {
  raise Failure(error)
}

///|
/// Resource limits used while validating header and MQTT topic components.
#derive(Eq, @debug.Debug)
pub(all) struct ProtocolLimits {
  max_interface_bytes : Int32
  max_manufacturer_bytes : Int32
  max_serial_bytes : Int32
}

///|
pub fn ProtocolLimits::new(
  max_interface_bytes~ : Int32 = 128,
  max_manufacturer_bytes~ : Int32 = 128,
  max_serial_bytes~ : Int32 = 128,
) -> Result[ProtocolLimits, VdaError] {
  if max_interface_bytes <= 0 {
    return Err(InvalidLimits("max_interface_bytes"))
  }
  if max_manufacturer_bytes <= 0 {
    return Err(InvalidLimits("max_manufacturer_bytes"))
  }
  if max_serial_bytes <= 0 {
    return Err(InvalidLimits("max_serial_bytes"))
  }
  Ok({ max_interface_bytes, max_manufacturer_bytes, max_serial_bytes, })
}

///|
pub fn ProtocolLimits::default() -> ProtocolLimits {
  {
    max_interface_bytes: 128,
    max_manufacturer_bytes: 128,
    max_serial_bytes: 128,
  }
}

///|
fn utf8_size(text : String) -> Int32 {
  @utf8.encode(text).length()
}

///|
fn validate_field_size(
  name : String,
  value : String,
  limit : Int32,
) -> Unit raise VdaFailure {
  let size = utf8_size(value)
  if size > limit {
    refuse(FieldTooLong(name, limit, size))
  }
}

///|
fn ascii_digit(value : UInt16) -> Int32 {
  value.to_int() - '0'.to_int()
}

///|
fn parse_two_digits(text : String, offset : Int32) -> Int32 {
  let first = text.code_unit_at(offset)
  let second = text.code_unit_at(offset + 1)
  if first < '0' || first > '9' || second < '0' || second > '9' {
    -1
  } else {
    ascii_digit(first) * 10 + ascii_digit(second)
  }
}

///|
fn is_leap_year(year : Int32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Validates the VDA 5050 timestamp profile
/// `YYYY-MM-DDTHH:mm:ss.fffZ`.
pub fn validate_vda_timestamp(value : String) -> Result[Unit, VdaError] {
  if value.length() != 24 ||
    value.code_unit_at(4) != '-' ||
    value.code_unit_at(7) != '-' ||
    value.code_unit_at(10) != 'T' ||
    value.code_unit_at(13) != ':' ||
    value.code_unit_at(16) != ':' ||
    value.code_unit_at(19) != '.' ||
    value.code_unit_at(23) != 'Z' {
    return Err(InvalidTimestamp(value))
  }
  let year = parse_two_digits(value, 0) * 100 + parse_two_digits(value, 2)
  let month = parse_two_digits(value, 5)
  let day = parse_two_digits(value, 8)
  let hour = parse_two_digits(value, 11)
  let minute = parse_two_digits(value, 14)
  let second = parse_two_digits(value, 17)
  for offset in [20, 21, 22] {
    let code = value.code_unit_at(offset)
    if code < '0' || code > '9' {
      return Err(InvalidTimestamp(value))
    }
  }
  if year < 0 ||
    month < 1 ||
    day < 1 ||
    day > days_in_month(year, month) ||
    hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 59 {
    return Err(InvalidTimestamp(value))
  }
  Ok(())
}

///|
/// Converts a validated VDA 5050 UTC timestamp to Unix epoch milliseconds.
/// The strict `YYYY-MM-DDTHH:mm:ss.fffZ` profile makes deterministic duration
/// calculations possible without relying on a host clock API.
pub fn vda_timestamp_to_unix_ms(value : String) -> Result[Int64, VdaError] {
  match validate_vda_timestamp(value) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let year = parse_two_digits(value, 0) * 100 + parse_two_digits(value, 2)
  let month = parse_two_digits(value, 5)
  let day = parse_two_digits(value, 8)
  let hour = parse_two_digits(value, 11)
  let minute = parse_two_digits(value, 14)
  let second = parse_two_digits(value, 17)
  let millis = ascii_digit(value.code_unit_at(20)) * 100 +
    ascii_digit(value.code_unit_at(21)) * 10 +
    ascii_digit(value.code_unit_at(22))
  let mut days : Int64 = 0
  if year >= 1970 {
    for current in 1970..<year {
      if is_leap_year(current) {
        days = days + 366
      } else {
        days = days + 365
      }
    }
  } else {
    for current in year..<1970 {
      if is_leap_year(current) {
        days = days - 366
      } else {
        days = days - 365
      }
    }
  }
  for current in 1..<month {
    days = days + days_in_month(year, current).to_int64()
  }
  days = days + (day - 1).to_int64()
  let seconds = days * 86_400L +
    hour.to_int64() * 3_600L +
    minute.to_int64() * 60L +
    second.to_int64()
  Ok(seconds * 1_000L + millis.to_int64())
}
