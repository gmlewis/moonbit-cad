///|
/// Assembly metadata: purchasing/manufacturing data, fasteners, ports, fits,
/// and bill-of-materials roll-up.
///
/// These records are additive; geometry and kinematics stay in `Component` and
/// `BodyPart`.

///|
/// How an attached child separates from its parent in an exploded view.
///
/// `order` is a positive assembly stage; it multiplies the separation so later
/// stages move further. An `AlongMate` distance may be negative to explode in
/// the opposite direction of the parent mate's declared axis.
#derive(Debug, Eq)
pub(all) enum ExplodeSpec {
  /// Move the child `distance_mm` along the parent mate's declared `axis`.
  /// `MateConnector::axis` is a direction in the **parent link frame**, independent
  /// of the mate's `placement` rotation (the canonical MateConnector convention).
  AlongMate(Double, Int32)
  /// Move the child along the parent mate's `axis` interpreted in the mate's
  /// own rotated frame: the placement rotation is applied to the axis.
  AlongMateLocal(Double, Int32)
  /// Move the child by `(dx, dy, dz)` in the parent's frame.
  OffsetMm(Double, Double, Double, Int32)
}

///|
/// Explodes a child along the parent mate's outward axis, which is expressed
/// in the parent link frame. Use `along_mate_local` when the axis should follow
/// the mate's `placement` rotation.
pub fn ExplodeSpec::along_mate(
  distance_mm~ : Double,
  order~ : Int32 = 1,
) -> ExplodeSpec {
  AlongMate(distance_mm, order)
}

///|
/// Explodes a child along the parent mate's `axis` rotated into the mate's own
/// frame by its `placement` rotation.
pub fn ExplodeSpec::along_mate_local(
  distance_mm~ : Double,
  order~ : Int32 = 1,
) -> ExplodeSpec {
  AlongMateLocal(distance_mm, order)
}

///|
/// Explodes a child along an explicit vector in the parent's frame.
pub fn ExplodeSpec::offset_mm(
  dx~ : Double,
  dy~ : Double,
  dz~ : Double,
  order~ : Int32 = 1,
) -> ExplodeSpec {
  OffsetMm(dx, dy, dz, order)
}

///|
/// Returns true when any attachment in this component tree carries an
/// `ExplodeSpec`.
pub fn Component::has_explode_spec(self : Component) -> Bool {
  for att in self.attachments {
    if att.explode is Some(_) || att.child.has_explode_spec() {
      return true
    }
  }

  //
  false
}

///|
/// How a printable part is oriented on the print bed.
#derive(Debug, Eq)
pub(all) enum PrintBedOrient {
  /// Keep the modeled orientation; still lift it to `z = 0` and center XY.
  KeepAsIs
  /// Rotate so the smallest bounding-box extent is vertical (the largest flat
  /// face lands on the bed), then lift and center.
  AutoFlatLargestFace
  /// Rotate by these extrinsic XYZ Euler angles in degrees, then lift and
  /// center.
  RotateDeg(Double, Double, Double)
}

///|
/// The printer's usable build volume in millimeters.
#derive(Debug, Eq)
pub(all) struct PrintBedSpec {
  /// Usable bed width (X) in millimeters.
  width_mm : Double
  /// Usable bed depth (Y) in millimeters.
  depth_mm : Double
  /// Usable build height (Z) in millimeters.
  height_mm : Double
}

///|
/// Creates a print bed spec; defaults to the common 220 x 220 x 250 mm desktop bed.
/// Pass all three dimensions for a different printer.
pub fn PrintBedSpec::new(
  width_mm~ : Double = 220.0,
  depth_mm~ : Double = 220.0,
  height_mm~ : Double = 250.0,
) -> PrintBedSpec {
  { width_mm, depth_mm, height_mm, }
}

///|
/// The common 220 x 220 x 250 mm desktop-printer bed.
pub fn PrintBedSpec::default() -> PrintBedSpec {
  PrintBedSpec::new()
}

///|
/// Parses `WxDxH` in millimeters, returning `None` for malformed or
/// non-positive dimensions.
pub fn PrintBedSpec::parse(text : String) -> PrintBedSpec? {
  let parts = text.to_lower().split("x").collect()
  if parts.length() != 3 {
    return None
  }
  let values : Array[Double] = []
  for part in parts {
    let value = @string.parse_double(part.trim().to_owned()) catch {
      _ => return None
    }
    if value <= 0.0 {
      return None
    }
    values.push(value)
  }

  //
  Some({ width_mm: values[0], depth_mm: values[1], height_mm: values[2], })
}

///|
/// Returns true when the given box (millimeters) fits the bed on every axis;
/// no rotation of the part is considered.
pub fn PrintBedSpec::fits(
  self : PrintBedSpec,
  width_mm : Double,
  depth_mm : Double,
  height_mm : Double,
) -> Bool {
  width_mm <= self.width_mm &&
  depth_mm <= self.depth_mm &&
  height_mm <= self.height_mm
}

///|
fn print_bed_dim(value : Double) -> String {
  value.round().to_int().to_string()
}

///|
/// Renders the bed as `WxDxH` in whole millimeters for messages and logs, e.g. `220x220x250`.
pub fn PrintBedSpec::describe(self : PrintBedSpec) -> String {
  print_bed_dim(self.width_mm) +
  "x" +
  print_bed_dim(self.depth_mm) +
  "x" +
  print_bed_dim(self.height_mm)
}

