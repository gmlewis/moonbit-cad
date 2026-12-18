///|
/// cad-starter: a rounded plate with a bolt circle, center bore, and seated
/// spacer — exact analytical B-Rep geometry with zero tessellation.
pub fn plate_and_spacer(name : String) -> @cad.Component {
  let plate = @cad.Component::new(name, description="plate with one bore")
    .add_body(
      @cad.BodyPart::rect_plate_mm(
        "plate",
        width_mm=80.0,
        height_mm=50.0,
        thickness_mm=8.0,
        corner_radius_mm=6.0,
        bore_diam_mm=12.0,
        bolt_circles=[(4, 30.0, 5.4)],
      ),
    )
    .add_mate_mm_deg("bore_mouth", z=4.0)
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
async fn main {
  @cli.run(
    prog="cad-starter",
    description="A rounded plate with a bolt circle and a seated spacer.",
    default_name="starter-plate",
    plate_and_spacer,
  )
}
