///|
struct FlagSpec {
  name : String
  takes_value : Bool
}

///|
struct Probe {
  label : String
  args : Array[String]
  expect_code : Int32
  expect_stderr : String
  expect_stdout : String
}

///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '-'
}

///|
fn is_flag_token(token : String) -> Bool {
  if token.has_prefix("--") {
    let rest = token[2:].to_owned()
    if rest.length() == 0 {
      return false
    }
    for ch in rest {
      if !is_ident_char(ch) {
        return false
      }
    }
    true
  } else if token.has_prefix("-") && token.length() == 2 {
    let ch = token[1]
    (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
  } else {
    false
  }
}

///|
fn parse_help_options(text : String) -> Array[FlagSpec] {
  let flags : Map[String, Bool] = Map([])
  for raw_line in text.split("\n") {
    let line = raw_line.to_owned().trim().to_owned()
    if line == "" || !line.has_prefix("-") {
      continue
    }
    let tokens : Array[String] = []
    for raw_token in line.split(" ") {
      let token = raw_token.to_owned().trim().to_owned()
      if token != "" {
        tokens.push(token)
      }
    }
    let mut j = 0
    while j < tokens.length() {
      let token = tokens[j]
      let clean = if token.has_suffix(",") {
        token[:token.length() - 1].to_owned()
      } else {
        token
      }
      if !is_flag_token(clean) {
        break
      }
      let mut takes_value = false
      if j + 1 < tokens.length() {
        let next = tokens[j + 1]
        if next.has_prefix("<") || next.has_prefix("[") {
          takes_value = true
        }
      }
      match flags.get(clean) {
        Some(old) => flags.set(clean, old || takes_value)
        None => flags.set(clean, takes_value)
      }
      j += 1
    }
  }
  let keys : Array[String] = []
  flags.each(fn(key, _) { keys.push(key) })
  keys.sort()
  let specs : Array[FlagSpec] = []
  for key in keys {
    specs.push({ name: key, takes_value: flags.get(key).unwrap_or(false), })
  }
  specs
}

///|
async fn main {
  let runner = @support.TestRunner::new()
  let check = fn(condition : Bool, message : String) -> Unit {
    runner.check(condition, message)
  }
  // Parse `run-example.sh --help`.
  let (help_code, help_out, help_err) = @support.run_capture("bash", [
    "examples/run-example.sh", "--help",
  ])
  check(
    help_code == 0,
    "run-example.sh --help exited \{help_code}: \{help_err}",
  )
  let wrapper_specs = parse_help_options(help_out)
  check(
    wrapper_specs.length() >= 10,
    "run-example.sh --help listed too few options (\{wrapper_specs.length()})",
  )
  let wrapper_names : Array[String] = []
  for spec in wrapper_specs {
    wrapper_names.push(spec.name)
  }
  for
    expected in [
      "--out", "--step", "--stl", "--3mf", "--png", "--view", "--headless", "--no-open",
      "--verbose", "--bake", "--list", "--help",
    ] {
    check(
      wrapper_names.contains(expected),
      "run-example.sh --help does not list \{expected}",
    )
  }

  // Every wrapper flag is exercised positively or by an explicit refusal.
  let probes : Array[Probe] = [
    {
      label: "--help",
      args: ["--help"],
      expect_code: 0,
      expect_stderr: "",
      expect_stdout: "Usage:",
    },
    {
      label: "--verbose",
      args: ["02", "--verbose", "--help"],
      expect_code: 0,
      expect_stderr: "",
      expect_stdout: "Usage:",
    },
    {
      label: "-h",
      args: ["-h"],
      expect_code: 0,
      expect_stderr: "",
      expect_stdout: "Usage:",
    },
    {
      label: "--list",
      args: ["--list"],
      expect_code: 0,
      expect_stderr: "",
      expect_stdout: "Available examples:",
    },
    {
      label: "-l",
      args: ["-l"],
      expect_code: 0,
      expect_stderr: "",
      expect_stdout: "Available examples:",
    },
    {
      label: "--out without a path",
      args: ["02", "--out"],
      expect_code: 2,
      expect_stderr: "needs a path",
      expect_stdout: "",
    },
    {
      label: "-o without a path",
      args: ["02", "-o"],
      expect_code: 2,
      expect_stderr: "needs a path",
      expect_stdout: "",
    },
    {
      label: "--step without a path",
      args: ["02", "--step"],
      expect_code: 2,
      expect_stderr: "needs a path",
      expect_stdout: "",
    },
    {
      label: "--step with a non-STEP extension",
      args: ["02", "--step", "/tmp/cad-cli-contract.stl"],
      expect_code: 2,
      expect_stderr: "wants a STEP file",
      expect_stdout: "",
    },
    {
      label: "--bake without a path",
      args: ["02", "--bake"],
      expect_code: 2,
      expect_stderr: "needs a path",
      expect_stdout: "",
    },
    {
      label: "--view with a non-STEP output",
      args: ["02", "--view", "-o", "/tmp/cad-cli-contract-x.gltf"],
      expect_code: 1,
      expect_stderr: "cannot be combined",
      expect_stdout: "",
    },
    {
      label: "--view path plus --out path",
      args: [
        "02", "--view", "/tmp/cad-cli-contract-view.step", "-o", "/tmp/cad-cli-contract-out.step",
      ],
      expect_code: 1,
      expect_stderr: "either --view",
      expect_stdout: "",
    },
    {
      label: "--headless plus --view",
      args: ["02", "--headless", "--view"],
      expect_code: 1,
      expect_stderr: "mutually exclusive",
      expect_stdout: "",
    },
    {
      label: "--no-open plus --view",
      args: ["02", "--no-open", "--view"],
      expect_code: 1,
      expect_stderr: "mutually exclusive",
      expect_stdout: "",
    },
    {
      label: "--stl plus --package",
      args: [
        "02", "--stl", "/tmp/cad-cli-contract.stl", "--package", "/tmp/cad-cli-contract-pkg",
      ],
      expect_code: 1,
      expect_stderr: "cannot be combined",
      expect_stdout: "",
    },
    {
      label: "--3mf plus --package",
      args: [
        "02", "--3mf", "/tmp/cad-cli-contract.3mf", "--package", "/tmp/cad-cli-contract-pkg",
      ],
      expect_code: 1,
      expect_stderr: "cannot be combined",
      expect_stdout: "",
    },
    {
      label: "--png plus --package",
      args: [
        "02", "--png", "/tmp/cad-cli-contract.png", "--package", "/tmp/cad-cli-contract-pkg",
      ],
      expect_code: 1,
      expect_stderr: "cannot be combined",
      expect_stdout: "",
    },
  ]
  let wrapper_covered : Map[String, Bool] = Map([])
  for probe in probes {
    let cmd_args : Array[String] = ["examples/run-example.sh"]
    for arg in probe.args {
      cmd_args.push(arg)
      wrapper_covered.set(arg, true)
    }
    let (code, out, err) = @support.run_capture("bash", cmd_args)
    check(
      code == probe.expect_code,
      "wrapper probe '\{probe.label}' exited \{code}, expected \{probe.expect_code} (stderr: \{err})",
    )
    if probe.expect_stderr != "" {
      check(
        err.contains(probe.expect_stderr),
        "wrapper probe '\{probe.label}' missing stderr '\{probe.expect_stderr}': \{err}",
      )
    }
    if probe.expect_stdout != "" {
      check(
        out.contains(probe.expect_stdout),
        "wrapper probe '\{probe.label}' missing stdout '\{probe.expect_stdout}': \{out}",
      )
    }
    check(
      !err.contains("PanicError"),
      "wrapper probe '\{probe.label}' panicked",
    )
  }
  for name in wrapper_names {
    if !wrapper_covered.contains(name) {
      runner.check(false, "wrapper flag \{name} is not covered by a probe")
    }
  }

  // Every example's --help is real, lists its flags, and every flag is
  // exercised by an explicit refusal (invalid --detail) before geometry runs.
  let example_names : Array[String] = []
  let entries = @fs.readdir("examples", sort=true) catch {
    err => fail("cannot list examples: \{err}")
  }
  for entry in entries {
    if entry != "common" {
      let exists = @fs.exists("examples/" + entry + "/moon.pkg") catch {
        _ => false
      }
      if exists {
        example_names.push(entry)
      }
    }
  }
  check(
    example_names.length() >= 10,
    "expected at least 10 examples, found \{example_names.length()}",
  )
  let mut example_flag_count = 0
  for example in example_names {
    let cmd_exists = @fs.exists("examples/" + example + "/cmd/moon.pkg") catch {
      _ => false
    }
    let target = if cmd_exists {
      "examples/" + example + "/cmd"
    } else {
      "examples/" + example
    }
    let (hcode, hout, herr) = @support.run_capture("moon", [
      "run", "--quiet", target, "--", "--help",
    ])
    check(hcode == 0, "\{example} --help exited \{hcode}: \{herr}")
    check(hout.contains("Usage:"), "\{example} --help did not print usage")
    let specs = parse_help_options(hout)
    check(
      specs.length() >= 10,
      "\{example} --help listed too few flags (\{specs.length()})",
    )
    let probe_args : Array[String] = []
    let probe_names : Array[String] = []
    for spec in specs {
      if spec.name == "--help" || spec.name == "--detail" {
        continue
      }
      probe_names.push(spec.name)
      probe_args.push(spec.name)
      if spec.takes_value {
        probe_args.push("1")
      }
    }
    probe_args.push("--no-such-flag")
    example_flag_count += probe_names.length() + 1
    let cmd_args : Array[String] = ["run", "--quiet", target, "--"]
    for arg in probe_args {
      cmd_args.push(arg)
    }
    let (code, out, err) = @support.run_capture("moon", cmd_args)
    check(
      code == 2,
      "\{example} flag refusal exited \{code}, expected 2 (stderr: \{err[:1000]})",
    )
    check(
      err.contains("--no-such-flag"),
      "\{example} flag refusal did not report the unknown companion flag: \{err[:1000]}",
    )
    check(
      !err.contains("PanicError"),
      "\{example} flag refusal panicked: \{err[:1000]}",
    )
    check(
      !out.contains("ISO-10303-21"),
      "\{example} flag refusal generated a STEP document",
    )
  }
  if runner.failure_count() == 0 {
    println(
      "OK: \{wrapper_names.length()} wrapper flag(s) and \{example_flag_count} example flag(s) across \{example_names.length()} example(s) covered",
    )
  } else {
    runner.finish("cli_contract_test")
  }
}