///|
/// Sets the print-bed orientation on this component's part metadata and its
/// bodies' part metadata.
pub fn Component::with_print_bed_orient(
  self : Component,
  orient : PrintBedOrient,
) -> Component {
  let part = match self.part {
    Some(meta) => Some(meta.with_print_bed_orient(orient))
    None => None
  }
  let bodies = self.bodies.map(fn(body) {
    match body.part {
      Some(meta) => { ..body, part: Some(meta.with_print_bed_orient(orient)), }
      None => body
    }
  })

  //
  { ..self, part, bodies, }
}

///|
/// Purchasing and manufacturing metadata for one part.
pub(all) struct PartMeta {
  /// Manufacturer or stock part number; the key used to aggregate identical parts in the BOM.
  part_number : String
  /// Free-form human-readable description of the part.
  description : String
  /// Supplier name; empty when unspecified.
  supplier : String
  /// Supplier ordering page URL; empty when unspecified.
  supplier_url : String
  /// Material callout, e.g. `"6061-T6"`; free text.
  material : String
  /// Manufacturing process, e.g. `"CNC mill"` or `"FDM print"`; free text.
  process : String
  /// Surface finish, e.g. `"anodized black"`; free text.
  finish : String
  /// Cost per unit in US dollars; 0 means unspecified.
  unit_cost_usd : Double
  /// Free-form notes carried into the BOM.
  notes : String
  /// How this part is oriented when exported for printing.
  print_bed_orient : PrintBedOrient
  /// Export only the first matching body for this part and rely on the BOM
  /// quantity for the rest. Use for parts repeated around a link (for example
  /// twin ears) so the print bed holds one copy, not a fused pair.
  single_body_print : Bool
  /// How many purchased pieces this one body represents when it is a compound
  /// of identical items (for example three screws exported as one shape, or a
  /// four-bearing stack). The BOM adds this quantity. Set it to 0 when a
  /// matching fastener-schedule entry already counts the items, so the body does
  /// not double the line.
  bom_quantity : Int32
  /// Level of geometric detail this body was built at. `None` means "inherit"
  /// — the body stays in assembly exports at any detail cap. Builders set
  /// this when they produce bodies whose geometry is only meaningful (or
  /// affordable) at a particular level, so `Component::to_design` can drop
  /// them from simplified assembly exports.
  detail : @step_common.DetailLevel?
}

///|
/// Creates part metadata; unspecified fields default to empty strings, zero
/// cost, automatic print-bed orientation, a single exported body, and BOM quantity 1.
pub fn PartMeta::new(
  part_number : String,
  description~ : String = "",
  supplier~ : String = "",
  supplier_url~ : String = "",
  material~ : String = "",
  process~ : String = "",
  finish~ : String = "",
  unit_cost_usd~ : Double = 0.0,
  notes~ : String = "",
  print_bed_orient~ : PrintBedOrient = AutoFlatLargestFace,
  single_body_print~ : Bool = false,
  bom_quantity~ : Int32 = 1,
  detail~ : @step_common.DetailLevel? = None,
) -> PartMeta {
  {
    part_number,
    description,
    supplier,
    supplier_url,
    material,
    process,
    finish,
    unit_cost_usd,
    notes,
    print_bed_orient,
    single_body_print,
    bom_quantity,
    detail,
  }
}

///|
/// Sets how many purchased pieces this body represents in the BOM.
pub fn PartMeta::with_bom_quantity(
  self : PartMeta,
  quantity : Int32,
) -> PartMeta {
  { ..self, bom_quantity: quantity, }
}

///|
/// Returns a copy tagged with the detail level the geometry was built at,
/// so assembly exports capped below this level can drop the body.
pub fn PartMeta::with_detail(
  self : PartMeta,
  detail : @step_common.DetailLevel,
) -> PartMeta {
  { ..self, detail: Some(detail), }
}

///|
/// Returns a copy with the print-bed orientation replaced.
pub fn PartMeta::with_print_bed_orient(
  self : PartMeta,
  orient : PrintBedOrient,
) -> PartMeta {
  { ..self, print_bed_orient: orient, }
}

///|
/// Export only one body for this part; the BOM quantity records the copies.
pub fn PartMeta::with_single_body_print(
  self : PartMeta,
  single_body_print : Bool,
) -> PartMeta {
  { ..self, single_body_print, }
}

///|
/// Returns a copy with the notes field replaced.
pub fn PartMeta::with_notes(self : PartMeta, notes : String) -> PartMeta {
  { ..self, notes, }
}

///|
/// Returns a copy with the supplier URL replaced.
pub fn PartMeta::with_supplier_url(
  self : PartMeta,
  supplier_url : String,
) -> PartMeta {
  { ..self, supplier_url, }
}

///|
/// A per-part purchasing override, typically loaded from an example's
/// `supplier-links.txt`. Empty fields keep the component's existing value.
pub(all) struct SupplierLink {
  /// Part number this override applies to; matched against `PartMeta::part_number`.
  part_number : String
  /// Supplier name; empty keeps the part's existing supplier.
  supplier : String
  /// Supplier URL; empty keeps the part's existing URL.
  supplier_url : String
  /// Notes for the part; empty keeps the existing notes.
  notes : String
  /// Unit cost in US dollars; `None` keeps the part's existing cost.
  unit_cost_usd : Double?
}

