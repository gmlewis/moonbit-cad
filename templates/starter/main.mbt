///|
/// cad-starter: the smallest standalone project on `gmlewis/cad`, from the
/// registry. It builds a chamfered plate with four bolt holes and one central
/// bore, plus a spacer on that bore through a named mate; edit
/// `plate_and_spacer` first. Every model here is a theoretical design: nothing
/// has been fabricated, assembled, or physically validated.

///|
/// What `--help` prints; the parser and the help text live side by side.
let help_text : String =
  #|cad-starter: a plate with a bolt circle and a spacer, exported as STEP.
  #|
  #|Usage:
  #|  moon run . -- [options]
  #|
  #|Options:
  #|  --name <text>     component name (default: starter-plate)
  #|  -o, --out <path>  write the STEP document to <path> instead of stdout
  #|  --inspect-json    print the inspect@1 JSON summary on stdout
  #|  -h, --help        print this help

///|
/// A circle as a closed polygon of `segs` points, in millimetres.
fn circle_mm(
  cx : Double,
  cy : Double,
  diam : Double,
  segs : Int32,
) -> Array[(Double, Double)] {
  let radius = diam / 2.0
  let points : Array[(Double, Double)] = []
  for i in 0..<segs {
    // One full turn in radians: holes are polygons, not arcs.
    let turn = 6.283185307179586 * i.to_double() / segs.to_double()
    points.push((cx + radius * @math.cos(turn), cy + radius * @math.sin(turn)))
  }
  points
}

///|
/// The whole model: a plate with a bolt circle and one bore, plus a spacer. Both
/// mate origins sit on the contact face, so `attach` takes no offset.
pub fn plate_and_spacer(name : String) -> @cad.Component {
  // An 80 x 50 mm plate, corners chamfered 6 mm, in the plate's own X/Y plane.
  let outline : Array[(Double, Double)] = [
    (-34.0, -25.0),
    (34.0, -25.0),
    (40.0, -19.0),
    (40.0, 19.0),
    (34.0, 25.0),
    (-34.0, 25.0),
    (-40.0, 19.0),
    (-40.0, -19.0),
  ]
  let holes : Array[Array[(Double, Double)]] = []
  // Four M5 clearance holes on a 30 mm bolt circle, and one 12 mm center bore.
  for hole in [(15.0, 0.0), (0.0, 15.0), (-15.0, 0.0), (0.0, -15.0)] {
    holes.push(circle_mm(hole.0, hole.1, 5.4, 16))
  }
  holes.push(circle_mm(0.0, 0.0, 12.0, 24))
  let plate = @cad.Component::new(name, description="plate with one bore")
    .add_body(@cad.BodyPart::extruded_profile_mm("plate", outline, 8.0, holes~))
    // An extrusion is centered on its plane: the plate spans z = -4..4, so its
    // top face is the mate origin, the face the spacer lands on.
    .add_mate_mm_deg("bore_mouth", z=4.0)
  // The spacer is a 20 mm ring with the plate's 12 mm bore, 10 mm long and
  // centered on z = 0, so its own bottom face is at z = -5.
  let spacer = @cad.Component::new("spacer")
    .add_body(@cad.BodyPart::tube_mm("spacer", 20.0, 12.0, 10.0))
    .add_mate_mm_deg("seat", z=-5.0)
  plate.attach(
    "spacer_seat",
    parent_mate="bore_mouth",
    spacer,
    child_mate="seat",
  )
}

///|
/// Parses the options, builds the model, and writes what was asked for.
/// The result is the process exit code: 0 on success, 2 on a usage error.
async fn run(args : Array[String]) -> Int32 {
  let mut name = "starter-plate"
  let mut out : String? = None
  let mut inspect_json = false
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg == "--help" || arg == "-h" {
      println(help_text)
      return 0
    } else if arg == "--inspect-json" {
      inspect_json = true
    } else if arg == "--name" && i + 1 < args.length() {
      i = i + 1
      name = args[i]
    } else if (arg == "-o" || arg == "--out") && i + 1 < args.length() {
      i = i + 1
      out = Some(args[i])
    } else {
      eprintln("error: unknown option \{arg}; try --help")
      return 2
    }
    i = i + 1
  }
  let component = plate_and_spacer(name)
  if out is Some(path) {
    let step = component.to_step_file()
    @fs.write_text(path, step)
    eprintln("wrote \{path}: \{step.length()} bytes")
  } else if !inspect_json {
    println(component.to_step_file())
  }
  if inspect_json {
    println(component.inspect_json())
  }
  0
}

///|
async fn main {
  @env.exit(run(@env.args()[1:].to_owned()))
}
