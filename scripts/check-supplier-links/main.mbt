///|
/// Check that every purchased BOM line in a build package has a supplier link.
///
/// Usage:
///   moon run scripts/check-supplier-links -- build/01
///   moon run scripts/check-supplier-links -- build/01/bom.csv
///   moon run scripts/check-supplier-links -- build/01 --quiet

///|
/// RFC 4180 CSV line parser (handles quoted fields and escaped `""` quotes).
fn parse_csv_line(line : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let chars = line.to_array()
  let mut i = 0
  let mut in_quotes = false
  while i < chars.length() {
    let ch = chars[i]
    if in_quotes {
      if ch == '"' {
        if i + 1 < chars.length() && chars[i + 1] == '"' {
          sb.write_char('"')
          i = i + 2
          continue
        } else {
          in_quotes = false
        }
      } else {
        sb.write_char(ch)
      }
    } else if ch == '"' {
      in_quotes = true
    } else if ch == ',' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
    i = i + 1
  }
  out.push(sb.to_string())
  out
}

///|
fn parse_csv_rows(text : String) -> Array[Map[String, String]] {
  let rows : Array[Map[String, String]] = []
  let lines = text.split("\n").collect()
  if lines.length() == 0 {
    return rows
  }
  let headers = parse_csv_line(lines[0].to_owned())
  for i in 1..<lines.length() {
    let raw = lines[i].to_owned()
    if raw.trim().length() == 0 {
      continue
    }
    let cols = parse_csv_line(raw)
    let row : Map[String, String] = Map([])
    for j in 0..<headers.length() {
      let val = if j < cols.length() { cols[j] } else { "" }
      row.set(headers[j].trim().to_owned(), val)
    }
    rows.push(row)
  }
  rows
}

///|
fn is_purchased(row : Map[String, String]) -> Bool {
  row.get("process").unwrap_or("").trim().to_lower() == "purchased"
}

///|
fn is_linked(row : Map[String, String]) -> Bool {
  let supplier = row.get("supplier").unwrap_or("").trim().to_owned()
  let url = row.get("supplier_url").unwrap_or("").trim().to_owned()
  supplier != "" && supplier != "generic" && url != "" && url != "-"
}

///|
fn parent_dir(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  if last_slash > 0 {
    path.unsafe_substring(start=0, end=last_slash)
  } else {
    "."
  }
}

///|
fn base_name(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  if last_slash >= 0 {
    path.unsafe_substring(start=last_slash + 1, end=path.length())
  } else {
    path
  }
}

///|
async fn example_hint(build_dir : String) -> String {
  let name = base_name(build_dir)
  let entries = @fs.readdir("examples") catch { _ => [] }
  entries.sort()
  for entry in entries {
    if entry.has_prefix(name + "_") || entry.has_prefix(name + "-") {
      return "examples/\{entry}/supplier-links.txt"
    }
  }
  "examples/<example>/supplier-links.txt"
}

///|
async fn main {
  let args = @env.args()
  let mut quiet = false
  let mut target = ""
  for i in 1..<args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      println(
        "Usage: moon run scripts/check-supplier-links -- <build_dir|bom.csv> [--quiet]",
      )
      return
    } else if arg == "--quiet" {
      quiet = true
    } else if !arg.has_prefix("-") {
      target = arg
    }
  }
  if target == "" {
    println("error: missing path argument")
    @env.exit(2)
    return
  }

  let kind = @fs.kind(target) catch { _ => @fs.FileKind::Regular }
  let bom_path = if kind == @fs.FileKind::Directory {
    target + "/bom.csv"
  } else {
    target
  }
  if !@fs.exists(bom_path) {
    println("error: BOM not found: \{bom_path}")
    @env.exit(2)
    return
  }

  let text = (@fs.read_file(bom_path) catch {
    err => {
      println("error: cannot read \{bom_path}: \{err}")
      @env.exit(2)
      return
    }
  }).text() catch {
    err => {
      println("error: cannot decode \{bom_path}: \{err}")
      @env.exit(2)
      return
    }
  }
  let rows = parse_csv_rows(text)
  let purchased = rows.filter(is_purchased)
  let missing = purchased.filter(fn(r) { !is_linked(r) })
  if missing.length() > 0 {
    println("Missing purchase links in \{bom_path}:")
    for row in missing {
      let pn = row.get("part_number").unwrap_or("?")
      let qty = row.get("quantity").unwrap_or("?")
      let desc = row.get("description").unwrap_or("")
      println("  - \{pn} (qty \{qty}): \{desc}")
    }
    let build_dir = parent_dir(bom_path)
    println("")
    println("Add them to \{example_hint(build_dir)}")
    println(
      "Format: part_number | supplier | supplier_url | notes | unit_cost_usd",
    )
    println("Then rebuild: ./build-part.sh " + base_name(build_dir))
    println("Guide: .claude/skills/sourcing-parts/SKILL.md")
    @env.exit(1)
    return
  }

  if !quiet {
    println(
      "OK: all \{purchased.length()} purchased BOM lines in \{bom_path} have a supplier and URL.",
    )
  }
}
