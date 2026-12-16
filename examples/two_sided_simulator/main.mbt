///|
fn main {
  let report = @moonfleetlink.reference_delivery_scenario().unwrap()
  println(
    "order=\{report.order_id} states=\{report.published_states} actions=\{report.completed_actions} grants=\{report.granted_requests} zones=\{report.active_zone_sets} journal=\{report.journal_entries} online=\{report.fleet_online}/\{report.fleet_total} replay_equal=\{report.replay_equal}",
  )
}