///|
/// Creates a supplier-link override; empty fields and missing costs are
/// ignored when applied via `Component::with_supplier_links`.
pub fn SupplierLink::new(
  part_number~ : String,
  supplier~ : String = "",
  supplier_url~ : String = "",
  notes~ : String = "",
  unit_cost_usd? : Double,
) -> SupplierLink {
  { part_number, supplier, supplier_url, notes, unit_cost_usd, }
}

///|
fn supplier_link_for(
  links : Array[SupplierLink],
  part_number : String,
) -> SupplierLink? {
  for link in links {
    if link.part_number == part_number {
      return Some(link)
    }
  }

  //
  None
}

///|
fn with_supplier_link(meta : PartMeta, links : Array[SupplierLink]) -> PartMeta {
  match supplier_link_for(links, meta.part_number) {
    Some(link) =>
      {
        ..meta,
        supplier: if link.supplier == "" {
          meta.supplier
        } else {
          link.supplier
        },
        supplier_url: if link.supplier_url == "" {
          meta.supplier_url
        } else {
          link.supplier_url
        },
        notes: if link.notes == "" {
          meta.notes
        } else {
          link.notes
        },
        unit_cost_usd: match link.unit_cost_usd {
          Some(cost) => cost
          None => meta.unit_cost_usd
        },
      }
    None => meta
  }
}

///|
/// Applies purchasing-link overrides throughout this component tree. Existing
/// values are kept when a link leaves a field empty.
pub fn Component::with_supplier_links(
  self : Component,
  links : Array[SupplierLink],
) -> Component {
  let bodies = self.bodies.map(fn(body) {
    match body.part {
      Some(meta) => { ..body, part: Some(with_supplier_link(meta, links)), }
      None => body
    }
  })
  let fasteners = self.fasteners.map(fn(fastener) {
    match fastener.part {
      Some(meta) => { ..fastener, part: Some(with_supplier_link(meta, links)), }
      None => fastener
    }
  })
  let part = match self.part {
    Some(meta) => Some(with_supplier_link(meta, links))
    None => None
  }
  let attachments = self.attachments.map(fn(att) {
    { ..att, child: att.child.with_supplier_links(links), }
  })

  //
  { ..self, bodies, fasteners, part, attachments, }
}

///|
/// The kind of hardware a fastener record describes.
pub(all) enum FastenerKind {
  Bolt
  Screw
  Nut
  Washer
  Insert
}

///|
/// A fastener schedule entry: thread, length, quantity, torque, and the parts
/// or mates it joins. `host` is the part the fastener clamps; it defaults so
/// every existing call site stays source compatible.
pub(all) struct Fastener {
  /// Unique fastener identifier; must be unique within the component.
  name : String
  /// Category of hardware, used to pick tools and torque checks.
  kind : FastenerKind
  /// Thread callout, e.g. `"M4"`; empty for non-threaded hardware.
  thread : String
  /// Grip length of the fastener in millimeters.
  length_mm : Double
  /// Thread engagement in the receiving part, mm.
  engagement_mm : Double
  /// Number of this fastener installed.
  quantity : Int32
  /// Installation torque in newton-meters; 0 when unspecified.
  torque_nm : Double
  /// Names of the components or joints this fastener secures; used to attach
  /// the fastener to attach steps and assembly checks.
  references : Array[String]
  /// Purchasable part metadata for BOM roll-up; `None` is reported by `Component::assembly_checks`.
  part : PartMeta?
  /// Name of the part this fastener clamps; defaults to empty so existing
  /// call sites stay source compatible.
  host : String
}

///|
/// Creates a fastener schedule entry; defaults model one unspecified item:
/// empty thread, zero length and torque, unit quantity.
pub fn Fastener::new(
  name : String,
  kind : FastenerKind,
  thread~ : String = "",
  length_mm~ : Double = 0.0,
  engagement_mm~ : Double = 0.0,
  quantity~ : Int32 = 1,
  torque_nm~ : Double = 0.0,
  references~ : Array[String] = [],
  part~ : PartMeta? = None,
  host~ : String = "",
) -> Fastener {
  {
    name,
    kind,
    thread,
    length_mm,
    engagement_mm,
    quantity,
    torque_nm,
    references,
    part,
    host,
  }
}

///|
/// Returns a copy with the purchasing metadata attached.
pub fn Fastener::with_part(self : Fastener, part : PartMeta) -> Fastener {
  { ..self, part: Some(part), }
}

///|
/// A typed interface exposed by a component.
pub(all) enum PortKind {
  Mechanical
  Power
  Signal
  Bus
  Fluid
  Sensor
  Ground
}

///|
/// A named interface point on a component; `spec` carries the free-form details.
pub(all) struct Port {
  /// Connector or interface name, unique per component; duplicates are
  /// reported by `Component::assembly_checks`.
  name : String
  /// Broad interface category.
  kind : PortKind
  /// Free-form specification, e.g. voltage, pinout, or protocol; empty when unspecified.
  spec : String
}

