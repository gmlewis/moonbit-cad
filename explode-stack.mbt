///|
/// Declarative coaxial `ExplodeStack` builder for collision-free exploded views.
///
/// Replaces hand-written 60-line `if name.contains(...)` chains with a readable
/// stack spec that automatically computes non-overlapping offsets along `X`,
/// `Y`, or `Z` from each layer's real assembled bounding box:
///
/// ```moonbit
/// let exploded = ExplodeStack::z_axis(anchor="ACT-HOUSING", gap_mm=18.0)
///   .above_list(["gearbox", "bearing-688", "pin_washer", "carrier", "output_cover", "bearing-608", "output_flange"])
///   .below_list(["rotor_adapter", "motor", "motor_plate", "standoff", "moteus"])
///   .apply(assembled_design)
/// ```
///
/// Use `diagnostics()` (or `offsets_checked()`) to verify that every node is
/// classified, every layer matched something, and every `host` assertion holds.
/// `placements()` returns the computed final world-space spans in millimetres.

///|
/// Axis along which an `ExplodeStack` separates layers.
pub(all) enum ExplodeAxis {
  AxisX
  AxisY
  AxisZ
}

///|
/// How a layer's patterns are compared against a `SceneNode` name.
pub(all) enum MatchMode {
  /// Substring match. Historical default; a short name can swallow a longer one.
  Contains
  /// Exact equality with the fully qualified node name.
  Exact
  /// Shell-style glob where `*` matches any run of characters.
  Glob
}

///|
/// One layer in an `ExplodeStack`. Layers match any node whose name satisfies
/// `match_mode` against at least one of `patterns` (and `predicate` when set).
pub(all) struct ExplodeLayer {
  patterns : Array[String]
  gap_override_mm : Double?
  predicate : ((@step_cad.SceneNode) -> Bool)?
  match_mode : MatchMode
  /// Short human name for this layer, used by `describe()` and `plan_json()`.
  label : String
  /// Why this layer sits where it does; emitted by `describe()`.
  reason : String
  /// Extra translation applied to every node in the layer, in millimetres.
  slide_mm : (Double, Double, Double)
  /// Optional role colour applied by `apply()`.
  color : @step_cad.Rgb?
  /// Name of the layer this fastener group clamps. A validated assertion.
  host : String?
}

///|
/// Builds a layer with safe defaults. All builder methods funnel through here
/// so adding a field cannot leave a struct literal behind.
fn ExplodeLayer::make(
  patterns : Array[String],
  gap_override_mm : Double?,
  predicate : ((@step_cad.SceneNode) -> Bool)?,
  match_mode~ : MatchMode = Contains,
  label~ : String = "",
  reason~ : String = "",
  slide_mm~ : (Double, Double, Double) = (0.0, 0.0, 0.0),
  color~ : @step_cad.Rgb? = None,
  host~ : String? = None,
) -> ExplodeLayer {
  {
    patterns,
    gap_override_mm,
    predicate,
    match_mode,
    label,
    reason,
    slide_mm,
    color,
    host,
  }
}

///|
/// Declarative coaxial explode layout anchored at one or more stationary parts,
/// with ordered layers exploding in the `+axis` (`above`) and `-axis` (`below`)
/// directions.
pub struct ExplodeStack {
  axis : ExplodeAxis
  anchor_patterns : Array[String]
  above_layers : Array[ExplodeLayer]
  below_layers : Array[ExplodeLayer]
  default_gap_mm : Double
  /// Node substrings explicitly allowed to remain unclassified.
  allowed_unmatched : Array[String]
}

///|
/// Starts a Z-axis coaxial `ExplodeStack` anchored on parts whose name contains
/// `anchor`, with default inter-layer clearance `gap_mm`.
pub fn ExplodeStack::z_axis(
  anchor~ : String,
  gap_mm~ : Double = 20.0,
) -> ExplodeStack {
  {
    axis: AxisZ,
    anchor_patterns: [anchor],
    above_layers: [],
    below_layers: [],
    default_gap_mm: gap_mm,
    allowed_unmatched: [],
  }
}

///|
/// Starts an X-axis coaxial `ExplodeStack`.
pub fn ExplodeStack::x_axis(
  anchor~ : String,
  gap_mm~ : Double = 20.0,
) -> ExplodeStack {
  {
    axis: AxisX,
    anchor_patterns: [anchor],
    above_layers: [],
    below_layers: [],
    default_gap_mm: gap_mm,
    allowed_unmatched: [],
  }
}

