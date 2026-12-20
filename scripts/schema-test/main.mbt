///|
fn type_name(value : @json.Json) -> String {
  match value {
    @json.Json::Object(_) => "object"
    @json.Json::Array(_) => "array"
    @json.Json::String(_) => "string"
    @json.Json::Number(_, ..) => "number"
    @json.Json::True | @json.Json::False => "boolean"
    @json.Json::Null => "null"
  }
}

///|
fn matches_type(value : @json.Json, wanted : String) -> Bool {
  match wanted {
    "object" => value is @json.Json::Object(_)
    "array" => value is @json.Json::Array(_)
    "string" => value is @json.Json::String(_)
    "number" => value is @json.Json::Number(_, ..)
    "integer" =>
      match value {
        @json.Json::Number(n, ..) => n == n.floor() && n.is_finite()
        _ => false
      }
    "boolean" => value is (@json.Json::True | @json.Json::False)
    "null" => value is @json.Json::Null
    _ => false
  }
}

///|
fn as_string(value : @json.Json) -> String? {
  match value {
    @json.Json::String(s) => Some(s)
    _ => None
  }
}

///|
fn as_array(value : @json.Json) -> Array[@json.Json]? {
  match value {
    @json.Json::Array(items) => Some(items)
    _ => None
  }
}

///|
fn as_object(value : @json.Json) -> Map[String, @json.Json]? {
  match value {
    @json.Json::Object(map) => Some(map)
    _ => None
  }
}