///|
/// Creates a port; `spec` defaults to empty.
pub fn Port::new(name : String, kind : PortKind, spec~ : String = "") -> Port {
  { name, kind, spec, }
}

///|
/// A fit record: nominal size plus the allowed range.
pub(all) enum FitClass {
  Nominal
  Clearance
  Transition
  Interference
}

///|
/// A named fit with a nominal size and the allowed tolerance range.
pub(all) struct Fit {
  /// Fit identifier, unique per component; duplicates are reported by `Component::assembly_checks`.
  name : String
  /// Fit class: nominal, clearance, transition, or interference.
  fit_class : FitClass
  /// Nominal (design) size in millimeters; must lie within `[min_mm, max_mm]`.
  nominal_mm : Double
  /// Lower allowed limit in millimeters.
  min_mm : Double
  /// Upper allowed limit in millimeters.
  max_mm : Double
}

///|
/// Creates a fit record; unspecified limits default to 0.
pub fn Fit::new(
  name : String,
  fit_class : FitClass,
  nominal_mm~ : Double = 0.0,
  min_mm~ : Double = 0.0,
  max_mm~ : Double = 0.0,
) -> Fit {
  { name, fit_class, nominal_mm, min_mm, max_mm, }
}

///|
/// A declared tolerance chain: the fits whose ranges stack up along one
/// dimension, named in chain order.
///
/// A chain is declared, never discovered: only the fits named here enter the
/// analysis. Declare one with `Component::with_stack_chain` and evaluate it
/// with `Component::stack_up`.
pub(all) struct StackChain {
  /// Fit names in chain order; each must match a `Fit` on the component that
  /// declares the chain.
  names : Array[String]
  /// Limit in millimeters for the worst-case total, or `None` to report the
  /// totals without a pass/fail verdict.
  limit_mm : Double?
}

///|
/// One gap's contribution to a declared stack-up.
pub(all) struct StackGap {
  /// The fit's name, exactly as declared in the chain.
  name : String
  /// The fit's nominal size in millimeters; reported, never summed.
  nominal_mm : Double
  /// Half-range in millimeters, `(max_mm - min_mm) / 2`: the amount both
  /// totals add for this gap.
  half_range_mm : Double
}

///|
/// One declared stack-up: per-gap contributions, the two totals, and every
/// named fit that could not be analyzed.
///
/// The assumptions are stated so a reader can judge the numbers:
///
/// - The gaps are independent. No shared datum error and no correlation
///   between gaps is modeled.
/// - Each `Fit` contributes a symmetric half-range `(max_mm - min_mm) / 2`
///   about its nominal. A nominal that sits off-center inside its own range
///   is reported but does not shift that gap's contribution.
/// - No thermal expansion, elastic deflection, wear, or process distribution
///   is modeled. `rss_mm` is the root sum square of the half-ranges, not a
///   statistical tolerance interval and not a capability index.
/// - Only a declared chain is analyzed. A fit that is not named contributes
///   nothing, and no chain is inferred from the component's fits.
/// - A named fit that is missing from the component, or whose range is
///   inverted (`min_mm > max_mm`), is reported in `errors` and excluded from
///   both totals instead of silently contributing zero.
pub(all) struct StackUp {
  /// Contributions in chain order; a gap with an error is omitted.
  gaps : Array[StackGap]
  /// Arithmetic sum of the gaps' `half_range_mm`, in millimeters.
  worst_case_mm : Double
  /// Root sum square of the gaps' `half_range_mm`, in millimeters.
  rss_mm : Double
  /// The chain's declared limit in millimeters, or `None` when the chain
  /// declares no limit.
  limit_mm : Double?
  /// One message per named fit that could not be analyzed.
  errors : Array[String]
  /// True when `errors` is empty and, if a limit is declared, the worst case
  /// is within it.
  ok : Bool
}

///|
/// The declared chain's fit name lookup: the first fit with that name, or
/// `None`. Duplicate fit names are reported separately by
/// `Component::assembly_checks`.
fn Component::stack_fit_named(self : Component, name : String) -> Fit? {
  for fit in self.fits {
    if fit.name == name {
      return Some(fit)
    }
  }

  //
  None
}

///|
/// Declares a tolerance stack-up chain over this component's fits.
///
/// `names` are fit names in chain order; `limit_mm` is an optional limit on the
/// worst-case total. Declaring a chain replaces any chain declared before it,
/// and the chain is analyzed only by `Component::stack_up`. Nothing is
/// discovered: a fit that is not named here never enters a stack-up.
pub fn Component::with_stack_chain(
  self : Component,
  names~ : Array[String],
  limit_mm? : Double,
) -> Component {
  { ..self, stack_chain: Some({ names, limit_mm, }), }
}

