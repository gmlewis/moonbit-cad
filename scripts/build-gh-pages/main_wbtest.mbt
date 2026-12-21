///|
fn make_step(
  timestamp : String,
  version : String,
  cmd : String,
  coords : String,
) -> String {
  "ISO-10303-21;\n" +
  "HEADER;\n" +
  "FILE_DESCRIPTION(('MoonBit STEP'),'2;1');\n" +
  "FILE_NAME('assembly.step','\{timestamp}',('author'),('org'),'\{version}','\{cmd}','');\n" +
  "FILE_SCHEMA(('AP214'));\n" +
  "ENDSEC;\n" +
  "DATA;\n" +
  "#1 = CARTESIAN_POINT('',(\{coords}));\n" +
  "ENDSEC;\n" +
  "END-ISO-10303-21;\n"
}

///|
async fn write_text(path : String, text : String) -> Unit {
  let mut last = -1
  for i, ch in path {
    if ch == '/' {
      last = i
    }
  }
  if last > 0 {
    let parent = path[:last].to_owned()
    @fs.mkdir(parent, permission=0o755, recursive=true, allow_exist=true)
  }
  @fs.write_file(path, text, create_mode=@fs.CreateMode::CreateOrTruncate)
}

///|
async fn make_fake_workspace(root : String) -> (String, String) {
  let cad_repo = path_join(root, "moonbit-cad")
  let step_repo = path_join(root, "moonbit-step")
  write_text(
    path_join(cad_repo, "moon.work"),
    "members = [\n  \".\",\n  \"../moonbit-step\",\n]\n",
  )
  write_text(
    path_join(cad_repo, "moon.mod"),
    "name = \"gmlewis/cad\"\nversion = \"0.2.38\"\n",
  )
  write_text(
    path_join(cad_repo, "moon.pkg"),
    "import {\n  \"gmlewis/step/cad\" @step_cad,\n}\n\nimport {\n  \"gmlewis/step/testonly\",\n} for \"test\"\n",
  )
  write_text(path_join(cad_repo, "cad.mbt"), "pub fn version() -> Int { 1 }\n")
  write_text(path_join(cad_repo, "cad_test.mbt"), "test { assert_eq(1, 1) }\n")
  write_text(
    path_join(cad_repo, "cad_wbtest.mbt"),
    "test { assert_eq(1, 1) }\n",
  )
  write_text(
    path_join(cad_repo, "pkg.generated.mbti"),
    "package \"gmlewis/cad\"\n",
  )
  write_text(path_join(cad_repo, "README.md"), "# cad\n")
  write_text(
    path_join(step_repo, "moon.mod"),
    "name = \"gmlewis/step\"\nversion = \"0.2.28\"\n",
  )
  write_text(path_join(step_repo, "cad/moon.pkg"), "import {\n}\n")
  write_text(
    path_join(step_repo, "cad/solid.mbt"),
    "pub fn box() -> Int { 42 }\n",
  )
  write_text(
    path_join(step_repo, "cad/solid_test.mbt"),
    "test { assert_eq(42, 42) }\n",
  )
  write_text(path_join(step_repo, "testonly/moon.pkg"), "import {\n}\n")
  write_text(
    path_join(step_repo, "testonly/helper.mbt"),
    "pub fn unused() -> Int { 0 }\n",
  )
  write_text(
    path_join(cad_repo, "build-part.sh"),
    "#!/usr/bin/env bash\nexit 0\n",
  )
  write_text(
    path_join(cad_repo, "examples/run-example.sh"),
    "#!/usr/bin/env bash\nexit 0\n",
  )
  write_text(path_join(cad_repo, "scripts/step_to_glb.py"), "# step_to_glb\n")
  write_text(
    path_join(cad_repo, "scripts/check-explode/main.mbt"),
    "fn main { () }\n",
  )
  write_text(
    path_join(cad_repo, "scripts/render-views/main.mbt"),
    "fn main { () }\n",
  )
  write_text(
    path_join(cad_repo, "scripts/explode-plan/main.mbt"),
    "fn main { () }\n",
  )
  write_text(
    path_join(cad_repo, "scripts/explode-plan/main_test.mbt"),
    "test { () }\n",
  )
  write_text(
    path_join(cad_repo, "scripts/md-view.css"),
    "body { margin: 0; }\n",
  )
  write_text(path_join(cad_repo, "scripts/viewer.js"), "// viewer\n")
  write_text(
    path_join(cad_repo, "scripts/build-gh-pages/main.mbt"),
    "fn main { () }\n",
  )
  let ex1 = path_join(cad_repo, "examples/01-demo-wheel")
  write_text(path_join(ex1, "moon.pkg"), "import {\n  \"gmlewis/cad\",\n}\n")
  write_text(path_join(ex1, "wheel.mbt"), "pub fn build() -> Int { 1 }\n")
  write_text(path_join(ex1, "wheel_test.mbt"), "test { assert_eq(1, 1) }\n")
  write_text(
    path_join(ex1, "README.md"),
    "# Demo Wheel\n\nA demo wheel assembly.\n",
  )
  write_text(
    path_join(ex1, "cmd/moon.pkg"),
    "import {\n  \"gmlewis/cad/examples/01-demo-wheel\" @wheel,\n}\n",
  )
  write_text(
    path_join(ex1, "cmd/main.mbt"),
    "fn main { ignore(@wheel.build()) }\n",
  )
  (cad_repo, step_repo)
}

