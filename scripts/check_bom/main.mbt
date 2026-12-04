///|
/// Check a build package's BOM against its fastener schedule and the example's
/// `supplier-links.txt`.
///
/// Usage:
///   moon run scripts/check_bom -- [build/<example> | path/to/bom.csv]

///|
fn bom_usage() -> Unit {
  println(
    "usage: moon run scripts/check_bom -- [build/<example> | path/to/bom.csv]",
  )
  println("")
  println("Cross-checks bom.csv, fasteners.csv, and the example's")
  println("supplier-links.txt: every purchased part has a link, every link")
  println("belongs to a purchased part, unit costs agree, fastener lengths")
  println("match their part numbers, and fastener counts fit the BOM.")
  println(
    "With --strict, a supplier link for a part outside this BOM fails too.",
  )
}

///|
/// csv_rows parses RFC 4180 CSV text (quoted fields, doubled quotes) into rows.
pub fn csv_rows(text : String) -> Array[Array[String]] {
  let rows : Array[Array[String]] = []
  let fields : Array[String] = []
  let mut field = ""
  let mut quoted = false
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0

  //
  while i < n {
    let ch = chars[i]
    if quoted {
      if ch == '"' {
        if i + 1 < n && chars[i + 1] == '"' {
          field = field + "\""
          i += 1
        } else {
          quoted = false
        }
      } else {
        field = field + ch.to_string()
      }
    } else if ch == '"' && field == "" {
      quoted = true
    } else if ch == ',' {
      fields.push(field)
      field = ""
    } else if ch == '\n' {
      // End of row; skip blank lines.
      fields.push(field)
      if fields.length() > 1 || fields[0] != "" {
        rows.push([..fields])
      }
      fields.clear()
      field = ""
    } else if ch != '\r' {
      field = field + ch.to_string()
    }
    i += 1
  }

  //
  // A final row without a trailing newline.
  if field != "" || fields.length() > 0 {
    fields.push(field)
    if fields.length() > 1 || fields[0] != "" {
      rows.push([..fields])
    }
  }

  //
  rows
}

///|
/// csv_table turns CSV text into rows keyed by their header names.
fn csv_table(text : String) -> Array[Map[String, String]] {
  let rows = csv_rows(text)
  if rows.length() == 0 {
    return []
  }
  let header = rows[0]

  //
  let out : Array[Map[String, String]] = []

  //
  for r in 1..<rows.length() {
    let row = rows[r]
    let record : Map[String, String] = Map([])
    for i, name in header {
      record.set(name, if i < row.length() { row[i] } else { "" })
    }
    out.push(record)
  }

  //
  out
}

///|
/// bom_number parses a CSV number, returning zero for an empty field.
fn bom_number(text : String) -> Double {
  @string.parse_double(text.trim()) catch {
    _ => 0.0
  }
}

///|
/// bom_is_digit is true for a decimal digit or a decimal point.
fn bom_is_digit(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') || ch == '.'
}

///|
/// bom_metric_length reads the millimeter length out of a metric screw part
/// number such as `ISO4762-M3x12` (an `M`, a size, an `x`, a length);
/// returns `None` for anything else.
pub fn bom_metric_length(part_number : String) -> Double? {
  let chars = part_number.to_array()
  let n = chars.length()
  let mut i = 0
  let mut found = None
  while i < n - 1 && found is None {
    if chars[i] != 'M' {
      i += 1
      continue
    }

    //
    // Thread size between the `M` and the `x`.
    let mut j = i + 1
    while j < n && bom_is_digit(chars[j]) {
      j += 1
    }
    if j == i + 1 || j >= n || chars[j] != 'x' {
      i += 1
      continue
    }

    //
    // Length after the `x`.
    let start = j + 1
    let mut end = start
    while end < n && bom_is_digit(chars[end]) {
      end += 1
    }
    if end > start {
      found = Some(bom_number(bom_between(part_number, start, Some(end))))
    }
  }

  //
  found
}

///|
/// bom_count parses a CSV integer, returning zero for an empty field.
fn bom_count(text : String) -> Int32 {
  @string.parse_int(text.trim()) catch {
    _ => 0
  }
}