///|
/// Stacks up the declared tolerance chain: one contribution per named fit, the
/// arithmetic worst case, and the root-sum-square total.
///
/// Returns an empty, passing result when no chain is declared (see
/// `Component::with_stack_chain`); it never guesses a chain from the
/// component's fits. See `StackUp` for the assumptions the two totals rest on,
/// and for what happens to a named fit that is missing or inverted.
pub fn Component::stack_up(self : Component) -> StackUp {
  let gaps : Array[StackGap] = []
  let errors : Array[String] = []
  let names : Array[String] = match self.stack_chain {
    Some(chain) => chain.names
    None => []
  }
  let limit_mm : Double? = match self.stack_chain {
    Some(chain) => chain.limit_mm
    None => None
  }
  for name in names {
    match self.stack_fit_named(name) {
      None => errors.push("gap '" + name + "' names no fit on this component")
      Some(fit) =>
        if fit.min_mm > fit.max_mm {
          errors.push(
            "gap '" +
            name +
            "' has an inverted range: min " +
            fit.min_mm.to_string() +
            " mm exceeds max " +
            fit.max_mm.to_string() +
            " mm",
          )
        } else {
          gaps.push({
            name,
            nominal_mm: fit.nominal_mm,
            half_range_mm: (fit.max_mm - fit.min_mm) / 2.0,
          })
        }
    }
  }
  let mut worst_case_mm = 0.0
  let mut sum_of_squares = 0.0
  for gap in gaps {
    worst_case_mm = worst_case_mm + gap.half_range_mm
    sum_of_squares = sum_of_squares + gap.half_range_mm * gap.half_range_mm
  }
  let rss_mm = sum_of_squares.sqrt()
  let within_limit = match limit_mm {
    Some(limit) => worst_case_mm <= limit
    None => true
  }

  //
  {
    gaps,
    worst_case_mm,
    rss_mm,
    limit_mm,
    errors,
    ok: errors.is_empty() && within_limit,
  }
}

///|
/// One aggregated bill-of-materials line.
pub(all) struct BomLine {
  /// Part number this line aggregates.
  part_number : String
  /// Description from the source part metadata.
  description : String
  /// Total number of units aggregated across the tree.
  quantity : Int32
  /// Supplier name from the source part metadata.
  supplier : String
  /// Supplier URL from the source part metadata.
  supplier_url : String
  /// Material from the source part metadata.
  material : String
  /// Manufacturing process from the source part metadata.
  process : String
  /// Finish from the source part metadata.
  finish : String
  /// Per-unit cost in US dollars, rounded to cents.
  unit_cost_usd : Double
  /// `unit_cost_usd` times `quantity`, rounded to cents.
  total_cost_usd : Double
  /// Notes from the source part metadata.
  notes : String
}

///|
/// A bill of materials: aggregated part lines and a count of bodies without
/// part metadata (explicit placeholders).
pub(all) struct Bom {
  /// Aggregated lines, one per part number.
  lines : Array[BomLine]
  /// Count of bodies or fasteners seen with no part metadata; not priced.
  mut unassigned : Int32
}

///|
/// Creates an empty bill of materials.
pub fn Bom::new() -> Bom {
  { lines: [], unassigned: 0, }
}

///|
/// Adds `quantity` of `part`, aggregating by part number.
pub fn Bom::add(self : Bom, part : PartMeta, quantity : Int32) -> Unit {
  if quantity <= 0 {
    return
  }
  for i in 0..<self.lines.length() {
    if self.lines[i].part_number == part.part_number {
      let line = self.lines[i]
      let total_qty = line.quantity + quantity
      self.lines[i] = {
        ..line,
        quantity: total_qty,
        total_cost_usd: round2(line.unit_cost_usd * total_qty.to_double()),
      }
      return
    }
  }
  self.lines.push({
    part_number: part.part_number,
    description: part.description,
    quantity,
    supplier: part.supplier,
    supplier_url: part.supplier_url,
    material: part.material,
    process: part.process,
    finish: part.finish,
    unit_cost_usd: round2(part.unit_cost_usd),
    total_cost_usd: round2(part.unit_cost_usd * quantity.to_double()),
    notes: part.notes,
  })
}

///|
/// Counts a body or fastener that has no `PartMeta`.
pub fn Bom::add_unassigned(self : Bom, quantity : Int32) -> Unit {
  self.unassigned = self.unassigned + quantity
}

///|
/// Sum of `total_cost_usd` across all lines, in US dollars.
pub fn Bom::total_cost_usd(self : Bom) -> Double {
  self.lines.fold(init=0.0, fn(acc, line) { acc + line.total_cost_usd })
}

///|
fn csv_field(value : String) -> String {
  "\"" + value.replace(old="\"", new="\"\"") + "\""
}

///|
fn csv_row(fields : Array[String]) -> String {
  fields.fold(init="", fn(acc, field) {
    if acc == "" {
      field
    } else {
      acc + "," + field
    }
  })
}

///|
/// Renders the bill of materials as CSV with a header and a final newline.
pub fn Bom::to_csv(self : Bom) -> String {
  let header : Array[String] = [
    "part_number", "description", "quantity", "supplier", "supplier_url", "material",
    "process", "finish", "unit_cost_usd", "total_cost_usd", "notes",
  ]
  let rows : Array[String] = [csv_row(header.map(fn(v) { csv_field(v) }))]
  for line in self.lines {
    rows.push(
      csv_row([
        csv_field(line.part_number),
        csv_field(line.description),
        line.quantity.to_string(),
        csv_field(line.supplier),
        csv_field(line.supplier_url),
        csv_field(line.material),
        csv_field(line.process),
        csv_field(line.finish),
        csv_field(line.unit_cost_usd.to_string()),
        csv_field(line.total_cost_usd.to_string()),
        csv_field(line.notes),
      ]),
    )
  }
  if self.unassigned > 0 {
    rows.push(
      csv_row([
        csv_field(""),
        csv_field("UNASSIGNED"),
        self.unassigned.to_string(),
        csv_field(""),
        csv_field(""),
        csv_field(""),
        csv_field(""),
        csv_field("0.0"),
        csv_field("0.0"),
        csv_field("bodies or fasteners without PartMeta"),
      ]),
    )
  }

  //
  rows.fold(init="", fn(acc, row) { acc + row + "\n" })
}