///|
/// Starts a Y-axis coaxial `ExplodeStack`.
pub fn ExplodeStack::y_axis(
  anchor~ : String,
  gap_mm~ : Double = 20.0,
) -> ExplodeStack {
  {
    axis: AxisY,
    anchor_patterns: [anchor],
    above_layers: [],
    below_layers: [],
    default_gap_mm: gap_mm,
    allowed_unmatched: [],
  }
}

///|
/// Adds an additional stationary anchor substring to this stack.
pub fn ExplodeStack::with_anchor(
  self : ExplodeStack,
  pattern : String,
) -> ExplodeStack {
  let anchors = self.anchor_patterns.copy()
  anchors.push(pattern)
  { ..self, anchor_patterns: anchors, }
}

///|
/// Marks node substrings that are intentionally left in the assembled position.
/// `diagnostics()` no longer reports them, but they still receive a zero offset.
pub fn ExplodeStack::allow_unmatched(
  self : ExplodeStack,
  patterns : Array[String],
) -> ExplodeStack {
  let allowed = self.allowed_unmatched.copy()
  for pat in patterns {
    allowed.push(pat)
  }
  { ..self, allowed_unmatched: allowed, }
}

///|
fn ExplodeStack::push_above(
  self : ExplodeStack,
  layer : ExplodeLayer,
) -> ExplodeStack {
  let layers = self.above_layers.copy()
  layers.push(layer)
  { ..self, above_layers: layers, }
}

///|
fn ExplodeStack::push_below(
  self : ExplodeStack,
  layer : ExplodeLayer,
) -> ExplodeStack {
  let layers = self.below_layers.copy()
  layers.push(layer)
  { ..self, below_layers: layers, }
}

///|
/// Appends one layer in the `+axis` direction matching any node whose name
/// contains any substring in `patterns`.
pub fn ExplodeStack::above(
  self : ExplodeStack,
  patterns : Array[String],
  gap_mm? : Double,
  host? : String,
) -> ExplodeStack {
  self.push_above(ExplodeLayer::make(patterns, gap_mm, None, host~))
}

///|
/// Appends a single-substring layer in the `+axis` direction. `host` names the
/// part this layer is fastened to; `diagnostics()` validates the assertion.
pub fn ExplodeStack::above_one(
  self : ExplodeStack,
  pattern : String,
  gap_mm? : Double,
  host? : String,
) -> ExplodeStack {
  self.push_above(ExplodeLayer::make([pattern], gap_mm, None, host~))
}

///|
/// Appends a filtered layer in the `+axis` direction (e.g. upper vs. lower
/// heat-set inserts distinguished by `node.tz > 0.0`).
pub fn ExplodeStack::above_where(
  self : ExplodeStack,
  patterns : Array[String],
  predicate : (@step_cad.SceneNode) -> Bool,
  gap_mm? : Double,
) -> ExplodeStack {
  self.push_above(ExplodeLayer::make(patterns, gap_mm, Some(predicate)))
}

///|
/// Appends an exact-name layer in the `+axis` direction. A rename in
/// `to_design()` then becomes an `empty_layers` error instead of a silent
/// zero offset.
pub fn ExplodeStack::above_exact(
  self : ExplodeStack,
  patterns : Array[String],
  gap_mm? : Double,
  host? : String,
) -> ExplodeStack {
  self.push_above(
    ExplodeLayer::make(patterns, gap_mm, None, match_mode=Exact, host~),
  )
}

///|
/// Appends a glob layer in the `+axis` direction (`*` matches any run).
pub fn ExplodeStack::above_glob(
  self : ExplodeStack,
  patterns : Array[String],
  gap_mm? : Double,
  host? : String,
) -> ExplodeStack {
  self.push_above(
    ExplodeLayer::make(patterns, gap_mm, None, match_mode=Glob, host~),
  )
}

///|
/// Drafts a stack from a fastener schedule: one labelled, host-checked layer
/// per `(schedule_name, node_pattern, host)` record, in the given order.
/// Used to seed a new example; `diagnostics()` then validates the draft.
pub fn ExplodeStack::from_fasteners(
  self : ExplodeStack,
  groups : Array[(String, String, String)],
) -> ExplodeStack {
  let mut out = self
  for g in groups {
    out = out.group(
      label=g.0,
      patterns=[g.1],
      reason="fastener group clamping \{g.2}",
      host=g.2,
    )
  }
  out
}

///|
/// Appends each substring in `patterns` as its own sequential `+axis` layer.
pub fn ExplodeStack::above_list(
  self : ExplodeStack,
  patterns : Array[String],
) -> ExplodeStack {
  let mut out = self
  for pat in patterns {
    out = out.above_one(pat)
  }
  out
}

