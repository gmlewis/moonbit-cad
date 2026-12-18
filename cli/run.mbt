///|
/// Public entrypoints for the `gmlewis/cad/cli` runtime.

///|
async fn finish_run(
  comp : @cad.Component,
  opts : CliOptions,
  command : String,
) -> Int32 {
  emit_outputs(comp, opts, command) catch {
    CliError(msg) => {
      print_failure(opts.json_errors, msg)
      1
    }
    err => {
      print_failure(opts.json_errors, err.to_string())
      1
    }
  }
}

///|
async fn run_extra_args(
  args : Array[String],
  prog~ : String,
  description~ : String = "",
  default_name~ : String = "part",
  extra_args~ : Map[String, @step_cli.Arg] = Map([]),
  build : (@step_cli.Args) -> @cad.Component,
) -> Int32 {
  match
    parse_cli_args(args, prog~, description~, default_name~, extra=extra_args) {
    HelpRequested(text) => {
      @stdio.stdout.write(text)
      0
    }
    UsageError(code, msg) => {
      eprintln("error: " + msg)
      code
    }
    Parsed(opts) => {
      let extra_parsed = @step_cli.parse(
        extra_args,
        prog~,
        description~,
        cli_args=opts.extra_tokens,
        raise_on_error=false,
      ) catch {
        _ => None
      }
      match extra_parsed {
        None => {
          eprintln("error: invalid extra command-line options")
          2
        }
        Some(parsed) => {
          let comp = build(parsed)
          let command = prog + " " + args.join(" ")
          finish_run(comp, opts, command)
        }
      }
    }
  }
}

///|
/// Runs a `gmlewis/cad/cli` program from `env.args()`, exiting on failure.
///
/// Builds the component from `--name` with `build` and generates every
/// requested output (STEP by default to stdout, or any `-o`/`--step`/`--stl`/
/// `--3mf`/`--png`/`--view`/`--bake`/format output). `--help` exits 0,
/// usage errors exit 2, and conflict/runtime failures exit 1.
pub async fn run(
  prog~ : String,
  description~ : String = "",
  default_name~ : String = "part",
  build : (String) -> @cad.Component,
) -> Unit {
  let code = run_args(
    @env.args()[1:].to_owned(),
    prog~,
    description~,
    default_name~,
    build,
  )
  if code != 0 {
    @env.exit(code)
  }
}

///|
/// Runs a `gmlewis/cad/cli` program from an explicit argument list, returning
/// the process exit code instead of exiting.
pub async fn run_args(
  args : Array[String],
  prog~ : String,
  description~ : String = "",
  default_name~ : String = "part",
  build : (String) -> @cad.Component,
) -> Int32 {
  match parse_cli_args(args, prog~, description~, default_name~) {
    HelpRequested(text) => {
      @stdio.stdout.write(text)
      0
    }
    UsageError(code, msg) => {
      eprintln("error: " + msg)
      code
    }
    Parsed(opts) => {
      let comp = build(opts.name)
      let command = prog + " " + args.join(" ")
      finish_run(comp, opts, command)
    }
  }
}

///|
/// Runs a `gmlewis/cad/cli` program with extra caller-declared options.
///
/// Registers `extra_args` (a map of `@step_cli.Arg` specs such as
/// `--width`/`--thickness`) alongside every built-in flag and hands the parsed
/// `@step_cli.Args` to `build`.
pub async fn run_with_args(
  prog~ : String,
  description~ : String = "",
  default_name~ : String = "part",
  extra_args~ : Map[String, @step_cli.Arg] = Map([]),
  build : (@step_cli.Args) -> @cad.Component,
) -> Unit {
  let code = run_extra_args(
    @env.args()[1:].to_owned(),
    prog~,
    description~,
    default_name~,
    extra_args~,
    build,
  )
  if code != 0 {
    @env.exit(code)
  }
}
