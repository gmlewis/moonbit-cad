///|
/// One crank-angle interval in which the linkage could not be solved.
pub(all) struct DeadZone {
  /// First failing crank angle within the zone, in degrees (inclusive).
  start_deg : Double
  /// Angle where the solve recovers, in degrees (or the sweep end plus one
  /// step when the zone runs to the end of the swept range).
  end_deg : Double
}

///|
/// Summary of where a linkage can and cannot reach. Distances are measured
/// from the first ground pivot (`A` for the four-bar, ground pivot A for the
/// five-bar); dead zones are reported as crank-angle intervals in degrees.
pub(all) struct WorkspaceReport {
  /// Number of poses attempted.
  samples : Int32
  /// Number of poses that solved successfully.
  solved : Int32
  /// Minimum output-point distance from the reference ground pivot, in
  /// millimeters; 0.0 when nothing solved.
  min_reach_mm : Double
  /// Maximum output-point distance from the reference ground pivot, in
  /// millimeters; 0.0 when nothing solved.
  max_reach_mm : Double
  /// Crank-angle intervals (degrees) in which no pose could be solved.
  dead_zones : Array[DeadZone]
  /// Smallest transmission angle across all solved poses, in degrees;
  /// 0.0 when nothing solved.
  min_transmission_deg : Double
}

///|
fn json_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    map.set(entry.0, entry.1)
  }

  //
  @json.Json::object(map)
}

///|
/// Renders the report as a JSON object; suitable for snapshot tests and
/// `--inspect-json`-style output. Key order follows the insertion order.
pub fn WorkspaceReport::to_json(self : WorkspaceReport) -> @json.Json {
  json_object([
    ("samples", @json.Json::number(self.samples.to_double())),
    ("solved", @json.Json::number(self.solved.to_double())),
    ("min_reach_mm", @json.Json::number(self.min_reach_mm)),
    ("max_reach_mm", @json.Json::number(self.max_reach_mm)),
    ("min_transmission_deg", @json.Json::number(self.min_transmission_deg)),
    (
      "dead_zones",
      @json.Json::array(
        self.dead_zones.map(fn(zone) {
          json_object([
            ("start_deg", @json.Json::number(zone.start_deg)),
            ("end_deg", @json.Json::number(zone.end_deg)),
          ])
        }),
      ),
    ),
  ])
}

///|
/// One-line summary for logs and diagnostics.
pub impl Show for WorkspaceReport with fn output(self, logger) {
  logger.write_string(
    "workspace: \{self.solved}/\{self.samples} poses solved, reach \{self.min_reach_mm}..\{self.max_reach_mm} mm, \{self.dead_zones.length()} dead zone(s), min transmission \{self.min_transmission_deg} deg",
  )
}

///|
/// Coalesces a per-sample failure mask (true = failed) into dead-zone
/// intervals over the sampled angle axis. Zones are reported in ascending
/// angle order and are not merged across the 0/360 wrap point.
fn collect_dead_zones(
  angles : Array[Double],
  failed : Array[Bool],
) -> Array[DeadZone] {
  let zones : Array[DeadZone] = []
  let mut start : Double? = None
  let mut last = 0.0
  let step = if angles.length() > 1 { angles[1] - angles[0] } else { 0.0 }
  for i in 0..<angles.length() {
    if failed[i] {
      if start is None {
        start = Some(angles[i])
      }
      last = angles[i]
    } else {
      match start {
        Some(s) => {
          zones.push({ start_deg: s, end_deg: last + step, })
          start = None
        }
        None => ()
      }
    }
  }
  match start {
    Some(s) => zones.push({ start_deg: s, end_deg: last + step, })
    None => ()
  }

  //
  zones
}

///|
/// Sweeps the four-bar's crank through a full revolution and reports the
/// reachable annulus around ground pivot A, the dead zones, and the worst
/// transmission angle. `steps` is the number of samples per revolution
/// (clamped to at least 8).
pub fn four_bar_workspace(
  params : FourBarParams,
  steps~ : Int32 = 360,
) -> WorkspaceReport {
  let n = if steps < 8 { 8 } else { steps }
  let angles : Array[Double] = []
  let failed : Array[Bool] = []
  let mut min_reach = 1.0e18
  let mut max_reach = 0.0
  let mut solved = 0
  let mut min_trans = 1.0e18
  for i in 0..<n {
    let angle = 360.0 * i.to_double() / n.to_double()
    angles.push(angle)
    match solve_four_bar(params, angle) {
      Ok(solution) => {
        failed.push(false)
        solved += 1
        let dx = solution.wx - params.ax
        let dz = solution.wz - params.az
        let reach = (dx * dx + dz * dz).sqrt()
        if reach < min_reach {
          min_reach = reach
        }
        if reach > max_reach {
          max_reach = reach
        }
        if solution.transmission_deg < min_trans {
          min_trans = solution.transmission_deg
        }
      }
      Err(_) => failed.push(true)
    }
  }
  if solved == 0 {
    min_reach = 0.0
    min_trans = 0.0
  }

  //
  {
    samples: n,
    solved,
    min_reach_mm: min_reach,
    max_reach_mm: max_reach,
    dead_zones: collect_dead_zones(angles, failed),
    min_transmission_deg: min_trans,
  }
}

///|
/// Sweeps both cranks of a five-bar over full revolutions on a
/// `steps` x `steps` grid (clamped to at least 4 per axis) and reports the
/// reachable annulus around ground pivot A. Dead zones are reported as
/// crank-1 angle intervals in which *no* crank-2 angle produced a solution.
pub fn five_bar_workspace(
  params : FiveBarParams,
  steps~ : Int32 = 36,
) -> WorkspaceReport {
  let n = if steps < 4 { 4 } else { steps }
  let failed_by_crank1 : Array[Bool] = Array::make(n, true)
  let mut solved = 0
  let mut min_reach = 1.0e18
  let mut max_reach = 0.0
  let mut min_trans = 1.0e18
  for i in 0..<n {
    let crank1 = 360.0 * i.to_double() / n.to_double()
    for j in 0..<n {
      let crank2 = 360.0 * j.to_double() / n.to_double()
      match solve_five_bar(params, crank1, crank2) {
        Ok(solution) => {
          failed_by_crank1[i] = false
          solved += 1
          let dx = solution.px - params.ax
          let dz = solution.pz - params.az
          let reach = (dx * dx + dz * dz).sqrt()
          if reach < min_reach {
            min_reach = reach
          }
          if reach > max_reach {
            max_reach = reach
          }
          if solution.transmission_deg < min_trans {
            min_trans = solution.transmission_deg
          }
        }
        Err(_) => ()
      }
    }
  }
  let angles : Array[Double] = []
  for i in 0..<n {
    angles.push(360.0 * i.to_double() / n.to_double())
  }
  if solved == 0 {
    min_reach = 0.0
    min_trans = 0.0
  }

  //
  {
    samples: n * n,
    solved,
    min_reach_mm: min_reach,
    max_reach_mm: max_reach,
    dead_zones: collect_dead_zones(angles, failed_by_crank1),
    min_transmission_deg: min_trans,
  }
}