///|
/// Builds the bill of materials for this component tree.
///
/// A component with `part` is treated as a purchased/assembled item: its own
/// bodies are represented by that part, while attachments marked
/// `bom_external` (the default) are still collected. Internal attachments such
/// as a motor's rotor are marked non-external and are not counted separately.
pub fn Component::bom(self : Component) -> Bom {
  let bom = Bom::new()
  self.collect_bom(bom, false)

  //
  bom
}

///|
/// Convenience: the bill of materials as CSV.
pub fn Component::to_bom_csv(self : Component) -> String {
  self.bom().to_csv()
}

///|
fn Component::collect_bom(
  self : Component,
  bom : Bom,
  skip_bodies : Bool,
) -> Unit {
  let is_part = self.part is Some(_)
  // `skip_bodies` means this component is internal to a purchased item (for
  // example the rotor or bearings inside a motor). Its own part number and
  // fasteners are part of that purchased item, so none of them are counted
  // again as separate BOM lines.
  if !skip_bodies {
    if is_part {
      match self.part {
        Some(part) => bom.add(part, part.bom_quantity)
        None => ()
      }
    } else {
      for body in self.bodies {
        match body.part {
          Some(part) => bom.add(part, part.bom_quantity)
          None => bom.add_unassigned(1)
        }
      }
    }
    for fastener in self.fasteners {
      match fastener.part {
        Some(part) => bom.add(part, fastener.quantity)
        None => bom.add_unassigned(fastener.quantity)
      }
    }
  }
  for att in self.attachments {
    let child_skip = if att.bom_external {
      false
    } else {
      skip_bodies || is_part
    }
    att.child.collect_bom(bom, child_skip)
  }
}

///|
/// Sets purchasing/manufacturing metadata for the whole component.
pub fn Component::with_part(self : Component, part : PartMeta) -> Component {
  { ..self, part: Some(part), }
}

///|
/// Adds a typed interface port.
pub fn Component::add_port(self : Component, port : Port) -> Component {
  self.ports.push(port)

  //
  self
}

///|
/// Adds a fastener schedule entry.
pub fn Component::add_fastener(
  self : Component,
  fastener : Fastener,
) -> Component {
  self.fasteners.push(fastener)

  //
  self
}

///|
/// Adds an explicit fit record.
pub fn Component::add_fit(self : Component, fit : Fit) -> Component {
  self.fits.push(fit)

  //
  self
}

///|
/// One step in a derived assembly plan: a fastener installation or a child
/// attachment, numbered in the order the tree should be built.
pub(all) struct AssemblyStep {
  /// 1-based position of this step in the build order.
  sequence : Int32
  /// Human-readable instruction, e.g. `Install M4x12 SHCS` or `Attach rotor to hub`.
  title : String
  /// Slash-separated path from the root component.
  component : String
  /// The joint used to attach this component, when this is an attach step.
  joint : String?
  /// Fastener schedule entries installed in this step.
  fasteners : Array[String]
  /// Tools required by those fasteners.
  tools : Array[String]
  /// Free-form extra guidance for the builder; empty when there is nothing to add.
  notes : String
}

///|
/// Creates an assembly step; `sequence` is the 1-based build order and
/// `component` the slash-separated path used in the plan output.
pub fn AssemblyStep::new(
  sequence : Int32,
  title : String,
  component~ : String,
  joint~ : String? = None,
  fasteners~ : Array[String] = [],
  tools~ : Array[String] = [],
  notes~ : String = "",
) -> AssemblyStep {
  { sequence, title, component, joint, fasteners, tools, notes, }
}

///|
/// Renders one step as a single human-readable line.
pub fn AssemblyStep::to_line(self : AssemblyStep) -> String {
  let joint = match self.joint {
    Some(name) => " (" + name + ")"
    None => ""
  }
  let fasteners = if self.fasteners.length() == 0 {
    ""
  } else {
    ", fasteners: " + array_join(self.fasteners, ", ")
  }
  let tools = if self.tools.length() == 0 {
    ""
  } else {
    " [" + array_join(self.tools, ", ") + "]"
  }
  let notes = if self.notes == "" { "" } else { " -- " + self.notes }

  //
  self.sequence.to_string() +
  ". " +
  self.title +
  " @ " +
  leaf_name(self.component) +
  joint +
  fasteners +
  tools +
  notes
}

///|
/// The last slash-separated segment of a component path.
fn leaf_name(path : String) -> String {
  path.split("/").fold(init="", fn(_, part) { part.to_owned() })
}

///|
fn array_has(items : Array[String], item : String) -> Bool {
  items.fold(init=false, fn(acc, value) { acc || value == item })
}

///|
fn array_join(items : Array[String], separator : String) -> String {
  items.fold(init="", fn(acc, item) {
    if acc == "" {
      item
    } else {
      acc + separator + item
    }
  })
}

