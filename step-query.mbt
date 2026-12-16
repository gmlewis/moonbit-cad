///|
// Read-only queries over imported vendor STEP bodies.
//
// A `BodyPart::imported_step` keeps the parsed STEP repository inside its
// scene node. These methods expose the repository-level queries from
// `@step_cad.ImportedStep` without requiring callers to reach into the scene
// node or import the STEP packages. They inspect the parsed entity graph; they
// never trim, repair, or re-author geometry.

///|
/// True when this body's shape is an imported STEP solid.
pub fn BodyPart::is_imported_step(self : BodyPart) -> Bool {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(_) => true
    _ => false
  }
}

///|
/// Summary of this body's imported STEP repository, or `None` when the body is
/// not an imported STEP solid.
pub fn BodyPart::imported_step_summary(
  self : BodyPart,
) -> @step_cad.StepSummary? {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => Some(imported.summary())
    _ => None
  }
}

///|
/// `PRODUCT` records of this body's imported STEP file, in insertion order.
/// Empty when the body is not an imported STEP solid.
pub fn BodyPart::imported_step_products(
  self : BodyPart,
) -> Array[@step_cad.StepProductInfo] {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported.products()
    _ => []
  }
}

///|
/// `COLOUR_RGB` records of this body's imported STEP file, in insertion order.
/// Empty when the body is not an imported STEP solid.
pub fn BodyPart::imported_step_colors(
  self : BodyPart,
) -> Array[@step_cad.StepColorInfo] {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported.colors()
    _ => []
  }
}

///|
/// Dangling references currently present in this body's imported STEP
/// repository. Empty when the body is not an imported STEP solid.
pub fn BodyPart::imported_step_dangling_references(
  self : BodyPart,
) -> Array[@step_cad.StepReference] {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported.dangling_references()
    _ => []
  }
}

///|
/// Planar faces of this body's imported B-Rep, queried with the STEP face
/// query. Returns `None` when the body is not an imported STEP solid.
pub fn BodyPart::imported_step_planar_faces(
  self : BodyPart,
) -> @step_cad.FaceSet? {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => Some(imported.planar_faces())
    _ => None
  }
}

///|
/// Entity ids in this body's imported STEP repository whose STEP type name is
/// `type_name` (for example `"PRODUCT"` or `"CARTESIAN_POINT"`). Empty when
/// the body is not an imported STEP solid.
pub fn BodyPart::imported_step_entity_ids(
  self : BodyPart,
  type_name : String,
) -> Array[Int32] {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) =>
      imported.entity_ids_of_type(type_name)
    _ => []
  }
}

///|
/// STEP type name of the entity at `id` in this body's imported repository, or
/// `None` when the body is not imported or the id is absent.
pub fn BodyPart::imported_step_entity_type_name(
  self : BodyPart,
  id : Int32,
) -> String? {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported.entity_type_name(id)
    _ => None
  }
}

///|
/// Entity ids referenced by the entity at `id` in this body's imported STEP
/// repository. Empty when the body is not imported or the id is absent.
pub fn BodyPart::imported_step_references_from(
  self : BodyPart,
  id : Int32,
) -> Array[Int32] {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported.references_from(id)
    _ => []
  }
}

///|
/// Entity ids that reference `id` in this body's imported STEP repository.
/// Empty when the body is not imported or the id is absent.
pub fn BodyPart::imported_step_referrers_of(
  self : BodyPart,
  id : Int32,
) -> Array[Int32] {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => imported.referrers_of(id)
    _ => []
  }
}

///|
/// ISO 10303-21 text of this body's current imported STEP repository, or
/// `None` when the body is not an imported STEP solid. Edits applied through
/// `BodyPart::edit_imported_step` are reflected in the returned text.
pub fn BodyPart::imported_step_text(self : BodyPart) -> String? {
  match self.node.shape {
    @step_cad.Shape::ImportedStep(imported) => Some(imported.to_step_file())
    _ => None
  }
}