///|
/// Appends a named `+axis` group. All patterns share one layer and therefore
/// one offset; `slide_mm` moves the whole subassembly off the main axis and
/// `color~` gives it a role colour. `host` is a validated fastener assertion.
pub fn ExplodeStack::group(
  self : ExplodeStack,
  label~ : String,
  patterns~ : Array[String],
  slide_mm~ : (Double, Double, Double) = (0.0, 0.0, 0.0),
  reason~ : String = "",
  host~ : String = "",
  color~ : @step_cad.Rgb? = None,
  match_mode~ : MatchMode = Contains,
  gap_mm? : Double,
) -> ExplodeStack {
  let host_opt = if host == "" { None } else { Some(host) }
  self.push_above(
    ExplodeLayer::make(
      patterns,
      gap_mm,
      None,
      match_mode~,
      label~,
      reason~,
      slide_mm~,
      color~,
      host=host_opt,
    ),
  )
}

///|
/// Appends one layer in the `-axis` direction matching any node whose name
/// contains any substring in `patterns`.
pub fn ExplodeStack::below(
  self : ExplodeStack,
  patterns : Array[String],
  gap_mm? : Double,
) -> ExplodeStack {
  self.push_below(ExplodeLayer::make(patterns, gap_mm, None))
}

///|
/// Appends a single-substring layer in the `-axis` direction.
pub fn ExplodeStack::below_one(
  self : ExplodeStack,
  pattern : String,
  gap_mm? : Double,
) -> ExplodeStack {
  self.push_below(ExplodeLayer::make([pattern], gap_mm, None))
}

///|
/// Appends a filtered layer in the `-axis` direction.
pub fn ExplodeStack::below_where(
  self : ExplodeStack,
  patterns : Array[String],
  predicate : (@step_cad.SceneNode) -> Bool,
  gap_mm? : Double,
) -> ExplodeStack {
  self.push_below(ExplodeLayer::make(patterns, gap_mm, Some(predicate)))
}

///|
/// Appends each substring in `patterns` as its own sequential `-axis` layer.
pub fn ExplodeStack::below_list(
  self : ExplodeStack,
  patterns : Array[String],
) -> ExplodeStack {
  let mut out = self
  for pat in patterns {
    out = out.below_one(pat)
  }
  out
}

///|
fn node_axis_span(
  node : @step_cad.SceneNode,
  axis : ExplodeAxis,
) -> (Double, Double) {
  let (x0, x1, y0, y1, z0, z1) = node.bounding_box()
  match axis {
    AxisX => (x0, x1)
    AxisY => (y0, y1)
    AxisZ => (z0, z1)
  }
}

///|
/// Finds `needle` in `hay` at or after `start`, returning its byte offset.
fn find_from(hay : String, needle : String, start : Int32) -> Int32? {
  let h = hay.length()
  let n = needle.length()
  let mut i = start
  while i + n <= h {
    if String::unsafe_substring(hay, start=i, end=i + n) == needle {
      return Some(i)
    }
    i += 1
  }
  None
}

///|
/// Shell-style glob with `*` as the only metacharacter.
fn glob_match(pattern : String, name : String) -> Bool {
  let parts : Array[String] = []
  for view in pattern.split("*") {
    parts.push(view.to_owned())
  }
  let leading_star = parts.length() > 0 && parts[0] == ""
  let trailing_star = parts.length() > 0 && parts[parts.length() - 1] == ""
  let mut pos = 0
  let mut ok = true
  for part in parts {
    if part == "" {
      continue
    }
    match find_from(name, part, pos) {
      Some(i) => {
        if pos == 0 && !leading_star && i != 0 {
          ok = false
          break
        }
        pos = i + part.length()
      }
      None => {
        ok = false
        break
      }
    }
  }
  if ok && !trailing_star && pos != name.length() {
    ok = false
  }
  ok
}

///|
fn pattern_matches(mode : MatchMode, pattern : String, name : String) -> Bool {
  match mode {
    Contains => name.contains(pattern)
    Exact => name == pattern
    Glob => glob_match(pattern, name)
  }
}

///|
fn layer_matches(layer : ExplodeLayer, node : @step_cad.SceneNode) -> Bool {
  let mut name_ok = false
  for pat in layer.patterns {
    if pattern_matches(layer.match_mode, pat, node.name) {
      name_ok = true
      break
    }
  }
  if !name_ok {
    return false
  }
  match layer.predicate {
    Some(pred) => pred(node)
    None => true
  }
}

///|
fn axis_vector(axis : ExplodeAxis, offset : Double) -> (Double, Double, Double) {
  match axis {
    AxisX => (offset, 0.0, 0.0)
    AxisY => (0.0, offset, 0.0)
    AxisZ => (0.0, 0.0, offset)
  }
}