///|
/// Hex-key size for a metric socket-head thread, using the standard sizes.
fn hex_key_for_thread(thread : String) -> String {
  match thread {
    "M2" => "1.5 mm hex key"
    "M2.5" => "2 mm hex key"
    "M3" => "2.5 mm hex key"
    "M4" => "3 mm hex key"
    "M5" => "4 mm hex key"
    "M6" => "5 mm hex key"
    "M8" => "6 mm hex key"
    "M10" => "8 mm hex key"
    _ => "hex key"
  }
}

///|
fn tool_for_fastener(fastener : Fastener) -> String {
  match fastener.kind {
    Bolt | Screw => hex_key_for_thread(fastener.thread)
    Nut => "wrench"
    Washer => "hand tools"
    Insert => "soldering iron"
  }
}

///|
fn fastener_note(fastener : Fastener) -> String {
  let quantity = fastener.quantity.to_string()
  let thread = if fastener.thread == "" { "" } else { " " + fastener.thread }
  let length = if fastener.length_mm > 0.0 {
    " x " + fastener.length_mm.to_string() + " mm"
  } else {
    ""
  }
  let torque = if fastener.torque_nm > 0.0 {
    ", " + fastener.torque_nm.to_string() + " N·m"
  } else {
    ""
  }

  //
  quantity + " x" + thread + length + torque
}

///|
fn Component::collect_component_names(
  self : Component,
  names : Array[String],
) -> Unit {
  names.push(self.name)
  for att in self.attachments {
    // A fastener that references the joint that installs it is a mounting
    // fastener, so it belongs to the attach step rather than this component's
    // internal build.
    names.push(att.joint_name)
    att.child.collect_component_names(names)
  }
}

///|
/// A fastener is a mounting fastener when it references another component in
/// the tree; otherwise it is installed while building its own component.
fn fastener_is_mounting(
  fastener : Fastener,
  self_name : String,
  component_names : Array[String],
) -> Bool {
  fastener.references.fold(init=false, fn(acc, reference) {
    acc || (reference != self_name && array_has(component_names, reference))
  })
}

///|
/// Builds the assembly plan by walking the tree depth first.
///
/// A component's own (internal) fasteners are installed first, then each child
/// is built and attached, so children are complete before they are installed.
/// A fastener that references another component in the tree is installed with
/// the attach step that joins those two components.
pub fn Component::assembly_plan(self : Component) -> Array[AssemblyStep] {
  let component_names : Array[String] = []
  self.collect_component_names(component_names)
  let steps : Array[AssemblyStep] = []
  self.collect_assembly_steps(self.name, component_names, steps)

  //
  steps
}

///|
/// The assembly plan as one numbered line per step.
pub fn Component::assembly_plan_text(self : Component) -> String {
  self
  .assembly_plan()
  .fold(init="", fn(acc, step) { acc + step.to_line() + "\n" })
}

///|
fn Component::collect_assembly_steps(
  self : Component,
  path : String,
  component_names : Array[String],
  steps : Array[AssemblyStep],
) -> Unit {
  let attach_fasteners : Array[String] = []
  for att in self.attachments {
    for fastener in self.fasteners {
      if fastener.references.fold(init=false, fn(acc, reference) {
          acc || reference == att.child.name || reference == att.joint_name
        }) {
        if !array_has(attach_fasteners, fastener.name) {
          attach_fasteners.push(fastener.name)
        }
      }
    }
  }
  for fastener in self.fasteners {
    if !fastener_is_mounting(fastener, self.name, component_names) &&
      !array_has(attach_fasteners, fastener.name) {
      let tools : Array[String] = [tool_for_fastener(fastener)]
      steps.push(
        AssemblyStep::new(
          steps.length() + 1,
          "Install " + fastener.name,
          component=path,
          fasteners=[fastener.name],
          tools~,
          notes=fastener_note(fastener),
        ),
      )
    }
  }
  for att in self.attachments {
    let child_path = path + "/" + att.child.name
    att.child.collect_assembly_steps(child_path, component_names, steps)
    let used_fasteners : Array[String] = []
    let tools : Array[String] = []
    for fastener in att.child.fasteners {
      if fastener.references.fold(init=false, fn(acc, reference) {
          acc || reference == self.name || reference == att.joint_name
        }) {
        used_fasteners.push(fastener.name)
        let tool = tool_for_fastener(fastener)
        if !array_has(tools, tool) {
          tools.push(tool)
        }
      }
    }
    for fastener in self.fasteners {
      if fastener.references.fold(init=false, fn(acc, reference) {
          acc || reference == att.child.name || reference == att.joint_name
        }) {
        if !array_has(used_fasteners, fastener.name) {
          used_fasteners.push(fastener.name)
        }
        let tool = tool_for_fastener(fastener)
        if !array_has(tools, tool) {
          tools.push(tool)
        }
      }
    }
    steps.push(
      AssemblyStep::new(
        steps.length() + 1,
        "Attach " + att.child.name + " to " + self.name,
        component=child_path,
        joint=Some(att.joint_name),
        fasteners=used_fasteners,
        tools~,
        notes="mate " +
          self.name +
          "/" +
          att.spec.pair.parent +
          " -> " +
          att.child.name +
          "/" +
          att.spec.pair.child,
      ),
    )
  }
}

