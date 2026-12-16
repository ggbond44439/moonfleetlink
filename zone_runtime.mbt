///|
#derive(Eq, @debug.Debug)
pub(all) enum ZoneRuntimeError {
  InvalidZoneSet(VdaError)
  ZoneSetNotFound(String, String)
}

///|
pub fn ZoneRuntimeError::message(self : ZoneRuntimeError) -> String {
  match self {
    InvalidZoneSet(error) => error.message()
    ZoneSetNotFound(map_id, zone_set_id) =>
      "zone set '\{zone_set_id}' is not installed for map '\{map_id}'"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneHit {
  zone_id : String
  zone_type : ZoneType
  priority_factor : Double?
  penalty_factor : Double?
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ZoneActionPhase {
  Entry
  During
  Exit
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneActionPlan {
  zone_id : String
  phase : ZoneActionPhase
  actions : Array[ZoneAction]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ZoneRuntime {
  mut installed : Array[ZoneSet]
  mut active : Map[String, ZoneSet]
}

///|
pub fn ZoneRuntime::new() -> ZoneRuntime {
  { installed: [], active: Map([]), }
}

///|
pub fn ZoneRuntime::install(
  self : ZoneRuntime,
  zone_set : ZoneSet,
) -> Result[Bool, ZoneRuntimeError] {
  match zone_set.validate() {
    Ok(_) => ()
    Err(error) => return Err(InvalidZoneSet(error))
  }
  let mut replaced = false
  for index in 0..<self.installed.length() {
    let current = self.installed[index]
    if current.map_id == zone_set.map_id &&
      current.zone_set_id == zone_set.zone_set_id {
      self.installed[index] = zone_set
      replaced = true
      break
    }
  }
  if !replaced {
    self.installed.push(zone_set)
  }
  Ok(replaced)
}

///|
fn ZoneRuntime::find_zone_set(
  self : ZoneRuntime,
  map_id : String,
  zone_set_id : String,
) -> ZoneSet? {
  for set in self.installed {
    if set.map_id == map_id && set.zone_set_id == zone_set_id {
      return Some(set)
    }
  }
  None
}

///|
pub fn ZoneRuntime::activate(
  self : ZoneRuntime,
  map_id : String,
  zone_set_id : String,
) -> Result[Unit, ZoneRuntimeError] {
  match self.find_zone_set(map_id, zone_set_id) {
    Some(set) => {
      self.active.set(map_id, set)
      Ok(())
    }
    None => Err(ZoneSetNotFound(map_id, zone_set_id))
  }
}

///|
pub fn ZoneRuntime::active_zone_set(
  self : ZoneRuntime,
  map_id : String,
) -> ZoneSet? {
  self.active.get(map_id)
}

///|
pub fn ZoneRuntime::active_count(self : ZoneRuntime) -> Int32 {
  self.active.length()
}

///|
pub fn ZoneRuntime::installed_count(self : ZoneRuntime) -> Int32 {
  self.installed.length()
}

///|
pub fn ZoneRuntime::remove(
  self : ZoneRuntime,
  map_id : String,
  zone_set_id : String,
) -> Result[Bool, ZoneRuntimeError] {
  let mut found = false
  let kept = []
  for set in self.installed {
    if set.map_id == map_id && set.zone_set_id == zone_set_id {
      found = true
    } else {
      kept.push(set)
    }
  }
  if !found {
    return Err(ZoneSetNotFound(map_id, zone_set_id))
  }
  self.installed = kept
  match self.active.get(map_id) {
    Some(active) if active.zone_set_id == zone_set_id => {
      ignore(self.active.remove(map_id))
      Ok(true)
    }
    _ => Ok(false)
  }
}

///|
fn point_in_polygon(
  vertices : Array[ZoneVertex],
  x : Double,
  y : Double,
) -> Bool {
  if vertices.length() < 3 {
    return false
  }
  let mut inside = false
  let mut previous = vertices.length() - 1
  for current in 0..<vertices.length() {
    let a = vertices[current]
    let b = vertices[previous]
    if (a.y > y) != (b.y > y) && x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x {
      inside = !inside
    }
    previous = current
  }
  inside
}

///|
pub fn ZoneRuntime::zones_at(
  self : ZoneRuntime,
  map_id : String,
  x : Double,
  y : Double,
) -> Array[ZoneHit] {
  let hits = []
  match self.active.get(map_id) {
    None => ()
    Some(active) =>
      for zone in active.zones {
        if point_in_polygon(zone.vertices, x, y) {
          hits.push({
            zone_id: zone.zone_id,
            zone_type: zone.zone_type,
            priority_factor: zone.priority_factor,
            penalty_factor: zone.penalty_factor,
          })
        }
      }
  }
  hits
}

///|
pub fn ZoneRuntime::action_plans_at(
  self : ZoneRuntime,
  map_id : String,
  x : Double,
  y : Double,
) -> Array[ZoneActionPlan] {
  let plans = []
  match self.active.get(map_id) {
    None => ()
    Some(active) =>
      for zone in active.zones {
        if zone.zone_type == Action && point_in_polygon(zone.vertices, x, y) {
          match zone.entry_actions {
            Some(actions) if !actions.is_empty() =>
              plans.push({ zone_id: zone.zone_id, phase: Entry, actions, })
            _ => ()
          }
          match zone.during_actions {
            Some(actions) if !actions.is_empty() =>
              plans.push({ zone_id: zone.zone_id, phase: During, actions, })
            _ => ()
          }
          match zone.exit_actions {
            Some(actions) if !actions.is_empty() =>
              plans.push({ zone_id: zone.zone_id, phase: Exit, actions, })
            _ => ()
          }
        }
      }
  }
  plans
}
