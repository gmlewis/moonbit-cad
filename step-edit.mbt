///|
// Entity-level edits over imported vendor STEP bodies.
//
// Each edit updates the parsed STEP repository held by an imported body,
// rebuilds the body's bounding box, inertial, and collision box from the
// edited geometry, and keeps the body's name, placement, density, color, part
// metadata, and part group. These are repository-level edits: they do not
// trim, sew, heal, re-tessellate, or re-author topology.

///|
/// One repository-level edit to an imported STEP body.
pub(all) enum ImportedStepEdit {
  /// Rename the `PRODUCT` at `product_id` (sets both the product name and id).
  SetProductName(Int32, String)
  /// Set the `COLOUR_RGB` at `color_id` to the given red, green, and blue
  /// channels in 0 to 1.
  SetColor(Int32, Double, Double, Double)
  /// Set the `CARTESIAN_POINT` at `point_id` to two or three coordinates in
  /// millimeters.
  SetPoint(Int32, Array[Double])
  /// Set the `DIRECTION` at `direction_id` to two or three ratios.
  SetDirection(Int32, Array[Double])
  /// Remove the entity at `entity_id` when no other entity references it.
  RemoveEntity(Int32)
}

///|
/// Rebuilds `body` around an edited imported STEP repository, preserving its
/// placement, color, density, part metadata, part group, and print cutters,
/// while recomputing its bounding box, inertial, and collision primitive.
fn body_part_with_imported_step(
  body : BodyPart,
  imported : @step_cad.ImportedStep,
) -> BodyPart {
  let node = imported
    .as_shape()
    .with_name(body.name)
    .with_color(body.node.color)
    .rotate_x(body.node.rx)
    .rotate_y(body.node.ry)
    .rotate_z(body.node.rz)
    .translate(x=body.node.tx, y=body.node.ty, z=body.node.tz)
  let (x0, x1, y0, y1, z0, z1) = node.bounding_box()
  let sx = if x1 - x0 > 1.0e-3 { x1 - x0 } else { 1.0 }
  let sy = if y1 - y0 > 1.0e-3 { y1 - y0 } else { 1.0 }
  let sz = if z1 - z0 > 1.0e-3 { z1 - z0 } else { 1.0 }
  let origin = @urdf.Origin::from_mm_deg(
    x=(x0 + x1) / 2.0,
    y=(y0 + y1) / 2.0,
    z=(z0 + z1) / 2.0,
  )
  let inertial = @urdf.Inertial::from_box_density(
    sx / 1000.0,
    sy / 1000.0,
    sz / 1000.0,
    density=body.density,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(sx, sy, sz),
    name=Some(body.name),
    origin~,
  )
  let rebuilt = BodyPart::custom(
    body.name,
    node,
    inertial,
    collisions=[collision],
    density=body.density,
    part=body.part,
    part_group=body.part_group,
  )

  //
  { ..rebuilt, print_cutters: body.print_cutters, }
}

///|
/// Applies one repository-level edit to an imported STEP body.
///
/// Returns the edited body with recomputed bounding box, inertial, and
/// collision primitive, or an error message when the body is not an imported
/// STEP solid or the edit is invalid (missing entity, wrong entity kind,
/// entity still referenced, invalid coordinate length, or dangling reference).
/// The original body is unchanged.
pub fn BodyPart::edit_imported_step(
  self : BodyPart,
  edit : ImportedStepEdit,
) -> Result[BodyPart, String] {
  let imported = match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported
    _ => return Err("body '\{self.name}' is not an imported STEP solid")
  }
  let edited = match edit {
    SetProductName(id, name) =>
      match imported.with_product_name(id, name) {
        Ok(value) => value
        Err(error) => return Err(error.message())
      }
    SetColor(id, red, green, blue) =>
      match imported.with_color_rgb(id, red, green, blue) {
        Ok(value) => value
        Err(error) => return Err(error.message())
      }
    SetPoint(id, coordinates) =>
      match imported.with_cartesian_point(id, coordinates) {
        Ok(value) => value
        Err(error) => return Err(error.message())
      }
    SetDirection(id, ratios) =>
      match imported.with_direction(id, ratios) {
        Ok(value) => value
        Err(error) => return Err(error.message())
      }
    RemoveEntity(id) =>
      match imported.without_entity(id) {
        Ok(value) => value
        Err(error) => return Err(error.message())
      }
  }

  //
  Ok(body_part_with_imported_step(self, edited))
}

///|
/// Applies one repository-level edit to the named body of this component's own
/// bodies, returning the component with that body replaced and every other
/// field preserved.
///
/// The body must exist in `self.bodies` and be an imported STEP solid; errors
/// from the edit are returned as a message. Attached child components are not
/// searched.
pub fn Component::edit_imported_step(
  self : Component,
  body_name : String,
  edit : ImportedStepEdit,
) -> Result[Component, String] {
  let bodies : Array[BodyPart] = []
  let mut found = false
  for body in self.bodies {
    if body.name == body_name {
      found = true
      match body.edit_imported_step(edit) {
        Ok(edited) => bodies.push(edited)
        Err(message) => return Err(message)
      }
    } else {
      bodies.push(body)
    }
  }
  if !found {
    return Err("component '\{self.name}' has no body '\{body_name}'")
  }

  //
  Ok({ ..self, bodies, })
}