///|
fn validate_value(
  value : @json.Json,
  schema : @json.Json,
  path : String,
  problems : Array[String],
) -> Unit {
  let smap = match as_object(schema) {
    Some(map) => map
    None => {
      problems.push(path + ": schema node is not an object")
      return
    }
  }
  match smap.get("oneOf") {
    Some(one_of) =>
      match as_array(one_of) {
        Some(branches) => {
          let mut matches = 0
          for branch in branches {
            let probe : Array[String] = []
            validate_value(value, branch, path, probe)
            if probe.is_empty() {
              matches += 1
            }
          }
          if matches != 1 {
            problems.push(
              path +
              ": expected exactly one matching variant of " +
              branches.length().to_string() +
              ", got " +
              type_name(value) +
              " " +
              value.stringify(),
            )
            return
          }
        }
        None => ()
      }
    None => ()
  }
  match smap.get("const") {
    Some(expected) =>
      if value != expected {
        problems.push(
          path +
          ": expected the constant " +
          expected.stringify() +
          ", got " +
          value.stringify(),
        )
      }
    None => ()
  }
  match smap.get("type") {
    Some(type_value) =>
      match as_string(type_value) {
        Some(wanted) =>
          if !matches_type(value, wanted) {
            problems.push(
              path +
              ": expected type " +
              wanted +
              ", got " +
              type_name(value) +
              " (" +
              value.stringify() +
              ")",
            )
            return
          }
        None =>
          match as_array(type_value) {
            Some(wanted_list) => {
              let mut ok = false
              for wanted_value in wanted_list {
                match as_string(wanted_value) {
                  Some(wanted) => if matches_type(value, wanted) { ok = true }
                  None => ()
                }
              }
              if !ok {
                problems.push(
                  path +
                  ": expected one of the listed types, got " +
                  type_name(value),
                )
                return
              }
            }
            None => ()
          }
      }
    None => ()
  }
  match value {
    @json.Json::Object(map) => {
      match smap.get("required") {
        Some(required) =>
          match as_array(required) {
            Some(reqs) =>
              for req in reqs {
                match as_string(req) {
                  Some(key) =>
                    match map.get(key) {
                      None =>
                        problems.push(
                          path + ": missing required key '" + key + "'",
                        )
                      Some(_) => ()
                    }
                  None => ()
                }
              }
            None => ()
          }
        None => ()
      }
      let props = match smap.get("properties") {
        Some(properties) => as_object(properties)
        None => None
      }
      let additional = smap.get("additionalProperties")
      let check_additional = fn(key : String, item : @json.Json) -> Unit {
        match additional {
          Some(@json.Json::False) =>
            problems.push(path + ": unexpected key '" + key + "'")
          Some(extra_schema) =>
            match extra_schema {
              @json.Json::Object(_) =>
                validate_value(item, extra_schema, path + "." + key, problems)
              _ => ()
            }
          None => ()
        }
      }
      map.each(fn(key, item) {
        match props {
          Some(property_map) =>
            match property_map.get(key) {
              Some(property_schema) =>
                validate_value(
                  item,
                  property_schema,
                  path + "." + key,
                  problems,
                )
              None => check_additional(key, item)
            }
          None => check_additional(key, item)
        }
      })
    }
    @json.Json::Array(items) => {
      match smap.get("minItems") {
        Some(@json.Json::Number(min_items, ..)) =>
          if items.length().to_double() < min_items {
            problems.push(
              path +
              ": expected at least " +
              min_items.to_string() +
              " items, got " +
              items.length().to_string(),
            )
          }
        _ => ()
      }
      match smap.get("maxItems") {
        Some(@json.Json::Number(max_items, ..)) =>
          if items.length().to_double() > max_items {
            problems.push(
              path +
              ": expected at most " +
              max_items.to_string() +
              " items, got " +
              items.length().to_string(),
            )
          }
        _ => ()
      }
      match smap.get("items") {
        Some(item_schema) =>
          for i in 0..<items.length() {
            validate_value(
              items[i],
              item_schema,
              path + "[" + i.to_string() + "]",
              problems,
            )
          }
        None => ()
      }
    }
    @json.Json::Number(n, ..) =>
      match smap.get("minimum") {
        Some(@json.Json::Number(minimum, ..)) =>
          if n < minimum {
            problems.push(
              path +
              ": " +
              n.to_string() +
              " is below the minimum " +
              minimum.to_string(),
            )
          }
        _ => ()
      }
    _ => ()
  }
  match smap.get("enum") {
    Some(values) =>
      match as_array(values) {
        Some(allowed) => {
          let mut found = false
          for allowed_value in allowed {
            if value == allowed_value {
              found = true
            }
          }
          if !found {
            problems.push(
              path +
              ": " +
              value.stringify() +
              " is not one of the allowed values",
            )
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
fn keys_of(value : @json.Json) -> Array[String] {
  let keys : Array[String] = []
  match value {
    @json.Json::Object(map) => map.each(fn(key, _) { keys.push(key) })
    _ => ()
  }
  keys
}

///|
fn without_key(value : @json.Json, drop : String) -> @json.Json {
  match value {
    @json.Json::Object(map) => {
      let out : Map[String, @json.Json] = Map([])
      map.each(fn(key, item) { if key != drop { out.set(key, item) } })
      @json.Json::object(out)
    }
    _ => value
  }
}

///|
fn with_key(value : @json.Json, key : String, item : @json.Json) -> @json.Json {
  match value {
    @json.Json::Object(map) => {
      let out : Map[String, @json.Json] = Map([])
      map.each(fn(k, v) { out.set(k, if k == key { item } else { v }) })
      if map.get(key) is None {
        out.set(key, item)
      }
      @json.Json::object(out)
    }
    _ => value
  }
}

///|
fn has_problem(problems : Array[String], needle : String) -> Bool {
  let mut found = false
  for problem in problems {
    if problem.contains(needle) {
      found = true
    }
  }
  found
}

///|
async fn main {
  let failures : Array[String] = []
  let entries = @support.readdir("schemas")
  let mut schema_count = 0
  for file in entries {
    if !file.has_suffix(".schema.json") {
      continue
    }
    let stem = match file.strip_suffix(".schema.json") {
      Some(value) => value.to_owned()
      None => continue
    }
    schema_count += 1
    let schema_text = @support.read_text("schemas/" + file)
    let schema = @json.parse(schema_text) catch {
      err => {
        failures.push("\{file}: invalid JSON: \{err}")
        continue
      }
    }
    let schema_map = match as_object(schema) {
      Some(map) => map
      None => {
        failures.push("\{file}: schema is not an object")
        continue
      }
    }
    let expect_string = fn(key : String, expected : String) -> Unit {
      match schema_map.get(key) {
        Some(value) =>
          match as_string(value) {
            Some(actual) =>
              if actual != expected {
                failures.push(
                  "\{file}: \{key} must be \{expected}, got \{actual}",
                )
              }
            None => failures.push("\{file}: \{key} must be a string")
          }
        None => failures.push("\{file}: missing \{key}")
      }
    }
    expect_string("$schema", "https://json-schema.org/draft/2020-12/schema")
    match schema_map.get("$id") {
      Some(value) =>
        match as_string(value) {
          Some(id) =>
            if !id.has_prefix("https://") {
              failures.push("\{file}: $id must start with https://")
            }
          None => failures.push("\{file}: $id must be a string")
        }
      None => failures.push("\{file}: missing $id")
    }
    match schema_map.get("title") {
      Some(@json.Json::String(title)) =>
        if title.is_empty() {
          failures.push("\{file}: title must not be empty")
        }
      _ => failures.push("\{file}: missing title")
    }
    match schema_map.get("description") {
      Some(@json.Json::String(description)) =>
        if description.is_empty() {
          failures.push("\{file}: description must not be empty")
        }
      _ => failures.push("\{file}: missing description")
    }
    let required_keys = match schema_map.get("required") {
      Some(value) =>
        match as_array(value) {
          Some(items) => items
          None => {
            failures.push("\{file}: required must be an array")
            []
          }
        }
      None => {
        failures.push("\{file}: missing required")
        []
      }
    }
    if required_keys.is_empty() {
      failures.push("\{file}: required must not be empty")
    } else {
      match as_string(required_keys[0]) {
        Some(first) =>
          if first != "schema" {
            failures.push("\{file}: required[0] must be 'schema'")
          }
        None => failures.push("\{file}: required[0] must be a string")
      }
    }
    let properties = match schema_map.get("properties") {
      Some(value) =>
        match as_object(value) {
          Some(props) => props
          None => {
            failures.push("\{file}: properties must be an object")
            Map([])
          }
        }
      None => {
        failures.push("\{file}: missing properties")
        Map([])
      }
    }
    for req_value in required_keys {
      match as_string(req_value) {
        Some(req_key) =>
          if properties.get(req_key) is None {
            failures.push(
              "\{file}: required key '\{req_key}' has no property schema",
            )
          }
        None => failures.push("\{file}: required entries must be strings")
      }
    }
    let schema_tag = match properties.get("schema") {
      Some(schema_property) =>
        match as_object(schema_property) {
          Some(property_map) =>
            match property_map.get("const") {
              Some(const_value) =>
                match as_string(const_value) {
                  Some(tag) => tag
                  None => {
                    failures.push("\{file}: schema.const must be a string")
                    ""
                  }
                }
              None => {
                failures.push("\{file}: schema property must have const")
                ""
              }
            }
          None => {
            failures.push("\{file}: schema property must be an object")
            ""
          }
        }
      None => {
        failures.push("\{file}: properties has no schema entry")
        ""
      }
    }
    if schema_tag != "" &&
      !schema_tag.has_prefix("gmlewis/cad/") &&
      !schema_tag.has_prefix("gmlewis/step/") {
      failures.push(
        "\{file}: schema tag '\{schema_tag}' must start with gmlewis/cad/ or gmlewis/step/",
      )
    }
    let example_file = "schemas/" + stem + ".example.json"
    if !@support.exists(example_file) {
      failures.push("\{example_file}: missing example document")
      continue
    }
    let example_text = @support.read_text(example_file)
    let example = @json.parse(example_text) catch {
      err => {
        failures.push("\{example_file}: invalid JSON: \{err}")
        continue
      }
    }
    let problems : Array[String] = []
    validate_value(example, schema, stem, problems)
    for problem in problems {
      failures.push("\{example_file}: \{problem}")
    }
    let example_keys = keys_of(example)
    if example_keys.is_empty() {
      failures.push("\{example_file}: example is not an object")
    } else {
      if example_keys[0] != "schema" {
        failures.push("\{example_file}: first key must be 'schema'")
      }
      match as_object(example) {
        Some(example_map) =>
          match example_map.get("schema") {
            Some(schema_value) =>
              match as_string(schema_value) {
                Some(tag) =>
                  if tag != schema_tag {
                    failures.push(
                      "\{example_file}: schema '\{tag}' does not match '\{schema_tag}'",
                    )
                  }
                None =>
                  failures.push("\{example_file}: schema must be a string")
              }
            None => failures.push("\{example_file}: missing schema key")
          }
        None => ()
      }
      for key in example_keys {
        if properties.get(key) is None {
          failures.push("\{example_file}: unexpected example key '\{key}'")
        }
      }
    }
    // The validator must not be vacuous on any contract.
    if !required_keys.is_empty() {
      match as_string(required_keys[0]) {
        Some(first) => {
          let broken = without_key(example, first)
          let broken_problems : Array[String] = []
          validate_value(broken, schema, stem, broken_problems)
          if broken_problems.is_empty() {
            failures.push(
              "\{file}: validator did not reject a missing '\{first}'",
            )
          }
        }
        None => ()
      }
    }
    let wrong_const = with_key(example, "schema", @json.Json::string("wrong"))
    let const_problems : Array[String] = []
    validate_value(wrong_const, schema, stem, const_problems)
    if const_problems.is_empty() {
      failures.push("\{file}: validator did not reject a wrong schema tag")
    }
    let mut string_prop : String? = None
    properties.each(fn(key, property_schema) {
      if string_prop is None && key != "schema" {
        match as_object(property_schema) {
          Some(property_map) =>
            match property_map.get("type") {
              Some(@json.Json::String("string")) =>
                match as_object(example) {
                  Some(example_map) =>
                    match example_map.get(key) {
                      Some(@json.Json::String(_)) => string_prop = Some(key)
                      _ => ()
                    }
                  None => ()
                }
              _ => ()
            }
          None => ()
        }
      }
    })
    match string_prop {
      Some(key) => {
        let broken = with_key(example, key, @json.Json::number(123.0))
        let broken_problems : Array[String] = []
        validate_value(broken, schema, stem, broken_problems)
        if broken_problems.is_empty() {
          failures.push(
            "\{file}: validator did not reject a wrong type for '\{key}'",
          )
        }
      }
      None => ()
    }
    if schema_map.get("additionalProperties") is Some(@json.Json::False) {
      let broken = with_key(example, "unexpected", @json.Json::boolean(true))
      let broken_problems : Array[String] = []
      validate_value(broken, schema, stem, broken_problems)
      if !has_problem(broken_problems, "unexpected key 'unexpected'") {
        failures.push("\{file}: validator did not reject an unexpected key")
      }
    }
  }
  if schema_count == 0 {
    failures.push("schema_test: no schemas/*.schema.json files found")
  }
  if failures.is_empty() {
    println("OK: \{schema_count} schema contract(s) validated")
  } else {
    for failure in failures {
      println("FAIL: \{failure}")
    }
    fail("schema_test: \{failures.length()} problem(s)")
  }
}