///|
/// Checks the hardware data for problems that would make the assembly
/// unbuildable: bad fastener lengths/engagement/torque, missing parts, invalid
/// fits, and duplicate names.  Returns one message per problem; an empty array
/// means the data is consistent.
pub fn Component::assembly_checks(
  self : Component,
  bed~ : PrintBedSpec = PrintBedSpec::default(),
) -> Array[String] {
  let warnings : Array[String] = []
  self.collect_assembly_checks(self.name, false, warnings)
  for part in self.printable_parts() {
    match part.bbox_mm() {
      Some((w, d, h)) =>
        if !bed.fits(w, d, h) {
          warnings.push(
            self.name +
            ": printable part '" +
            part.part_number +
            "' bbox " +
            part.bbox_label() +
            " mm exceeds the print bed " +
            bed.describe() +
            " mm",
          )
        }
      None => ()
    }
  }
  for warning in self.rl_task_checks() {
    warnings.push(warning)
  }

  //
  warnings
}

///|
fn Component::collect_assembly_checks(
  self : Component,
  path : String,
  covered_by_part : Bool,
  warnings : Array[String],
) -> Unit {
  let self_is_part = match self.part {
    Some(_) => true
    None => false
  }
  let self_covered = covered_by_part || self_is_part
  let seen_fasteners : Array[String] = []
  for fastener in self.fasteners {
    if array_has(seen_fasteners, fastener.name) {
      warnings.push(path + ": duplicate fastener name '" + fastener.name + "'")
    } else {
      seen_fasteners.push(fastener.name)
    }
    if fastener.quantity <= 0 {
      warnings.push(
        path +
        ": fastener '" +
        fastener.name +
        "' has quantity " +
        fastener.quantity.to_string(),
      )
    }
    if fastener.length_mm <= 0.0 {
      warnings.push(path + ": fastener '" + fastener.name + "' has no length")
    }
    if fastener.engagement_mm <= 0.0 {
      warnings.push(
        path + ": fastener '" + fastener.name + "' has no thread engagement",
      )
    } else if fastener.length_mm > 0.0 &&
      fastener.engagement_mm > fastener.length_mm {
      warnings.push(
        path +
        ": fastener '" +
        fastener.name +
        "' engages " +
        fastener.engagement_mm.to_string() +
        " mm of a " +
        fastener.length_mm.to_string() +
        " mm screw",
      )
    }
    match fastener.kind {
      Bolt | Screw =>
        if fastener.torque_nm <= 0.0 {
          warnings.push(
            path + ": fastener '" + fastener.name + "' has no torque",
          )
        }
      _ => ()
    }
    if fastener.references.length() == 0 {
      warnings.push(
        path + ": fastener '" + fastener.name + "' has no references",
      )
    }
    match fastener.part {
      None =>
        warnings.push(
          path + ": fastener '" + fastener.name + "' has no PartMeta",
        )
      Some(_) => ()
    }
  }
  let seen_ports : Array[String] = []
  for port in self.ports {
    if array_has(seen_ports, port.name) {
      warnings.push(path + ": duplicate port name '" + port.name + "'")
    } else {
      seen_ports.push(port.name)
    }
  }
  let seen_fits : Array[String] = []
  for fit in self.fits {
    if array_has(seen_fits, fit.name) {
      warnings.push(path + ": duplicate fit name '" + fit.name + "'")
    } else {
      seen_fits.push(fit.name)
    }
    if fit.min_mm > fit.max_mm {
      warnings.push(path + ": fit '" + fit.name + "' has min > max")
    } else if fit.nominal_mm < fit.min_mm || fit.nominal_mm > fit.max_mm {
      warnings.push(
        path +
        ": fit '" +
        fit.name +
        "' nominal " +
        fit.nominal_mm.to_string() +
        " mm is outside [" +
        fit.min_mm.to_string() +
        ", " +
        fit.max_mm.to_string() +
        "] mm",
      )
    }
  }
  if !self_covered {
    for body in self.bodies {
      match body.part {
        None =>
          warnings.push(path + ": body '" + body.name + "' has no PartMeta")
        Some(_) => ()
      }
    }
  }
  self.collect_electronics_checks(path, warnings)
  for att in self.attachments {
    // Validate an explicitly paired mate when both connectors resolve. Generic
    // default `origin` mates are universal and pass trivially.
    match
      (
        self.mates.get(att.spec.pair.parent),
        att.child.mates.get(att.spec.pair.child),
      ) {
      (Some(parent_mate), Some(child_mate)) =>
        match
          @step_common.MatePair::validate(
            att.spec.pair,
            parent_mate,
            child_mate,
          ) {
          Ok(_) => ()
          Err(error) =>
            warnings.push(
              path +
              ": joint '" +
              att.joint_name +
              "' mate '" +
              att.spec.pair.parent +
              "' -> '" +
              att.spec.pair.child +
              "': " +
              error.message(),
            )
        }
      _ => ()
    }
    // An internal attachment belongs to this purchased/assembled item; an
    // external one is a separate item even when the parent has a part.
    let child_covered = if att.bom_external { false } else { self_covered }
    att.child.collect_assembly_checks(
      path + "/" + att.child.name,
      child_covered,
      warnings,
    )
  }
}
