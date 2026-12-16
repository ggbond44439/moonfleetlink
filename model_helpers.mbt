///|
fn model_field(value : Json, name : String) -> Json raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    Some(field) => field
    None => refuse(MissingField(name))
  }
}

///|
fn model_required_string(
  value : Json,
  name : String,
) -> String raise VdaFailure {
  match model_field(value, name) {
    Json::String(text) => text
    _ => refuse(InvalidField(name))
  }
}

///|
fn model_required_nonempty_string(
  value : Json,
  name : String,
) -> String raise VdaFailure {
  let text = model_required_string(value, name)
  if text.is_empty() {
    refuse(InvalidField(name))
  }
  text
}

///|
fn model_optional_string(
  value : Json,
  name : String,
) -> String? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => None
    Some(Json::String(text)) => Some(text)
    Some(_) => refuse(InvalidField(name))
  }
}

///|
fn model_required_bool(value : Json, name : String) -> Bool raise VdaFailure {
  match model_field(value, name) {
    Json::True => true
    Json::False => false
    _ => refuse(InvalidField(name))
  }
}

///|
fn model_optional_bool(value : Json, name : String) -> Bool? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => None
    Some(Json::True) => Some(true)
    Some(Json::False) => Some(false)
    Some(_) => refuse(InvalidField(name))
  }
}

///|
fn model_uint32(field : Json, name : String) -> UInt32 raise VdaFailure {
  let parsed : UInt32 = @json.from_json(field) catch {
    _ => refuse(InvalidField(name))
  }
  parsed
}

///|
fn model_required_uint32(
  value : Json,
  name : String,
) -> UInt32 raise VdaFailure {
  model_uint32(model_field(value, name), name)
}

///|
fn model_optional_uint32(
  value : Json,
  name : String,
) -> UInt32? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => None
    Some(field) => Some(model_uint32(field, name))
  }
}

///|
fn model_required_number(
  value : Json,
  name : String,
) -> Double raise VdaFailure {
  match model_field(value, name) {
    Json::Number(number, ..) => number
    _ => refuse(InvalidField(name))
  }
}

///|
fn model_optional_number(
  value : Json,
  name : String,
) -> Double? raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => None
    Some(Json::Number(number, ..)) => Some(number)
    Some(_) => refuse(InvalidField(name))
  }
}

///|
fn model_required_nonnegative_number(
  value : Json,
  name : String,
) -> Double raise VdaFailure {
  let number = model_required_number(value, name)
  if number < 0.0 {
    refuse(InvalidField(name))
  }
  number
}

///|
fn model_optional_nonnegative_number(
  value : Json,
  name : String,
) -> Double? raise VdaFailure {
  match model_optional_number(value, name) {
    Some(number) if number >= 0.0 => Some(number)
    Some(_) => refuse(InvalidField(name))
    None => None
  }
}

///|
fn model_required_array(
  value : Json,
  name : String,
) -> Array[Json] raise VdaFailure {
  match model_field(value, name) {
    Json::Array(items) => items
    _ => refuse(InvalidField(name))
  }
}

///|
fn model_optional_array(
  value : Json,
  name : String,
) -> Array[Json] raise VdaFailure {
  let fields = match value {
    Json::Object(fields) => fields
    _ => refuse(InvalidField("object"))
  }
  match fields.get(name) {
    None | Some(Json::Null) => []
    Some(Json::Array(items)) => items
    Some(_) => refuse(InvalidField(name))
  }
}

///|
fn number_json(value : Double) -> Json {
  Json::number(value)
}