///|
fn add_vec(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> (Double, Double, Double) {
  (a.0 + b.0, a.1 + b.1, a.2 + b.2)
}

///|
fn slide_along(axis : ExplodeAxis, slide : (Double, Double, Double)) -> Double {
  match axis {
    AxisX => slide.0
    AxisY => slide.1
    AxisZ => slide.2
  }
}

///|
/// Computed geometry for one declared layer.
priv struct LayerComputation {
  side : Int32
  index : Int32
  layer : ExplodeLayer
  has : Bool
  min_mm : Double
  max_mm : Double
  names : Array[String]
  scalar_off : Double
  final_min_mm : Double
  final_max_mm : Double
}

///|
/// The single classification + offset pass shared by `offsets()`,
/// `placements()`, `diagnostics()`, `describe()` and `plan_json()`.
priv struct ExplodeComputation {
  above : Array[LayerComputation]
  below : Array[LayerComputation]
  buckets : Array[Int32]
  is_anchor : Array[Bool]
  anchor_names : Array[String]
  anchor_min : Double
  anchor_max : Double
}

///|
fn ExplodeStack::compute(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> ExplodeComputation {
  let n_above = self.above_layers.length()
  let n_below = self.below_layers.length()
  let above_has : Array[Bool] = Array::make(n_above, false)
  let above_min : Array[Double] = Array::make(n_above, 0.0)
  let above_max : Array[Double] = Array::make(n_above, 0.0)
  let below_has : Array[Bool] = Array::make(n_below, false)
  let below_min : Array[Double] = Array::make(n_below, 0.0)
  let below_max : Array[Double] = Array::make(n_below, 0.0)
  let above_names : Array[Array[String]] = []
  let below_names : Array[Array[String]] = []
  for _ in 0..<n_above {
    above_names.push([])
  }
  for _ in 0..<n_below {
    below_names.push([])
  }

  let buckets : Array[Int32] = []
  let is_anchor : Array[Bool] = []
  let anchor_names : Array[String] = []
  let mut anchor_has = false
  let mut anchor_min = 0.0
  let mut anchor_max = 0.0

  for node in design.nodes() {
    let (lo, hi) = node_axis_span(node, self.axis)
    let mut anchor = false
    for pat in self.anchor_patterns {
      if node.name.contains(pat) {
        anchor = true
        break
      }
    }
    if anchor {
      buckets.push(0)
      is_anchor.push(true)
      anchor_names.push(node.name)
      if !anchor_has {
        anchor_has = true
        anchor_min = lo
        anchor_max = hi
      } else {
        if lo < anchor_min {
          anchor_min = lo
        }
        if hi > anchor_max {
          anchor_max = hi
        }
      }
      continue
    }
    is_anchor.push(false)
    let mut matched = 0
    for k in 0..<n_above {
      if layer_matches(self.above_layers[k], node) {
        matched = k + 1
        if !above_has[k] {
          above_has[k] = true
          above_min[k] = lo
          above_max[k] = hi
        } else {
          if lo < above_min[k] {
            above_min[k] = lo
          }
          if hi > above_max[k] {
            above_max[k] = hi
          }
        }
        above_names[k].push(node.name)
        break
      }
    }
    if matched == 0 {
      for k in 0..<n_below {
        if layer_matches(self.below_layers[k], node) {
          matched = -(k + 1)
          if !below_has[k] {
            below_has[k] = true
            below_min[k] = lo
            below_max[k] = hi
          } else {
            if lo < below_min[k] {
              below_min[k] = lo
            }
            if hi > below_max[k] {
              below_max[k] = hi
            }
          }
          below_names[k].push(node.name)
          break
        }
      }
    }
    buckets.push(matched)
  }

  // Above: walk upward from the anchor's top, spacing each layer by its gap.
  let above_off : Array[Double] = Array::make(n_above, 0.0)
  let above_final_min : Array[Double] = Array::make(n_above, 0.0)
  let above_final_max : Array[Double] = Array::make(n_above, 0.0)
  let mut cursor_up = anchor_max
  for k in 0..<n_above {
    if !above_has[k] {
      continue
    }
    let gap = self.above_layers[k].gap_override_mm.unwrap_or(
      self.default_gap_mm,
    )
    let target_lo = cursor_up + gap
    let delta = target_lo - above_min[k]
    let off = if delta > 0.0 { delta } else { 0.0 }
    above_off[k] = off
    let shift = off + slide_along(self.axis, self.above_layers[k].slide_mm)
    above_final_min[k] = above_min[k] + shift
    above_final_max[k] = above_max[k] + shift
    cursor_up = above_final_max[k]
  }

  // Below: walk downward from the anchor's bottom.
  let below_off : Array[Double] = Array::make(n_below, 0.0)
  let below_final_min : Array[Double] = Array::make(n_below, 0.0)
  let below_final_max : Array[Double] = Array::make(n_below, 0.0)
  let mut cursor_dn = anchor_min
  for k in 0..<n_below {
    if !below_has[k] {
      continue
    }
    let gap = self.below_layers[k].gap_override_mm.unwrap_or(
      self.default_gap_mm,
    )
    let target_hi = cursor_dn - gap
    let delta = target_hi - below_max[k]
    let off = if delta < 0.0 { delta } else { 0.0 }
    below_off[k] = off
    let shift = off + slide_along(self.axis, self.below_layers[k].slide_mm)
    below_final_min[k] = below_min[k] + shift
    below_final_max[k] = below_max[k] + shift
    cursor_dn = below_final_min[k]
  }

  let above : Array[LayerComputation] = []
  for k in 0..<n_above {
    above.push({
      side: 1,
      index: k,
      layer: self.above_layers[k],
      has: above_has[k],
      min_mm: above_min[k],
      max_mm: above_max[k],
      names: above_names[k],
      scalar_off: above_off[k],
      final_min_mm: above_final_min[k],
      final_max_mm: above_final_max[k],
    })
  }
  let below : Array[LayerComputation] = []
  for k in 0..<n_below {
    below.push({
      side: -1,
      index: k,
      layer: self.below_layers[k],
      has: below_has[k],
      min_mm: below_min[k],
      max_mm: below_max[k],
      names: below_names[k],
      scalar_off: below_off[k],
      final_min_mm: below_final_min[k],
      final_max_mm: below_final_max[k],
    })
  }

  { above, below, buckets, is_anchor, anchor_names, anchor_min, anchor_max, }
}

///|
fn layer_offset(
  axis : ExplodeAxis,
  comp : LayerComputation,
) -> (Double, Double, Double) {
  add_vec(axis_vector(axis, comp.scalar_off), comp.layer.slide_mm)
}

///|
/// Computes collision-free `(dx, dy, dz)` explode offsets (mm) for every node
/// in `design` (in the same order as `design.nodes()`).
pub fn ExplodeStack::offsets(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> Array[(String, (Double, Double, Double))] {
  let comp = self.compute(design)
  let nodes = design.nodes()
  let out : Array[(String, (Double, Double, Double))] = []
  for i in 0..<nodes.length() {
    let bucket = comp.buckets[i]
    let vector = if bucket > 0 {
      layer_offset(self.axis, comp.above[bucket - 1])
    } else if bucket < 0 {
      layer_offset(self.axis, comp.below[-bucket - 1])
    } else {
      (0.0, 0.0, 0.0)
    }
    out.push((nodes[i].name, vector))
  }
  out
}

///|
/// One declared layer's final placement, in millimetres.
pub(all) struct LayerPlacement {
  index : Int32
  side : Int32
  label : String
  reason : String
  matched_names : Array[String]
  assembled_span_mm : (Double, Double)
  final_span_mm : (Double, Double)
  offset_mm : (Double, Double, Double)
  declared_gap_mm : Double
  host : String?
  slide_mm : (Double, Double, Double)
  color : @step_cad.Rgb?
}

///|
fn to_placement(
  axis : ExplodeAxis,
  default_gap : Double,
  comp : LayerComputation,
) -> LayerPlacement {
  {
    index: comp.index,
    side: comp.side,
    label: comp.layer.label,
    reason: comp.layer.reason,
    matched_names: comp.names.copy(),
    assembled_span_mm: (comp.min_mm, comp.max_mm),
    final_span_mm: (comp.final_min_mm, comp.final_max_mm),
    offset_mm: layer_offset(axis, comp),
    declared_gap_mm: comp.layer.gap_override_mm.unwrap_or(default_gap),
    host: comp.layer.host,
    slide_mm: comp.layer.slide_mm,
    color: comp.layer.color,
  }
}

///|
/// Every declared layer's computed placement, in stack order (below layers
/// first, then above layers). Unlike `offsets()`, these are final world-space
/// spans in millimetres, not deltas, so sorting them is meaningful.
pub fn ExplodeStack::placements(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> Array[LayerPlacement] {
  let comp = self.compute(design)
  let out : Array[LayerPlacement] = []
  for k in 0..<comp.below.length() {
    out.push(to_placement(self.axis, self.default_gap_mm, comp.below[k]))
  }
  for k in 0..<comp.above.length() {
    out.push(to_placement(self.axis, self.default_gap_mm, comp.above[k]))
  }
  out
}

///|
/// A failed `host` assertion.
pub(all) struct HostViolation {
  layer_index : Int32
  label : String
  host : String
  message : String
}

///|
/// Everything `offsets_checked()` refuses to accept.
pub(all) struct ExplodeDiagnostics {
  /// Non-anchor nodes matched by no layer, minus `allow_unmatched()` entries.
  unmatched : Array[String]
  /// Layers whose patterns matched nothing, as `(index, label or pattern)`.
  empty_layers : Array[(Int32, String)]
  host_violations : Array[HostViolation]
  /// Pairs of layers whose final spans overlap by more than 1e-6 mm.
  overlapped_layers : Array[(Int32, Int32, Double)]
  /// Pairs of layers whose final spans run backwards in stack order.
  out_of_order : Array[(Int32, Int32)]
  /// Layers that declare a slide but no label explaining the subassembly.
  slide_undeclared : Array[String]
}

///|
pub fn ExplodeDiagnostics::is_ok(self : ExplodeDiagnostics) -> Bool {
  self.unmatched.length() == 0 &&
  self.empty_layers.length() == 0 &&
  self.host_violations.length() == 0 &&
  self.overlapped_layers.length() == 0 &&
  self.out_of_order.length() == 0 &&
  self.slide_undeclared.length() == 0
}

///|
fn layer_name(comp : LayerComputation) -> String {
  if comp.layer.label != "" {
    comp.layer.label
  } else if comp.layer.patterns.length() > 0 {
    comp.layer.patterns[0]
  } else {
    "layer \{comp.index}"
  }
}

///|
fn ExplodeStack::is_allowed(self : ExplodeStack, name : String) -> Bool {
  let mut allowed = false
  for pat in self.allowed_unmatched {
    if name.contains(pat) {
      allowed = true
      break
    }
  }
  allowed
}

///|
/// Verifies the stack against a design without raising. `offsets()` keeps its
/// historical silent behaviour; use `offsets_checked()` to fail loudly.
pub fn ExplodeStack::diagnostics(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> ExplodeDiagnostics {
  let comp = self.compute(design)
  let nodes = design.nodes()
  let unmatched : Array[String] = []
  for i in 0..<nodes.length() {
    if !comp.is_anchor[i] &&
      comp.buckets[i] == 0 &&
      !self.is_allowed(nodes[i].name) {
      unmatched.push(nodes[i].name)
    }
  }

  let empty_layers : Array[(Int32, String)] = []
  let slide_undeclared : Array[String] = []
  for c in comp.above {
    if !c.has {
      empty_layers.push((c.index, layer_name(c)))
    }
    let (sx, sy, sz) = c.layer.slide_mm
    if c.layer.label == "" && (sx != 0.0 || sy != 0.0 || sz != 0.0) {
      slide_undeclared.push(layer_name(c))
    }
  }
  for c in comp.below {
    if !c.has {
      empty_layers.push((c.index, layer_name(c)))
    }
  }

  // Ordered bottom-to-top: reversed below layers, then above layers.
  let ordered : Array[LayerComputation] = []
  let mut b = comp.below.length()
  while b > 0 {
    b -= 1
    ordered.push(comp.below[b])
  }
  for c in comp.above {
    ordered.push(c)
  }

  let overlapped_layers : Array[(Int32, Int32, Double)] = []
  let out_of_order : Array[(Int32, Int32)] = []
  let host_violations : Array[HostViolation] = []
  for k in 0..<ordered.length() {
    let cur = ordered[k]
    if !cur.has {
      continue
    }
    // Find the previous non-empty layer for overlap / host checks.
    let mut prev : LayerComputation? = None
    let mut j = k
    while j > 0 {
      j -= 1
      if ordered[j].has {
        prev = Some(ordered[j])
        break
      }
    }
    match prev {
      Some(p) => {
        if cur.final_min_mm + 1.0e-6 < p.final_max_mm {
          overlapped_layers.push(
            (p.index, cur.index, p.final_max_mm - cur.final_min_mm),
          )
        }
        if cur.final_min_mm + 1.0e-6 < p.final_min_mm {
          out_of_order.push((p.index, cur.index))
        }
      }
      None => ()
    }
    match cur.layer.host {
      Some(host) => {
        // The host may be the anchor, a lower layer, this layer (a fastener
        // travelling with its host), or a higher layer (a bolt hanging from a
        // top part). It must exist; when it sits lower, this layer must be
        // above it. That catches typos and fasteners on the wrong side.
        let mut found = false
        let mut above_host = false
        for n in comp.anchor_names {
          if n.contains(host) {
            found = true
            above_host = cur.final_min_mm + 1.0e-6 >= comp.anchor_max
            break
          }
        }
        if !found {
          let mut h = k
          while true {
            for n in ordered[h].names {
              if n.contains(host) {
                found = true
                above_host = h == k ||
                  cur.final_min_mm + 1.0e-6 >= ordered[h].final_max_mm
                break
              }
            }
            if found || h == 0 {
              break
            }
            h -= 1
          }
        }
        // Finally allow a host that only exists in a higher layer.
        if !found {
          for j in (k + 1)..<ordered.length() {
            for n in ordered[j].names {
              if n.contains(host) {
                found = true
                above_host = true
                break
              }
            }
            if found {
              break
            }
          }
        }
        if !found {
          host_violations.push({
            layer_index: cur.index,
            label: layer_name(cur),
            host,
            message: "host '\{host}' is not in the design",
          })
        } else if !above_host {
          host_violations.push({
            layer_index: cur.index,
            label: layer_name(cur),
            host,
            message: "layer does not sit above host '\{host}'",
          })
        }
      }
      None => ()
    }
  }

  {
    unmatched,
    empty_layers,
    host_violations,
    overlapped_layers,
    out_of_order,
    slide_undeclared,
  }
}

///|
/// `offsets_checked()` refuses a stack with classification or host errors.
pub suberror ExplodeError {
  ExplodeError(String)
}

///|
pub impl Show for ExplodeError with fn output(self, logger) {
  let ExplodeError(msg) = self
  logger.write_string(msg)
}

///|
fn diagnostics_message(diag : ExplodeDiagnostics) -> String {
  let mut msg = "explode stack diagnostics:"
  for n in diag.unmatched {
    msg = msg + "\n  unmatched node: " + n
  }
  for (idx, label) in diag.empty_layers {
    msg = msg + "\n  empty layer \{idx}: " + label
  }
  for v in diag.host_violations {
    msg = msg + "\n  host violation in '" + v.label + "': " + v.message
  }
  for (a, b, depth) in diag.overlapped_layers {
    msg = msg + "\n  overlapping layers \{a}/\{b} by \{depth} mm"
  }
  for (a, b) in diag.out_of_order {
    msg = msg + "\n  out-of-order layers \{a}/\{b}"
  }
  for label in diag.slide_undeclared {
    msg = msg + "\n  slide without a group label: " + label
  }
  msg
}

///|
/// Raises `ExplodeError` when `diagnostics()` finds a problem, otherwise
/// returns the same array as `offsets()`.
pub fn ExplodeStack::offsets_checked(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> Array[(String, (Double, Double, Double))] raise ExplodeError {
  let diag = self.diagnostics(design)
  if !diag.is_ok() {
    raise ExplodeError(diagnostics_message(diag))
  }
  self.offsets(design)
}

///|
fn fmt_mm(v : Double) -> String {
  "\{(v * 10.0).round() / 10.0}"
}

///|
fn span_text(span : (Double, Double)) -> String {
  fmt_mm(span.0) + " .. " + fmt_mm(span.1)
}

///|
/// Renders the layer plan as Markdown from `placements()`. Generated prose
/// belongs in `build/<n>/explode-plan.md`, not in committed README files.
pub fn ExplodeStack::describe(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> String {
  let ps = self.placements(design)
  let mut out = "| # | Layer | Parts | Assembled Z (mm) | Final Z (mm) | Gap (mm) |\n"
  out = out + "| --- | --- | --- | --- | --- | --- |\n"
  for k in 0..<ps.length() {
    let p = ps[k]
    let label = if p.label == "" { "layer \{p.index}" } else { p.label }
    out = out +
      "| \{k} | " +
      label +
      " | \{p.matched_names.length()} | " +
      span_text(p.assembled_span_mm) +
      " | " +
      span_text(p.final_span_mm) +
      " | " +
      fmt_mm(p.declared_gap_mm) +
      " |\n"
    if p.reason != "" {
      out = out + "\n" + label + ": " + p.reason + "\n\n"
    }
  }
  out
}

///|
fn json_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    map.set(entry.0, entry.1)
  }
  @json.Json::object(map)
}

///|
fn json_vec3(v : (Double, Double, Double)) -> @json.Json {
  @json.Json::array([
    @json.Json::number(v.0),
    @json.Json::number(v.1),
    @json.Json::number(v.2),
  ])
}

///|
fn json_span(v : (Double, Double)) -> @json.Json {
  @json.Json::array([@json.Json::number(v.0), @json.Json::number(v.1)])
}

///|
fn json_strings(v : Array[String]) -> @json.Json {
  @json.Json::array(v.map(fn(s) { @json.Json::string(s) }))
}

///|
fn placement_json(p : LayerPlacement) -> @json.Json {
  let host = match p.host {
    Some(h) => @json.Json::string(h)
    None => @json.Json::null()
  }
  let color = match p.color {
    Some(c) => json_vec3(c.channels())
    None => @json.Json::null()
  }
  json_object([
    ("index", @json.Json::number(p.index.to_double())),
    ("side", @json.Json::number(p.side.to_double())),
    ("label", @json.Json::string(p.label)),
    ("reason", @json.Json::string(p.reason)),
    ("matched_names", json_strings(p.matched_names)),
    ("assembled_span_mm", json_span(p.assembled_span_mm)),
    ("final_span_mm", json_span(p.final_span_mm)),
    ("offset_mm", json_vec3(p.offset_mm)),
    ("declared_gap_mm", @json.Json::number(p.declared_gap_mm)),
    ("host", host),
    ("slide_mm", json_vec3(p.slide_mm)),
    ("color", color),
  ])
}

///|
/// Machine-readable layer plan in millimetres, consumed by
/// `scripts/check_explode.py` and `scripts/explode_strip.py`.
pub fn ExplodeStack::plan_json(
  self : ExplodeStack,
  design : @step_cad.Design,
  example~ : String = "",
) -> String {
  let comp = self.compute(design)
  let diag = self.diagnostics(design)
  let ps = self.placements(design)
  let axis = match self.axis {
    AxisX => "x"
    AxisY => "y"
    AxisZ => "z"
  }
  json_object([
    ("schema", @json.Json::string("gmlewis/cad/explode-plan@1")),
    ("example", @json.Json::string(example)),
    ("axis", @json.Json::string(axis)),
    ("gap_mm", @json.Json::number(self.default_gap_mm)),
    ("anchor_names", json_strings(comp.anchor_names)),
    ("anchor_assembled_span_mm", json_span((comp.anchor_min, comp.anchor_max))),
    ("layers", @json.Json::array(ps.map(placement_json))),
    ("unmatched", json_strings(diag.unmatched)),
    (
      "empty_layers",
      @json.Json::array(
        diag.empty_layers.map(fn(e) {
          json_object([
            ("index", @json.Json::number(e.0.to_double())),
            ("label", @json.Json::string(e.1)),
          ])
        }),
      ),
    ),
    (
      "host_violations",
      @json.Json::array(
        diag.host_violations.map(fn(v) {
          json_object([
            ("layer_index", @json.Json::number(v.layer_index.to_double())),
            ("label", @json.Json::string(v.label)),
            ("host", @json.Json::string(v.host)),
            ("message", @json.Json::string(v.message)),
          ])
        }),
      ),
    ),
    (
      "overlapped_layers",
      @json.Json::array(
        diag.overlapped_layers.map(fn(o) {
          json_vec3((o.0.to_double(), o.1.to_double(), o.2))
        }),
      ),
    ),
    (
      "out_of_order",
      @json.Json::array(
        diag.out_of_order.map(fn(o) {
          @json.Json::array([
            @json.Json::number(o.0.to_double()),
            @json.Json::number(o.1.to_double()),
          ])
        }),
      ),
    ),
    ("slide_undeclared", json_strings(diag.slide_undeclared)),
  ]).stringify()
}

///|
/// Returns a new `@step_cad.Design` with every matched node translated by its
/// collision-free coaxial explode offset, slide, and optional role colour.
pub fn ExplodeStack::apply(
  self : ExplodeStack,
  design : @step_cad.Design,
) -> @step_cad.Design {
  let comp = self.compute(design)
  let nodes = design.nodes()
  let mut out = @step_cad.Design::new(
    name=design.name,
    description=design.description,
    documentation=design.documentation,
  )
  for i in 0..<nodes.length() {
    let bucket = comp.buckets[i]
    let vector = if bucket > 0 {
      layer_offset(self.axis, comp.above[bucket - 1])
    } else if bucket < 0 {
      layer_offset(self.axis, comp.below[-bucket - 1])
    } else {
      (0.0, 0.0, 0.0)
    }
    let color = if bucket > 0 {
      comp.above[bucket - 1].layer.color
    } else if bucket < 0 {
      comp.below[-bucket - 1].layer.color
    } else {
      None
    }
    let node = match color {
      Some(c) => nodes[i].with_color(c)
      None => nodes[i]
    }
    out = out.add(node.translate(x=vector.0, y=vector.1, z=vector.2))
  }
  out
}