///|
/// check_bom cross-checks the three files and returns one message per
/// problem; an empty result means the package is consistent. With
/// `strict`, a supplier link for a part that is not in the BOM is a problem
/// too (by default it is allowed for other build variants of the example).
pub fn check_bom(
  bom_csv : String,
  fasteners_csv : String,
  links_text : String,
  strict~ : Bool = false,
) -> Array[String] {
  let problems : Array[String] = []
  let links : Map[String, (String, Double?)] = Map([])
  for raw in links_text.split("\n") {
    let line = raw.trim().to_owned()
    if line == "" || line.has_prefix("#") {
      continue
    }
    let fields : Array[String] = line
      .split("|")
      .collect()
      .map(fn(f) { f.trim().to_owned() })
    if fields.length() != 5 {
      problems.push(
        "supplier-links: expected 5 fields (part, supplier, url, notes, cost) but found \{fields.length()}: \{line}",
      )
      continue
    }
    // A negative sentinel marks a cost that failed to parse.
    let parsed = @string.parse_double(fields[4]) catch { _ => -1.0 }
    let cost : Double? = if parsed < 0.0 { None } else { Some(parsed) }
    if cost is None {
      problems.push("supplier-links: cost is not a number: \{line}")
    }
    links.set(fields[0], (fields[2], cost))
  }

  //
  // 1. BOM lines against the supplier links.
  let bom = csv_table(bom_csv)
  let quantities : Map[String, Int32] = Map([])
  let seen : Map[String, Bool] = Map([])
  for row in bom {
    let pn = row.get("part_number").unwrap_or("")
    if pn == "" {
      problems.push(
        "bom: a line has no part number: \{row.get("description").unwrap_or("")}",
      )
      continue
    }
    if seen.contains(pn) {
      problems.push("bom: duplicate part number \{pn}")
    }
    seen.set(pn, true)
    quantities.set(pn, bom_count(row.get("quantity").unwrap_or("0")))
    if row.get("process").unwrap_or("") != "purchased" {
      continue
    }
    match links.get(pn) {
      None =>
        problems.push(
          "bom: purchased part \{pn} has no supplier-links.txt entry",
        )
      Some((url, link_cost)) => {
        if url == "" {
          problems.push("bom: purchased part \{pn} has an empty URL")
        }
        match link_cost {
          Some(cost) => {
            let bom_cost = bom_number(row.get("unit_cost_usd").unwrap_or(""))
            if (cost - bom_cost).abs() > 0.005 {
              problems.push(
                "cost: \{pn} costs \{bom_cost} in bom.csv but \{cost} in supplier-links.txt",
              )
            }
          }
          None => ()
        }
      }
    }
  }
  for pn, _ in links {
    // A link without a BOM line is usually a part used by another build
    // variant of the same example (a different motor, say), so it only
    // counts as a problem in strict mode.
    if strict && !seen.contains(pn) {
      problems.push("supplier-links: \{pn} is not in the BOM (stale link)")
    }
  }

  //
  // 2. Fastener schedule against the BOM, links, and part numbers.
  let fastener_qty : Map[String, Int32] = Map([])
  for row in csv_table(fasteners_csv) {
    let pn = row.get("part_number").unwrap_or("")
    let name = row.get("name").unwrap_or("?")
    if pn == "" {
      problems.push("fasteners: \{name} has no part number")
      continue
    }
    let quantity = bom_count(row.get("quantity").unwrap_or("0"))
    fastener_qty.set(pn, fastener_qty.get(pn).unwrap_or(0) + quantity)
    if !seen.contains(pn) {
      problems.push("fasteners: \{name} uses \{pn}, which is not in the BOM")
    } else if !links.contains(pn) {
      problems.push("fasteners: \{name} uses \{pn}, which has no supplier link")
    }
    let length = bom_number(row.get("length_mm").unwrap_or(""))
    let engagement = bom_number(row.get("engagement_mm").unwrap_or(""))
    if engagement > length {
      problems.push(
        "fasteners: \{name} engages \{engagement} mm in a \{length} mm long screw",
      )
    }
    match bom_metric_length(pn) {
      Some(named) =>
        if (named - length).abs() > 0.05 {
          problems.push(
            "fasteners: \{name} is \{length} mm long but its part number \{pn} says \{named} mm",
          )
        }
      None => ()
    }
  }
  for pn, count in fastener_qty {
    let stocked = quantities.get(pn).unwrap_or(0)
    if count > stocked {
      problems.push(
        "bom: fasteners need \{count} of \{pn} but the BOM lists \{stocked}",
      )
    }
  }

  //
  problems
}

