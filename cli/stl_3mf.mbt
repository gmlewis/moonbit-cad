///|
const MODEL_NS : String = "http://schemas.microsoft.com/3dmanufacturing/core/2015/02"

///|
const RELS_NS : String = "http://schemas.openxmlformats.org/package/2006/relationships"

///|
const TYPES_NS : String = "http://schemas.openxmlformats.org/package/2006/content-types"

///|
fn read_u32_le(b : Bytes, off : Int32) -> UInt32 {
  let b0 = b[off].to_uint()
  let b1 = b[off + 1].to_uint()
  let b2 = b[off + 2].to_uint()
  let b3 = b[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_f32_le(b : Bytes, off : Int32) -> Double {
  Float::reinterpret_from_uint(read_u32_le(b, off)).to_double()
}

///|
fn quantize_5(v : Double) -> Int64 {
  let scaled = v * 100000.0
  let rounded = if scaled >= 0.0 {
    (scaled + 0.5).to_int64()
  } else {
    (scaled - 0.5).to_int64()
  }
  // Normalize -0 to 0
  if rounded == 0L {
    0L
  } else {
    rounded
  }
}

///|
fn fmt_quantized(q : Int64) -> String {
  if q == 0L {
    return "0"
  }
  let neg = q < 0L
  let abs_q = if neg { -q } else { q }
  let int_part = abs_q / 100000L
  let mut frac = (abs_q % 100000L).to_int()
  let prefix = if neg { "-" } else { "" }
  if frac == 0 {
    return "\{prefix}\{int_part}"
  }
  // Format 5-digit fractional part and strip trailing zeros
  let mut digits = 5
  while frac % 10 == 0 && digits > 0 {
    frac = frac / 10
    digits = digits - 1
  }
  let frac_str = frac.to_string()
  let sb = StringBuilder()
  sb.write_string(prefix)
  sb.write_string(int_part.to_string())
  sb.write_char('.')
  for _ in 0..<(digits - frac_str.length()) {
    sb.write_char('0')
  }
  sb.write_string(frac_str)
  sb.to_string()
}

///|
fn uf_find(parent : Array[Int32], start : Int32) -> Int32 {
  let mut x = start
  while parent[x] != x {
    parent[x] = parent[parent[x]]
    x = parent[x]
  }
  x
}

///|
priv enum StlExportBackend {
  SolidCraftFine
  OcctDeflection(Double)
}

///|
fn StlExportBackend::tool_label(self : StlExportBackend) -> String {
  match self {
    SolidCraftFine => "solidcraft-cli (quality=fine)"
    OcctDeflection(d) => "moonbit+occt (deflection=" + d.to_string() + "mm)"
  }
}

///|
fn StlExportBackend::quality_label(self : StlExportBackend) -> String {
  match self {
    SolidCraftFine => "fine"
    OcctDeflection(d) => "deflection=" + d.to_string() + "mm"
  }
}

///|
fn stl_bytes_to_3mf_xml(
  raw : Bytes,
  model_name : String,
  tool_label : String,
  command_str : String,
  library_name : String,
  library_version : String,
) -> (String, Int32) raise CliError {
  if raw.length() < 84 {
    raise CliError("STL file too short (\{raw.length()} bytes)")
  }
  let tri_count = read_u32_le(raw, 80).reinterpret_as_int()
  let expected = 84 + tri_count * 50
  if raw.length() < expected {
    raise CliError(
      "Truncated binary STL: expected \{expected} bytes, got \{raw.length()}",
    )
  }

  let vert_index : Map[(Int64, Int64, Int64), Int32] = Map(
    [],
    capacity=tri_count / 2 + 16,
  )
  let verts_x : Array[Int64] = Array(capacity=tri_count / 2 + 16)
  let verts_y : Array[Int64] = Array(capacity=tri_count / 2 + 16)
  let verts_z : Array[Int64] = Array(capacity=tri_count / 2 + 16)
  let tri_v1 : Array[Int32] = Array(capacity=tri_count)
  let tri_v2 : Array[Int32] = Array(capacity=tri_count)
  let tri_v3 : Array[Int32] = Array(capacity=tri_count)

  let mut off = 84
  for _ in 0..<tri_count {
    let v_off = off + 12
    off = off + 50
    let qx0 = quantize_5(read_f32_le(raw, v_off))
    let qy0 = quantize_5(read_f32_le(raw, v_off + 4))
    let qz0 = quantize_5(read_f32_le(raw, v_off + 8))
    let k0 = (qx0, qy0, qz0)
    let i0 = match vert_index.get(k0) {
      Some(idx) => idx
      None => {
        let idx = verts_x.length()
        vert_index.set(k0, idx)
        verts_x.push(qx0)
        verts_y.push(qy0)
        verts_z.push(qz0)
        idx
      }
    }
    let qx1 = quantize_5(read_f32_le(raw, v_off + 12))
    let qy1 = quantize_5(read_f32_le(raw, v_off + 16))
    let qz1 = quantize_5(read_f32_le(raw, v_off + 20))
    let k1 = (qx1, qy1, qz1)
    let i1 = match vert_index.get(k1) {
      Some(idx) => idx
      None => {
        let idx = verts_x.length()
        vert_index.set(k1, idx)
        verts_x.push(qx1)
        verts_y.push(qy1)
        verts_z.push(qz1)
        idx
      }
    }
    let qx2 = quantize_5(read_f32_le(raw, v_off + 24))
    let qy2 = quantize_5(read_f32_le(raw, v_off + 28))
    let qz2 = quantize_5(read_f32_le(raw, v_off + 32))
    let k2 = (qx2, qy2, qz2)
    let i2 = match vert_index.get(k2) {
      Some(idx) => idx
      None => {
        let idx = verts_x.length()
        vert_index.set(k2, idx)
        verts_x.push(qx2)
        verts_y.push(qy2)
        verts_z.push(qz2)
        idx
      }
    }
    if i0 != i1 && i1 != i2 && i2 != i0 {
      tri_v1.push(i0)
      tri_v2.push(i1)
      tri_v3.push(i2)
    }
  }

  let n_verts = verts_x.length()
  let n_tris = tri_v1.length()

  // Union-Find to separate disconnected shells (e.g. sun/planets/ring)
  let parent : Array[Int32] = Array::makei(n_verts, fn(i) { i })
  for t in 0..<n_tris {
    let r1 = uf_find(parent, tri_v1[t])
    let r2 = uf_find(parent, tri_v2[t])
    let r3 = uf_find(parent, tri_v3[t])
    if r1 != r2 {
      parent[r2] = r1
    }
    if r1 != r3 {
      parent[r3] = r1
    }
  }

  let shells_map : Map[Int32, Array[Int32]] = Map([])
  for t in 0..<n_tris {
    let r = uf_find(parent, tri_v1[t])
    match shells_map.get(r) {
      Some(arr) => arr.push(t)
      None => shells_map.set(r, [t])
    }
  }
  let raw_shells : Array[Array[Int32]] = []
  shells_map.each(fn(_, arr) { raw_shells.push(arr) })
  // Merge enclosed negative-volume void shells (e.g. `BREP_WITH_VOIDS` internal
  // FDM micro-fissure channels) back into their enclosing positive-volume solid
  // shell. If emitted as separate `<object>` elements, slicers treat them as
  // positive solids and erase the internal voids!
  let pos_shells : Array[Array[Int32]] = []
  let pos_vols : Array[Double] = []
  let pos_bb : Array[(Int64, Int64, Int64, Int64, Int64, Int64)] = []
  let neg_shells : Array[Array[Int32]] = []
  let neg_bb : Array[(Int64, Int64, Int64, Int64, Int64, Int64)] = []
  for arr in raw_shells {
    let mut vol6 = 0.0
    let mut x0 : Int64 = 9223372036854775807L
    let mut x1 : Int64 = -9223372036854775807L
    let mut y0 : Int64 = 9223372036854775807L
    let mut y1 : Int64 = -9223372036854775807L
    let mut z0 : Int64 = 9223372036854775807L
    let mut z1 : Int64 = -9223372036854775807L
    for t in arr {
      let a = tri_v1[t]
      let b = tri_v2[t]
      let c = tri_v3[t]
      let ax = verts_x[a].to_double()
      let ay = verts_y[a].to_double()
      let az = verts_z[a].to_double()
      let bx = verts_x[b].to_double()
      let by = verts_y[b].to_double()
      let bz = verts_z[b].to_double()
      let cx = verts_x[c].to_double()
      let cy = verts_y[c].to_double()
      let cz = verts_z[c].to_double()
      vol6 = vol6 +
        ax * (by * cz - bz * cy) +
        ay * (bz * cx - bx * cz) +
        az * (bx * cy - by * cx)
      for v in [a, b, c] {
        if verts_x[v] < x0 {
          x0 = verts_x[v]
        }
        if verts_x[v] > x1 {
          x1 = verts_x[v]
        }
        if verts_y[v] < y0 {
          y0 = verts_y[v]
        }
        if verts_y[v] > y1 {
          y1 = verts_y[v]
        }
        if verts_z[v] < z0 {
          z0 = verts_z[v]
        }
        if verts_z[v] > z1 {
          z1 = verts_z[v]
        }
      }
    }
    if vol6 < 0.0 {
      neg_shells.push(arr)
      neg_bb.push((x0, x1, y0, y1, z0, z1))
    } else {
      pos_shells.push(arr)
      pos_vols.push(vol6)
      pos_bb.push((x0, x1, y0, y1, z0, z1))
    }
  }
  let shells : Array[Array[Int32]] = if pos_shells.is_empty() {
    raw_shells
  } else {
    for ni in 0..<neg_shells.length() {
      let (nx0, nx1, ny0, ny1, nz0, nz1) = neg_bb[ni]
      let mut best = -1
      let mut best_vol = 1.0e300
      for pi in 0..<pos_shells.length() {
        let (px0, px1, py0, py1, pz0, pz1) = pos_bb[pi]
        if nx0 >= px0 - 2L &&
          nx1 <= px1 + 2L &&
          ny0 >= py0 - 2L &&
          ny1 <= py1 + 2L &&
          nz0 >= pz0 - 2L &&
          nz1 <= pz1 + 2L &&
          pos_vols[pi] < best_vol {
          best = pi
          best_vol = pos_vols[pi]
        }
      }
      if best < 0 {
        // Fallback: attach to largest positive shell
        let mut max_v = -1.0
        for pi in 0..<pos_shells.length() {
          if pos_vols[pi] > max_v {
            max_v = pos_vols[pi]
            best = pi
          }
        }
      }
      if best >= 0 {
        for t in neg_shells[ni] {
          pos_shells[best].push(t)
        }
      }
    }
    pos_shells
  }
  shells.sort_by(fn(a, b) { b.length().compare(a.length()) })

  let sb = StringBuilder(capacity=n_tris * 64 + n_verts * 56)
  sb.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
  sb.write_string(
    "<model unit=\"millimeter\" xml:lang=\"en-US\" xmlns=\"\{MODEL_NS}\">\n",
  )
  sb.write_string(
    "  <metadata name=\"Title\">\{xml_escape(model_name)}</metadata>\n",
  )
  let library_label = if library_name != "" && library_version != "" {
    "\{library_name} \{library_version} / step-to-3mf"
  } else {
    "gmlewis/cad step-to-3mf"
  }
  sb.write_string(
    "  <metadata name=\"Application\">\{xml_escape(library_label)} (\{xml_escape(tool_label)})</metadata>\n",
  )
  if library_version != "" {
    sb.write_string(
      "  <metadata name=\"MoonBit:Version\">\{xml_escape(library_version)}</metadata>\n",
    )
  }
  if command_str != "" {
    sb.write_string(
      "  <metadata name=\"Description\">\{xml_escape(command_str)}</metadata>\n",
    )
  }
  sb.write_string("  <resources>\n")

  if shells.length() <= 1 {
    sb.write_string(
      "    <object id=\"1\" type=\"model\" name=\"\{xml_escape(model_name)}\">\n",
    )
    sb.write_string("      <mesh>\n        <vertices>\n")
    for v in 0..<n_verts {
      sb.write_string("          <vertex x=\"")
      sb.write_string(fmt_quantized(verts_x[v]))
      sb.write_string("\" y=\"")
      sb.write_string(fmt_quantized(verts_y[v]))
      sb.write_string("\" z=\"")
      sb.write_string(fmt_quantized(verts_z[v]))
      sb.write_string("\"/>\n")
    }
    sb.write_string("        </vertices>\n        <triangles>\n")
    for t in 0..<n_tris {
      sb.write_string("          <triangle v1=\"")
      sb.write_string(tri_v1[t].to_string())
      sb.write_string("\" v2=\"")
      sb.write_string(tri_v2[t].to_string())
      sb.write_string("\" v3=\"")
      sb.write_string(tri_v3[t].to_string())
      sb.write_string("\"/>\n")
    }
    sb.write_string(
      "        </triangles>\n      </mesh>\n    </object>\n  </resources>\n  <build>\n    <item objectid=\"1\"/>\n  </build>\n</model>\n",
    )
  } else {
    // Reusable global->local vertex map stamped by shell id (O(1), zero Map overhead!)
    let local_id : Array[Int32] = Array::make(n_verts, -1)
    let stamp : Array[Int32] = Array::make(n_verts, -1)
    for s_idx in 0..<shells.length() {
      let oid = s_idx + 1
      let shell_tris = shells[s_idx]
      let local_verts : Array[Int32] = Array(
        capacity=shell_tris.length() / 2 + 8,
      )
      let lt1 : Array[Int32] = Array(capacity=shell_tris.length())
      let lt2 : Array[Int32] = Array(capacity=shell_tris.length())
      let lt3 : Array[Int32] = Array(capacity=shell_tris.length())
      for t in shell_tris {
        let a = tri_v1[t]
        let la = if stamp[a] == s_idx {
          local_id[a]
        } else {
          let id = local_verts.length()
          stamp[a] = s_idx
          local_id[a] = id
          local_verts.push(a)
          id
        }
        let b = tri_v2[t]
        let lb = if stamp[b] == s_idx {
          local_id[b]
        } else {
          let id = local_verts.length()
          stamp[b] = s_idx
          local_id[b] = id
          local_verts.push(b)
          id
        }
        let c = tri_v3[t]
        let lc = if stamp[c] == s_idx {
          local_id[c]
        } else {
          let id = local_verts.length()
          stamp[c] = s_idx
          local_id[c] = id
          local_verts.push(c)
          id
        }
        lt1.push(la)
        lt2.push(lb)
        lt3.push(lc)
      }
      sb.write_string(
        "    <object id=\"\{oid}\" type=\"model\" name=\"\{xml_escape(model_name)}_part_\{oid}\">\n",
      )
      sb.write_string("      <mesh>\n        <vertices>\n")
      for gv in local_verts {
        sb.write_string("          <vertex x=\"")
        sb.write_string(fmt_quantized(verts_x[gv]))
        sb.write_string("\" y=\"")
        sb.write_string(fmt_quantized(verts_y[gv]))
        sb.write_string("\" z=\"")
        sb.write_string(fmt_quantized(verts_z[gv]))
        sb.write_string("\"/>\n")
      }
      sb.write_string("        </vertices>\n        <triangles>\n")
      for k in 0..<lt1.length() {
        sb.write_string("          <triangle v1=\"")
        sb.write_string(lt1[k].to_string())
        sb.write_string("\" v2=\"")
        sb.write_string(lt2[k].to_string())
        sb.write_string("\" v3=\"")
        sb.write_string(lt3[k].to_string())
        sb.write_string("\"/>\n")
      }
      sb.write_string("        </triangles>\n      </mesh>\n    </object>\n")
    }
    let asm_id = shells.length() + 1
    sb.write_string(
      "    <object id=\"\{asm_id}\" type=\"model\" name=\"\{xml_escape(model_name)}\">\n",
    )
    sb.write_string("      <components>\n")
    for s_idx in 0..<shells.length() {
      let oid = s_idx + 1
      sb.write_string("        <component objectid=\"\{oid}\"/>\n")
    }
    sb.write_string(
      "      </components>\n    </object>\n  </resources>\n  <build>\n    <item objectid=\"\{asm_id}\"/>\n  </build>\n</model>\n",
    )
  }

  (sb.to_string(), n_tris)
}

///|
/// Quotes a string as one Tcl word.
fn tcl_quote(s : String) -> String {
  "\"" + s.replace(old="\\", new="\\\\").replace(old="\"", new="\\\"") + "\""
}

///|
/// Exports `step_path` to a binary STL through SolidCraft with fine quality.
async fn solidcraft_step_to_stl(
  sc : String,
  step_path : String,
  stl_path : String,
) -> Bool {
  let tmp = @fs.tmpdir(prefix="cad-stl-") catch { _ => return false }
  let abs_step = absolute_path(step_path)
  let abs_stl = absolute_path(stl_path)
  let script_path = tmp + "/export.json"
  let script = "[{\"command\":\"file.insert_step\",\"params\":{\"path\":\"" +
    json_escape(abs_step) +
    "\",\"flatten\":true}},{\"command\":\"file.export_stl\",\"params\":{\"path\":\"" +
    json_escape(abs_stl) +
    "\",\"quality\":\"fine\"}}]\n"
  @fs.write_file(script_path, script) catch {
    _ => {
      @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      return false
    }
  }
  let code = @process.run(sc, [
    "run", script_path, "--validation", "off", "--quiet",
  ]) catch {
    _ => -1
  }
  @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if code != 0 || !is_regular_file(abs_stl) {
    return false
  }
  let size = @fs.file_size(abs_stl) catch { _ => 0L }
  size > 84L
}

///|
/// Exports `step_path` to a binary STL through OCCT's `DRAWEXE` with a fine
/// 0.01 mm chord deflection and a 5-degree angular deflection.
async fn occt_step_to_stl(
  occt : String,
  step_path : String,
  stl_path : String,
  deflection_mm : Double,
) -> Bool {
  let abs_step = absolute_path(step_path)
  let abs_stl = absolute_path(stl_path)
  let tcl = "pload ALL\ntestreadstep " +
    tcl_quote(abs_step) +
    " a\nincmesh a " +
    deflection_mm.to_string() +
    " -a 5 -parallel\nwritestl a " +
    tcl_quote(abs_stl) +
    "\nexit\n"
  let (r_in, w_in) = @process.write_to_process() catch { _ => return false }
  w_in.write(tcl) catch {
    _ => ()
  }
  w_in.close()
  let (code, _out) = @process.collect_output_merged(
    occt,
    ["-b"],
    extra_env=Map([("TK_SILENCE_DEPRECATION", "1")]),
    stdin=r_in,
  ) catch {
    _ => return false
  }
  if code != 0 || !is_regular_file(abs_stl) {
    return false
  }
  let size = @fs.file_size(abs_stl) catch { _ => 0L }
  size > 0L
}

///|
/// Converts `step_path` to a binary STL at `stl_path` and returns the backend
/// that produced it. Uses `solidcraft-cli` with fine quality when available
/// (unless `deflection_explicit` was requested) and falls back to OCCT with
/// `deflection_mm` chord deflection and 5-degree angular deflection.
async fn step_to_stl(
  step_path : String,
  stl_path : String,
  deflection_mm~ : Double = 0.01,
  deflection_explicit~ : Bool = false,
) -> StlExportBackend {
  if !is_regular_file(step_path) {
    cli_fail("no STEP file at \{step_path}; cannot export STL")
  }
  ensure_parent_dir(stl_path)
  if !deflection_explicit {
    match find_executable(["solidcraft-cli"]) {
      Some(sc) =>
        if solidcraft_step_to_stl(sc, step_path, stl_path) {
          return SolidCraftFine
        }
      None => ()
    }
  }
  match find_executable(["occt-draw", "DRAWEXE", "draw"]) {
    Some(occt) =>
      if occt_step_to_stl(occt, step_path, stl_path, deflection_mm) {
        return OcctDeflection(deflection_mm)
      } else {
        cli_fail("OCCT failed while converting \{step_path} to STL")
      }
    None =>
      if deflection_explicit {
        cli_fail(
          "occt-draw/DRAWEXE not found (required when --deflection is specified; checked ~/tools/bin and PATH)",
        )
      } else {
        cli_fail(
          "neither solidcraft-cli nor occt-draw/DRAWEXE found (checked ~/tools/bin and PATH)",
        )
      }
  }
}

///|
async fn step_to_3mf_in_tmp(
  tmp : String,
  step_path : String,
  threemf_path : String,
  deflection_mm~ : Double,
  deflection_explicit~ : Bool,
  command~ : String,
) -> Unit {
  let stl_path = tmp + "/mesh.stl"
  let backend = step_to_stl(
    step_path,
    stl_path,
    deflection_mm~,
    deflection_explicit~,
  )
  let stl_data = @fs.read_file(stl_path) catch {
    err => cli_fail("cannot read STL: \{err.to_string()}")
  }
  let model_name = path_stem(threemf_path)
  let library_version = @cad.get_version()
  let prov_tool = backend.tool_label()
  let prov_quality = backend.quality_label()
  let (model_xml, _n_tris) = stl_bytes_to_3mf_xml(
    stl_data.binary(),
    model_name,
    prov_tool,
    command,
    "gmlewis/cad",
    library_version,
  ) catch {
    CliError(msg) => cli_fail("STL conversion failed: " + msg)
  }

  //
  let stage_dir = tmp + "/pkg"
  @fs.mkdir(stage_dir + "/_rels", recursive=true, allow_exist=true) catch {
    err => cli_fail("cannot create 3MF staging directory: \{err.to_string()}")
  }
  @fs.mkdir(stage_dir + "/3D", recursive=true, allow_exist=true) catch {
    _ => ()
  }
  @fs.mkdir(stage_dir + "/Metadata", recursive=true, allow_exist=true) catch {
    _ => ()
  }
  let content_types = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Types xmlns=\"\{TYPES_NS}\">\n  <Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>\n  <Default Extension=\"model\" ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/>\n  <Default Extension=\"json\" ContentType=\"application/json\"/>\n</Types>\n"
  let rels = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Relationships xmlns=\"\{RELS_NS}\">\n  <Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>\n</Relationships>\n"
  let prov_version = if library_version != "" {
    library_version
  } else {
    "unknown"
  }
  let prov_json = "{\n  \"schema\": \"gmlewis/cad/mesh-provenance@1\",\n  \"schema_version\": 1,\n  \"source_step\": \"" +
    json_escape(absolute_path(step_path)) +
    "\",\n  \"version\": \"" +
    json_escape(prov_version) +
    "\",\n  \"command\": \"" +
    json_escape(command) +
    "\",\n  \"mesh_export\": {\n    \"tool\": \"" +
    json_escape(prov_tool) +
    "\",\n    \"quality\": \"" +
    json_escape(prov_quality) +
    "\",\n    \"lay_on_print_faces\": false\n  }\n}\n"
  let stage_files : Array[(String, String)] = [
    (stage_dir + "/[Content_Types].xml", content_types),
    (stage_dir + "/_rels/.rels", rels),
    (stage_dir + "/3D/3dmodel.model", model_xml),
    (stage_dir + "/Metadata/provenance.json", prov_json),
  ]
  for entry in stage_files {
    let (path, text) = entry
    @fs.write_file(path, text, create_mode=CreateOrTruncate) catch {
      err => cli_fail("cannot write \{path}: \{err.to_string()}")
    }
  }
  let abs_out = absolute_path(threemf_path)
  @fs.remove(abs_out, allow_missing=true) catch {
    _ => ()
  }
  let zip_code = @process.run(
    "zip",
    ["-1", "-q", "-r", abs_out, "."],
    cwd=stage_dir,
  ) catch {
    err => cli_fail("zip failed: \{err.to_string()}")
  }
  if zip_code != 0 || !is_regular_file(abs_out) {
    cli_fail("zip exited with \{zip_code}")
  }
}

///|
/// Packages `step_path` as an OrcaSlicer-ready 3MF archive at `threemf_path`.
async fn step_to_3mf(
  step_path : String,
  threemf_path : String,
  deflection_mm~ : Double = 0.01,
  deflection_explicit~ : Bool = false,
  command~ : String = "",
) -> Unit {
  ensure_parent_dir(threemf_path)
  let tmp = @fs.tmpdir(prefix="cad-3mf-") catch {
    err => cli_fail("cannot create temporary directory: \{err}")
  }
  defer (@fs.rmdir(tmp, recursive=true, allow_missing=true) catch { _ => () })
  step_to_3mf_in_tmp(
    tmp,
    step_path,
    threemf_path,
    deflection_mm~,
    deflection_explicit~,
    command~,
  )
}

///|
fn write_f32_le(buf : FixedArray[Byte], off : Int32, value : Double) -> Unit {
  let bits = Float::from_double(value).reinterpret_as_uint()
  buf[off] = (bits & 0xffU).to_byte()
  buf[off + 1] = ((bits >> 8) & 0xffU).to_byte()
  buf[off + 2] = ((bits >> 16) & 0xffU).to_byte()
  buf[off + 3] = ((bits >> 24) & 0xffU).to_byte()
}

///|
fn base64_encode(bytes : Bytes) -> String {
  let table = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  let len = bytes.length()
  let sb = StringBuilder(capacity=(len + 2) / 3 * 4)
  let mut i = 0
  while i < len {
    let b0 = bytes[i].to_int()
    let has1 = i + 1 < len
    let has2 = i + 2 < len
    let b1 = if has1 { bytes[i + 1].to_int() } else { 0 }
    let b2 = if has2 { bytes[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(table[(triple >> 18) & 0x3f].to_int().unsafe_to_char())
    sb.write_char(table[(triple >> 12) & 0x3f].to_int().unsafe_to_char())
    if has1 {
      sb.write_char(table[(triple >> 6) & 0x3f].to_int().unsafe_to_char())
    } else {
      sb.write_char('=')
    }
    if has2 {
      sb.write_char(table[triple & 0x3f].to_int().unsafe_to_char())
    } else {
      sb.write_char('=')
    }
    i = i + 3
  }
  sb.to_string()
}

///|
/// Converts a binary STL payload into a self-contained glTF 2.0 JSON document
/// with a single base64-encoded binary buffer, `POSITION` and `NORMAL`
/// accessors with exact `min`/`max` bounds, and a single mesh/node.
fn stl_bytes_to_gltf(
  stl : Bytes,
  name~ : String = "model",
) -> String raise CliError {
  if stl.length() < 84 {
    raise CliError("STL file too short (\{stl.length()} bytes)")
  }
  let tri_count = read_u32_le(stl, 80).reinterpret_as_int()
  if tri_count <= 0 {
    raise CliError("STL contains no triangles")
  }
  let expected = 84 + tri_count * 50
  if stl.length() < expected {
    raise CliError(
      "Truncated binary STL: expected \{expected} bytes, got \{stl.length()}",
    )
  }
  let vert_count = tri_count * 3
  let pos_bytes = vert_count * 12
  let total_bytes = pos_bytes * 2
  let bin : FixedArray[Byte] = FixedArray::make(total_bytes, b'\x00')
  let mut min_x = 1.0e300
  let mut min_y = 1.0e300
  let mut min_z = 1.0e300
  let mut max_x = -1.0e300
  let mut max_y = -1.0e300
  let mut max_z = -1.0e300
  let mut nmin_x = 1.0e300
  let mut nmin_y = 1.0e300
  let mut nmin_z = 1.0e300
  let mut nmax_x = -1.0e300
  let mut nmax_y = -1.0e300
  let mut nmax_z = -1.0e300
  let mut off = 84
  let mut p_off = 0
  let mut n_off = pos_bytes
  for _ in 0..<tri_count {
    let raw_nx = read_f32_le(stl, off)
    let raw_ny = read_f32_le(stl, off + 4)
    let raw_nz = read_f32_le(stl, off + 8)
    let x0 = read_f32_le(stl, off + 12)
    let y0 = read_f32_le(stl, off + 16)
    let z0 = read_f32_le(stl, off + 20)
    let x1 = read_f32_le(stl, off + 24)
    let y1 = read_f32_le(stl, off + 28)
    let z1 = read_f32_le(stl, off + 32)
    let x2 = read_f32_le(stl, off + 36)
    let y2 = read_f32_le(stl, off + 40)
    let z2 = read_f32_le(stl, off + 44)
    off = off + 50
    let mut nx = raw_nx
    let mut ny = raw_ny
    let mut nz = raw_nz
    let nlen2 = nx * nx + ny * ny + nz * nz
    if nlen2 < 1.0e-12 {
      let ax = x1 - x0
      let ay = y1 - y0
      let az = z1 - z0
      let bx = x2 - x0
      let by = y2 - y0
      let bz = z2 - z0
      let cx = ay * bz - az * by
      let cy = az * bx - ax * bz
      let cz = ax * by - ay * bx
      let clen = (cx * cx + cy * cy + cz * cz).sqrt()
      if clen > 1.0e-12 {
        nx = cx / clen
        ny = cy / clen
        nz = cz / clen
      } else {
        nx = 0.0
        ny = 0.0
        nz = 1.0
      }
    } else {
      let nlen = nlen2.sqrt()
      nx = nx / nlen
      ny = ny / nlen
      nz = nz / nlen
    }
    if nx < nmin_x {
      nmin_x = nx
    }
    if nx > nmax_x {
      nmax_x = nx
    }
    if ny < nmin_y {
      nmin_y = ny
    }
    if ny > nmax_y {
      nmax_y = ny
    }
    if nz < nmin_z {
      nmin_z = nz
    }
    if nz > nmax_z {
      nmax_z = nz
    }
    for v in [(x0, y0, z0), (x1, y1, z1), (x2, y2, z2)] {
      let (vx, vy, vz) = v
      if vx < min_x {
        min_x = vx
      }
      if vx > max_x {
        max_x = vx
      }
      if vy < min_y {
        min_y = vy
      }
      if vy > max_y {
        max_y = vy
      }
      if vz < min_z {
        min_z = vz
      }
      if vz > max_z {
        max_z = vz
      }
      write_f32_le(bin, p_off, vx)
      write_f32_le(bin, p_off + 4, vy)
      write_f32_le(bin, p_off + 8, vz)
      p_off = p_off + 12
      write_f32_le(bin, n_off, nx)
      write_f32_le(bin, n_off + 4, ny)
      write_f32_le(bin, n_off + 8, nz)
      n_off = n_off + 12
    }
  }
  let b64 = base64_encode(Bytes::from_array(bin))
  let doc = jobj([
    (
      "asset",
      jobj([("version", jstr("2.0")), ("generator", jstr("gmlewis/cad/cli"))]),
    ),
    ("scene", jnum(0.0)),
    ("scenes", jarr([jobj([("nodes", jarr([jnum(0.0)]))])])),
    ("nodes", jarr([jobj([("mesh", jnum(0.0)), ("name", jstr(name))])])),
    (
      "materials",
      jarr([
        jobj([
          ("name", jstr(name + "_material")),
          (
            "pbrMetallicRoughness",
            jobj([
              (
                "baseColorFactor",
                jarr([jnum(0.75), jnum(0.77), jnum(0.8), jnum(1.0)]),
              ),
              ("metallicFactor", jnum(0.2)),
              ("roughnessFactor", jnum(0.45)),
            ]),
          ),
        ]),
      ]),
    ),
    (
      "meshes",
      jarr([
        jobj([
          ("name", jstr(name)),
          (
            "primitives",
            jarr([
              jobj([
                (
                  "attributes",
                  jobj([("POSITION", jnum(0.0)), ("NORMAL", jnum(1.0))]),
                ),
                ("material", jnum(0.0)),
                ("mode", jnum(4.0)),
              ]),
            ]),
          ),
        ]),
      ]),
    ),
    (
      "buffers",
      jarr([
        jobj([
          ("byteLength", jnum(total_bytes.to_double())),
          ("uri", jstr("data:application/octet-stream;base64," + b64)),
        ]),
      ]),
    ),
    (
      "bufferViews",
      jarr([
        jobj([
          ("buffer", jnum(0.0)),
          ("byteOffset", jnum(0.0)),
          ("byteLength", jnum(pos_bytes.to_double())),
          ("target", jnum(34962.0)),
        ]),
        jobj([
          ("buffer", jnum(0.0)),
          ("byteOffset", jnum(pos_bytes.to_double())),
          ("byteLength", jnum(pos_bytes.to_double())),
          ("target", jnum(34962.0)),
        ]),
      ]),
    ),
    (
      "accessors",
      jarr([
        jobj([
          ("bufferView", jnum(0.0)),
          ("componentType", jnum(5126.0)),
          ("count", jnum(vert_count.to_double())),
          ("type", jstr("VEC3")),
          ("min", jarr([jnum(min_x), jnum(min_y), jnum(min_z)])),
          ("max", jarr([jnum(max_x), jnum(max_y), jnum(max_z)])),
        ]),
        jobj([
          ("bufferView", jnum(1.0)),
          ("componentType", jnum(5126.0)),
          ("count", jnum(vert_count.to_double())),
          ("type", jstr("VEC3")),
          ("min", jarr([jnum(nmin_x), jnum(nmin_y), jnum(nmin_z)])),
          ("max", jarr([jnum(nmax_x), jnum(nmax_y), jnum(nmax_z)])),
        ]),
      ]),
    ),
  ])
  doc.stringify() + "\n"
}
