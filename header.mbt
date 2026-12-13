///|
fn header_field(value : Json, name : String) -> Json raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("header"))
  }
  match fields.get(name) {
    Some(field) => field
    None => refuse(MissingField(name))
  }
}

///|
fn header_string(value : Json, name : String) -> String raise VdaFailure {
  match header_field(value, name) {
    Json::String(text) => text
    _ => refuse(InvalidField(name))
  }
}

///|
fn header_uint32(value : Json, name : String) -> UInt32 raise VdaFailure {
  let field = header_field(value, name)
  let parsed : UInt32 = @json.from_json(field) catch {
    _ => refuse(InvalidHeaderId)
  }
  parsed
}

///|
/// The common VDA 5050 message header fields. In wire JSON these fields are
/// placed directly on the message object, not nested under `header`.
#derive(Eq, @debug.Debug)
pub(all) struct ProtocolHeader {
  header_id : UInt32
  timestamp : String
  version : VdaVersion
  identity : RobotIdentity
}

///|
pub fn ProtocolHeader::new(
  header_id : UInt32,
  timestamp : String,
  version : VdaVersion,
  identity : RobotIdentity,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ProtocolHeader, VdaError] {
  if !version.is_supported() {
    return Err(UnsupportedVersion(version))
  }
  match validate_vda_timestamp(timestamp) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match validate_manufacturer(identity.manufacturer, limits~) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match validate_serial_number(identity.serial_number, limits~) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  Ok({ header_id, timestamp, version, identity, })
}

///|
pub fn ProtocolHeader::current(
  header_id : UInt32,
  timestamp : String,
  identity : RobotIdentity,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ProtocolHeader, VdaError] {
  ProtocolHeader::new(
    header_id,
    timestamp,
    VdaVersion::current(),
    identity,
    limits~,
  )
}

///|
pub fn ProtocolHeader::from_json(
  value : Json,
  limits~ : ProtocolLimits = ProtocolLimits::default(),
) -> Result[ProtocolHeader, VdaError] {
  vda_result(() => {
    let header_id = header_uint32(value, "headerId")
    let timestamp = header_string(value, "timestamp")
    let version_text = header_string(value, "version")
    let version = match VdaVersion::parse(version_text) {
      Ok(parsed) => parsed
      Err(error) => refuse(error)
    }
    if !version.is_supported() {
      refuse(UnsupportedVersion(version))
    }
    let manufacturer = header_string(value, "manufacturer")
    let serial_number = header_string(value, "serialNumber")
    match validate_vda_timestamp(timestamp) {
      Ok(_) => ()
      Err(error) => refuse(error)
    }
    let identity = match
      RobotIdentity::new(manufacturer, serial_number, limits~) {
      Ok(identity) => identity
      Err(error) => refuse(error)
    }
    { header_id, timestamp, version, identity, }
  })
}

///|
pub fn ProtocolHeader::to_json(self : ProtocolHeader) -> Json {
  Json::object({
    "headerId": @json.to_json(self.header_id),
    "timestamp": Json::string(self.timestamp),
    "version": Json::string(self.version.to_string()),
    "manufacturer": Json::string(self.identity.manufacturer),
    "serialNumber": Json::string(self.identity.serial_number),
  })
}

///|
pub fn ProtocolHeader::validate_for_topic(
  self : ProtocolHeader,
  route : TopicRoute,
) -> Result[Unit, VdaError] {
  if self.version.major != route.major_version {
    return Err(MajorVersionMismatch(route.major_version, self.version.major))
  }
  if self.identity.manufacturer != route.identity.manufacturer {
    return Err(
      IdentityMismatch(route.identity.manufacturer, self.identity.manufacturer),
    )
  }
  if self.identity.serial_number != route.identity.serial_number {
    return Err(
      IdentityMismatch(
        route.identity.serial_number,
        self.identity.serial_number,
      ),
    )
  }
  Ok(())
}

///|
/// Header IDs are maintained independently for every VDA 5050 topic.
#derive(Eq, @debug.Debug)
pub(all) struct HeaderSequence {
  mut next_ids : Map[String, UInt32]
}

///|
pub fn HeaderSequence::new() -> HeaderSequence {
  { next_ids: Map([]), }
}

///|
pub fn HeaderSequence::next(
  self : HeaderSequence,
  route : TopicRoute,
) -> UInt32 {
  let key = route.to_string()
  let current = match self.next_ids.get(key) {
    Some(value) => value
    None => 0U
  }
  self.next_ids.set(key, current + 1U)
  current
}

///|
pub fn HeaderSequence::current(
  self : HeaderSequence,
  route : TopicRoute,
) -> UInt32? {
  self.next_ids.get(route.to_string())
}

///|
pub fn HeaderSequence::tracked_topics(self : HeaderSequence) -> Int32 {
  self.next_ids.length()
}

///|
pub fn HeaderSequence::reset(self : HeaderSequence, route : TopicRoute) -> Unit {
  ignore(self.next_ids.remove(route.to_string()))
}