///|
/// bom_last returns the index of the last `ch` in `text`, or `None`.
fn bom_last(text : String, ch : Char) -> Int32? {
  let chars = text.to_array()
  let mut i = chars.length() - 1
  while i >= 0 {
    if chars[i] == ch {
      return Some(i)
    }
    i -= 1
  }

  //
  None
}

///|
/// bom_between returns the characters of `text` from `start` up to `stop`
/// (exclusive), or to the end when `stop` is `None`.
fn bom_between(text : String, start : Int32, stop : Int32?) -> String {
  let chars = text.to_array()
  let end = match stop {
    Some(i) => i
    None => chars.length()
  }
  let mut out = ""
  let mut i = start
  while i < end {
    out = out + chars[i].to_string()
    i += 1
  }

  //
  out
}

///|
/// bom_example_number is the leading number of a build directory name such as
/// `build/13` or `build/13-home-blinds`, or `None`.
pub fn bom_example_number(build_dir : String) -> String? {
  let start = match bom_last(build_dir, '/') {
    Some(i) => i + 1
    None => 0
  }
  let dash = match bom_between(build_dir, start, None).find("-") {
    Some(i) => start + i
    None => build_dir.length()
  }
  let number = bom_between(build_dir, start, Some(dash))

  //
  if number.length() == 0 {
    None
  } else {
    Some(number)
  }
}

///|
/// bom_find_links locates the example directory's `supplier-links.txt` for a
/// build directory, from its leading example number.
async fn bom_find_links(build_dir : String) -> String? {
  let number = match bom_example_number(build_dir) {
    Some(n) => n
    None => return None
  }
  let entries = @fs.readdir("examples") catch { _ => [] }

  //
  for name in entries {
    if name.has_prefix(number + "-") {
      return Some("examples/" + name + "/supplier-links.txt")
    }
  }

  //
  None
}

///|
/// bom_parent_dir is everything before the last `/` in `path`, or `"."`.
fn bom_parent_dir(path : String) -> String {
  match bom_last(path, '/') {
    Some(i) => bom_between(path, 0, Some(i))
    None => "."
  }
}

///|
async fn main {
  let args = @env.args()
  if args.length() > 1 && (args[1] == "-h" || args[1] == "--help") {
    bom_usage()
    return
  }
  let mut strict = false
  let mut target = "build/13"
  for i, arg in args {
    if i == 0 {
      continue
    }
    if arg == "--strict" {
      strict = true
    } else {
      target = arg
    }
  }
  let bom_path = if target.has_suffix(".csv") {
    target
  } else {
    target + "/bom.csv"
  }
  let dir = bom_parent_dir(bom_path)

  //
  // 1. Read the three inputs.
  let bom_text = @fs.read_file(bom_path).text() catch {
    _ => {
      println("error: cannot read \{bom_path}")
      @env.exit(2)
      return
    }
  }
  let fasteners_text = @fs.read_file(dir + "/fasteners.csv").text() catch {
    _ => ""
  }
  let links_path = bom_find_links(dir)
  let links_text = match links_path {
    Some(path) => @fs.read_file(path).text() catch { _ => "" }
    None => ""
  }

  //
  // 2. Report.
  let problems = check_bom(bom_text, fasteners_text, links_text, strict~)
  if problems.length() == 0 {
    println("OK: \{bom_path}, fasteners.csv, and supplier-links.txt agree")
    return
  }
  for problem in problems {
    println("ERROR: \{problem}")
  }
  println("FAILED: \{problems.length()} BOM problem(s)")
  @env.exit(1)
}