///|
test "sha256 standard vectors" {
  let h0 = Sha256::new()
  assert_eq(
    h0.finalize_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  let h1 = Sha256::new()
  h1.update_str("abc")
  assert_eq(
    h1.finalize_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
async test "hash_step_data ignores header and detects data change" {
  let td = @fs.tmpdir(prefix="bgp_step_")
  let p1 = path_join(td, "a.step")
  let p2 = path_join(td, "b.step")
  let p3 = path_join(td, "c.step")
  write_text(
    p1,
    make_step(
      "2026-01-01T00:00:00", "0.1.0", "MOONBIT_STEP_COMMAND=foo", "0.0,0.0,0.0",
    ),
  )
  write_text(
    p2,
    make_step(
      "2026-12-02T12:34:56", "0.2.38", "MOONBIT_STEP_COMMAND=bar", "0.0,0.0,0.0",
    ),
  )
  write_text(
    p3,
    make_step(
      "2026-12-02T12:34:56", "0.2.38", "MOONBIT_STEP_COMMAND=bar", "1.0,2.0,3.0",
    ),
  )
  let h1 = hash_step_data(p1)
  let h2 = hash_step_data(p2)
  let h3 = hash_step_data(p3)
  assert_eq(h1, h2)
  assert_not_eq(h1, h3)
  let plain1 = path_join(td, "plain1.step")
  let plain2 = path_join(td, "plain2.step")
  write_text(plain1, "no data marker here A\n")
  write_text(plain2, "no data marker here B\n")
  assert_not_eq(hash_step_data(plain1), hash_step_data(plain2))
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "collect_example_source_files resolves workspace imports and excludes tests" {
  let td = @fs.tmpdir(prefix="bgp_ws_")
  let (cad_repo, step_repo) = make_fake_workspace(td)
  let ex1 = path_join(cad_repo, "examples/01-demo-wheel")
  let files = collect_example_source_files(cad_repo, ex1)
  let cad_res = @fs.realpath(cad_repo)
  let step_res = @fs.realpath(step_repo)
  let ex1_res = @fs.realpath(ex1)
  assert_true(files.contains(path_join(ex1_res, "wheel.mbt")))
  assert_true(files.contains(path_join(ex1_res, "cmd/main.mbt")))
  assert_true(files.contains(path_join(cad_res, "cad.mbt")))
  assert_true(files.contains(path_join(cad_res, "moon.mod")))
  assert_true(files.contains(path_join(step_res, "cad/solid.mbt")))
  assert_true(files.contains(path_join(step_res, "moon.mod")))
  assert_true(files.contains(path_join(cad_res, "build-part.sh")))
  assert_true(
    files.contains(path_join(cad_res, "scripts/explode-plan/main.mbt")),
  )
  assert_false(files.contains(path_join(ex1_res, "wheel_test.mbt")))
  assert_false(files.contains(path_join(cad_res, "cad_test.mbt")))
  assert_false(files.contains(path_join(cad_res, "cad_wbtest.mbt")))
  assert_false(files.contains(path_join(cad_res, "pkg.generated.mbti")))
  assert_false(files.contains(path_join(cad_res, "README.md")))
  assert_false(files.contains(path_join(step_res, "cad/solid_test.mbt")))
  assert_false(files.contains(path_join(step_res, "testonly/helper.mbt")))
  assert_false(
    files.contains(path_join(cad_res, "scripts/explode-plan/main_test.mbt")),
  )
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "tier1 tier2 tier3 caching and api preservation" {
  let td = @fs.tmpdir(prefix="bgp_cache_")
  let (cad_repo, _) = make_fake_workspace(td)
  let site_dir = path_join(cad_repo, "_site")
  let cache_dir = path_join(td, "remote-cache")
  let tool_versions : Map[String, String] = {
    "solidcraft-cli": "1.0.0",
    "occt": "/usr/bin/DRAWEXE",
  }
  write_text(
    path_join(cache_dir, "api/cad/index.html"),
    "<html>api docs</html>",
  )
  let coords : Ref[String] = { val: "0.0,0.0,0.0", }
  let cmds : Ref[Array[Array[String]]] = { val: [], }
  let fake_runner = async fn(
    cmd : String,
    args : Array[String],
    _cwd : String,
  ) -> Int32 raise BuildError {
    let full : Array[String] = [cmd, ..args]
    cmds.val.push(full)
    if cmd == "moon" {
      return 0
    }
    if cmd == "./build-part.sh" {
      let prefix = args[0]
      let bdir = path_join(path_join(cad_repo, "build"), prefix)
      @fs.mkdir(bdir, permission=0o755, recursive=true, allow_exist=true) catch {
        err => raise BuildError(err.to_string())
      }
      if !args.contains("--post-only") {
        write_text(
          path_join(bdir, "START-HERE.md"),
          "# Example \{prefix}\n\nGenerated docs.\n",
        ) catch {
          err => raise BuildError(err.to_string())
        }
        write_text(
          path_join(bdir, "assembly.step"),
          make_step("2026-12-02T00:00:00", "0.2.38", "test", coords.val),
        ) catch {
          err => raise BuildError(err.to_string())
        }
      }
      if !args.contains("--generate-only") {
        write_text(path_join(bdir, "assembly.glb"), "GLB:" + coords.val) catch {
          err => raise BuildError(err.to_string())
        }
        write_text(path_join(bdir, "explode.json"), "{\"parts\": []}\n") catch {
          err => raise BuildError(err.to_string())
        }
        write_text(path_join(bdir, "views/iso.png"), "PNG:" + coords.val) catch {
          err => raise BuildError(err.to_string())
        }
      }
      return 0
    }
    if cmd == "pandoc" {
      let mut out_html = ""
      for i in 0..<(args.length() - 1) {
        if args[i] == "-o" {
          out_html = args[i + 1]
          break
        }
      }
      write_text(
        out_html, "<!doctype html><html><body><h1>Rendered</h1></body></html>",
      ) catch {
        err => raise BuildError(err.to_string())
      }
      return 0
    }
    raise BuildError("unexpected cmd: \{cmd}")
  }
  // 1) Cold build (Tier 3) into cache_dir
  let rc1 = run_build_site(
    ["--out", cache_dir, "--jobs", "1"],
    cad_repo,
    Some(tool_versions),
    fake_runner,
  )
  assert_eq(rc1, 0)
  assert_true(is_file(path_join(cache_dir, "manifest.json")))
  assert_true(
    is_file(path_join(cache_dir, "examples/01-demo-wheel/index.html")),
  )
  assert_true(
    is_file(path_join(cache_dir, "examples/01-demo-wheel/assembly.glb")),
  )
  assert_true(is_file(path_join(cache_dir, "api/cad/index.html")))
  // 2) Tier 1 cache hit: nothing changed -> skips all subprocesses
  cmds.val = []
  let rc2 = run_build_site(
    ["--out", site_dir, "--cache-from", cache_dir, "--jobs", "1"],
    cad_repo,
    Some(tool_versions),
    fake_runner,
  )
  assert_eq(rc2, 0)
  assert_eq(cmds.val.length(), 0)
  assert_true(is_file(path_join(site_dir, "api/cad/index.html")))
  assert_eq(
    @fs.read_file(path_join(site_dir, "examples/01-demo-wheel/assembly.glb")).text(),
    "GLB:0.0,0.0,0.0",
  )
  // Add stale example dir to verify cleanup while api/ is preserved
  write_text(path_join(site_dir, "examples/99-stale/index.html"), "stale")
  // 3) Tier 2 geometry reuse: edit source comment, STEP DATA unchanged
  write_text(
    path_join(cad_repo, "examples/01-demo-wheel/wheel.mbt"),
    "// updated doc comment\npub fn build() -> Int { 1 }\n",
  )
  cmds.val = []
  let rc3 = run_build_site(
    ["--out", site_dir, "--cache-from", site_dir, "--jobs", "1"],
    cad_repo,
    Some(tool_versions),
    fake_runner,
  )
  assert_eq(rc3, 0)
  let mut saw_gen_only = false
  let mut saw_post_only = false
  for c in cmds.val {
    if c.length() >= 3 &&
      c[0] == "./build-part.sh" &&
      c[1] == "01" &&
      c[2] == "--generate-only" {
      saw_gen_only = true
    }
    if c.contains("--post-only") {
      saw_post_only = true
    }
  }
  assert_true(saw_gen_only)
  assert_false(saw_post_only)
  assert_false(is_dir(path_join(site_dir, "examples/99-stale")))
  assert_true(is_file(path_join(site_dir, "api/cad/index.html")))
  // 4) Tier 3 geometry change: edit source AND change STEP DATA coords
  write_text(
    path_join(cad_repo, "examples/01-demo-wheel/wheel.mbt"),
    "// geometry changed\npub fn build() -> Int { 2 }\n",
  )
  coords.val = "9.0,8.0,7.0"
  cmds.val = []
  let rc4 = run_build_site(
    ["--out", site_dir, "--cache-from", site_dir, "--jobs", "1"],
    cad_repo,
    Some(tool_versions),
    fake_runner,
  )
  assert_eq(rc4, 0)
  let mut saw_post_t3 = false
  for c in cmds.val {
    if c.contains("--post-only") {
      saw_post_t3 = true
    }
  }
  assert_true(saw_post_t3)
  assert_eq(
    @fs.read_file(path_join(site_dir, "examples/01-demo-wheel/assembly.glb")).text(),
    "GLB:9.0,8.0,7.0",
  )
  assert_true(is_file(path_join(site_dir, "api/cad/index.html")))
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
test "compare_slug orders examples numerically, not by name length" {
  assert_true(compare_slug("01-motorized-wheel", "09-fox-bot") < 0)
  assert_true(compare_slug("09-fox-bot", "10-makerstore-joint") < 0)
  assert_true(compare_slug("10-makerstore-joint", "14-krc-actuator") < 0)
  assert_true(compare_slug("02-planetary-actuator", "03-hip-joint") < 0)
  assert_eq(compare_slug("03-hip-joint", "03-hip-joint"), 0)
  // Slugs without a numeric prefix fall back to lexical order.
  assert_true(compare_slug("beta-demo", "alpha-demo") > 0)
}

///|
async test "discover_examples returns examples in numeric slug order" {
  let td = @fs.tmpdir(prefix="bgp_discover_")
  for name in ["01-alpha", "02-b", "10-ten", "09-nine", "03-cc"] {
    write_text(
      path_join(path_join(td, "examples/" + name), "moon.pkg"),
      "pkgtype(kind: \"executable\")\n",
    )
  }
  write_text(path_join(td, "examples/common/README.md"), "not an example\n")
  write_text(path_join(td, "examples/notes.txt"), "not a directory\n")
  let found = discover_examples(td)
  let slugs = found.map(fn(p) { p.1 })
  assert_eq(slugs.join(","), "01-alpha,02-b,03-cc,09-nine,10-ten")
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "write_catalog_index emits cards in numeric slug order" {
  let td = @fs.tmpdir(prefix="bgp_index_")
  let cards : Array[Card] = [
    {
      slug: "10-ten",
      title: "Ten",
      desc: "",
      href: "examples/10-ten/",
      thumb: "",
    },
    { slug: "02-b", title: "B", desc: "", href: "examples/02-b/", thumb: "", },
    {
      slug: "01-alpha",
      title: "Alpha",
      desc: "",
      href: "examples/01-alpha/",
      thumb: "",
    },
  ]
  write_catalog_index(
    td, "gmlewis/cad", "0.0.0", "https://example.com/repo", cards,
  )
  let html = @fs.read_file(path_join(td, "index.html")).text()
  let index_of = fn(needle : String) -> Int32 {
    match html.find(needle) {
      Some(i) => i
      None => -1
    }
  }
  let i01 = index_of("examples/01-alpha")
  let i02 = index_of("examples/02-b")
  let i10 = index_of("examples/10-ten")
  assert_true(i01 >= 0)
  assert_true(i01 < i02)
  assert_true(i02 < i10)
  assert_true(html.contains("moonbit-cad-catalog-scroll"))
  assert_true(html.contains("sessionStorage"))
  assert_true(html.contains("scrollRestoration"))
  assert_true(html.contains("pageshow"))
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "motion-demo.gif takes priority as card thumb with 3D Motion badge" {
  let td = @fs.tmpdir(prefix="bgp_motion_card_")
  let ex_dir = path_join(td, "examples/01-wheel")
  let site_ex_dir = path_join(td, "_site/examples/01-wheel")
  write_text(path_join(ex_dir, "README.md"), "# Wheel\n\nA wheel.\n")
  write_text(path_join(site_ex_dir, "views/isometric.png"), "PNG")
  write_text(path_join(site_ex_dir, "motion-demo.gif"), "GIF89a")

  //
  let card = make_card_from_site(ex_dir, "01-wheel", site_ex_dir)
  assert_eq(card.thumb, "examples/01-wheel/motion-demo.gif")

  //
  write_catalog_index(
    path_join(td, "_site"),
    "gmlewis/cad",
    "0.0.0",
    "https://example.com/repo",
    [card],
  )
  let html = @fs.read_file(path_join(td, "_site/index.html")).text()
  assert_true(html.contains("examples/01-wheel/motion-demo.gif"))
  assert_true(html.contains("3D Motion"))
  assert_true(html.contains("motion-badge"))

  //
  @fs.remove(path_join(site_ex_dir, "motion-demo.gif"))
  let fallback = make_card_from_site(ex_dir, "01-wheel", site_ex_dir)
  assert_eq(fallback.thumb, "examples/01-wheel/views/isometric.png")

  //
  @fs.rmdir(td, recursive=true, allow_missing=true)
}
