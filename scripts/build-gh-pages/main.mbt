///|
/// Build the static GitHub Pages catalog site for moonbit-cad (`_site/`).
///
/// Discovers every runnable example under `examples/<NN>-*`, builds its full
/// package via `./build-part.sh` (with smart two-tier caching via `--cache-from`,
/// or `--reuse-build` when `build/<NN>/` already exists), renders each example's
/// `START-HERE.md` as `_site/examples/<dir>/index.html`, writes
/// `_site/manifest.json`, and writes a responsive catalog landing page at
/// `_site/index.html`. Existing `_site/api/` (or `<cache-from>/api/`) is always
/// preserved across builds.
///
/// Usage:
///   moon run scripts/build-gh-pages -- [--out DIR] [--only CSV] [--reuse-build]
///       [--style-only] [--cache-from DIR] [--no-cache|--force] [--jobs N]
///       [--repo-url URL]

///|
let manifest_schema : Int32 = 1

///|
suberror BuildError {
  BuildError(String)
}

///|
struct Card {
  slug : String
  title : String
  desc : String
  href : String
  thumb : String
}

///|
struct PendingWork {
  ex_dir : String
  slug : String
  source_hash : String
  template_hash : String
  cached_entry : Map[String, String]
}

///|
struct WorkerResult {
  slug : String
  card : Card
  entry : Map[String, String]
  tier : String
}

///|
struct CliArgs {
  out : String
  only : String
  reuse_build : Bool
  style_only : Bool
  cache_from : String
  no_cache : Bool
  jobs : Int32
  repo_url : String
  show_help : Bool
}

// ---------------------------------------------------------------------------
// Pure MoonBit SHA-256 (FIPS 180-4)
// ---------------------------------------------------------------------------

///|
let sha256_k : FixedArray[UInt32] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
  0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
  0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
  0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
  0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
  0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
  0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
  0xc67178f2,
]

///|
struct Sha256 {
  state : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut buf_len : Int32
  mut total_len : UInt64
}

///|
fn Sha256::new() -> Sha256 {
  {
    state: [
      0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
      0x5be0cd19,
    ],
    buf: FixedArray::make(64, b'\x00'),
    buf_len: 0,
    total_len: 0UL,
  }
}

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn Sha256::compress(self : Sha256) -> Unit {
  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  for i in 0..<16 {
    let j = i * 4
    w[i] = (self.buf[j].to_uint() << 24) |
      (self.buf[j + 1].to_uint() << 16) |
      (self.buf[j + 2].to_uint() << 8) |
      self.buf[j + 3].to_uint()
  }
  for i in 16..<64 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = self.state[0]
  let mut b = self.state[1]
  let mut c = self.state[2]
  let mut d = self.state[3]
  let mut e = self.state[4]
  let mut f = self.state[5]
  let mut g = self.state[6]
  let mut h = self.state[7]
  for i in 0..<64 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = h + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  self.state[0] = self.state[0] + a
  self.state[1] = self.state[1] + b
  self.state[2] = self.state[2] + c
  self.state[3] = self.state[3] + d
  self.state[4] = self.state[4] + e
  self.state[5] = self.state[5] + f
  self.state[6] = self.state[6] + g
  self.state[7] = self.state[7] + h
}

///|
fn Sha256::update_byte(self : Sha256, b : Byte) -> Unit {
  self.buf[self.buf_len] = b
  self.buf_len += 1
  self.total_len += 1UL
  if self.buf_len == 64 {
    self.compress()
    self.buf_len = 0
  }
}

///|
fn Sha256::update_bytes(self : Sha256, data : Bytes) -> Unit {
  for i in 0..<data.length() {
    self.update_byte(data[i])
  }
}

///|
fn Sha256::update_str(self : Sha256, text : String) -> Unit {
  self.update_bytes(@utf8.encode(text))
}

///|
fn Sha256::finalize_hex(self : Sha256) -> String {
  let bit_len = self.total_len * 8UL
  self.update_byte(b'\x80')
  while self.buf_len != 56 {
    self.update_byte(b'\x00')
  }
  for shift in [56, 48, 40, 32, 24, 16, 8, 0] {
    self.update_byte(((bit_len >> shift) & 0xffUL).to_byte())
  }
  let hex_chars = "0123456789abcdef".to_array()
  let out = StringBuilder()
  for i in 0..<8 {
    let word = self.state[i]
    for shift in [28, 24, 20, 16, 12, 8, 4, 0] {
      let nibble = ((word >> shift) & 0xfU).reinterpret_as_int()
      out.write_char(hex_chars[nibble])
    }
  }
  out.to_string()
}

// ---------------------------------------------------------------------------
// CSS templates
// ---------------------------------------------------------------------------

///|
let catalog_css : String =
  #|:root {
  #|  --bg: #f6f8fa;
  #|  --surface: #ffffff;
  #|  --fg: #1f2328;
  #|  --muted: #59636e;
  #|  --border: #d0d7de;
  #|  --accent: #0969da;
  #|  --shadow: 0 2px 10px rgba(31, 35, 40, 0.06);
  #|  --shadow-hover: 0 10px 28px rgba(9, 105, 218, 0.14);
  #|}
  #|@media (prefers-color-scheme: dark) {
  #|  :root {
  #|    --bg: #0d1117;
  #|    --surface: #161b22;
  #|    --fg: #e6edf3;
  #|    --muted: #8b949e;
  #|    --border: #30363d;
  #|    --accent: #58a6ff;
  #|    --shadow: 0 2px 12px rgba(0, 0, 0, 0.35);
  #|    --shadow-hover: 0 12px 30px rgba(88, 166, 255, 0.18);
  #|  }
  #|}
  #|* { box-sizing: border-box; }
  #|body {
  #|  margin: 0;
  #|  background: var(--bg);
  #|  color: var(--fg);
  #|  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
  #|  line-height: 1.55;
  #|}
  #|header.hero {
  #|  max-width: 1240px;
  #|  margin: 0 auto;
  #|  padding: 2.5rem 1.5rem 1.25rem;
  #|}
  #|.hero-top {
  #|  display: flex;
  #|  flex-wrap: wrap;
  #|  align-items: baseline;
  #|  justify-content: space-between;
  #|  gap: 1rem;
  #|}
  #|.hero h1 {
  #|  margin: 0;
  #|  font-size: 2.1rem;
  #|  font-weight: 700;
  #|  letter-spacing: -0.02em;
  #|}
  #|.hero-links {
  #|  display: flex;
  #|  gap: 0.75rem;
  #|  align-items: center;
  #|}
  #|.pill {
  #|  display: inline-flex;
  #|  align-items: center;
  #|  gap: 0.35rem;
  #|  padding: 0.32rem 0.75rem;
  #|  border: 1px solid var(--border);
  #|  border-radius: 999px;
  #|  background: var(--surface);
  #|  color: var(--fg);
  #|  font-size: 0.85rem;
  #|  font-weight: 550;
  #|  text-decoration: none;
  #|}
  #|.pill:hover {
  #|  border-color: var(--accent);
  #|  color: var(--accent);
  #|}
  #|.hero p.subtitle {
  #|  margin: 0.55rem 0 1.2rem;
  #|  color: var(--muted);
  #|  max-width: 760px;
  #|  font-size: 1.02rem;
  #|}
  #|.search-bar {
  #|  width: 100%;
  #|  max-width: 440px;
  #|  padding: 0.55rem 0.9rem;
  #|  border: 1px solid var(--border);
  #|  border-radius: 9px;
  #|  background: var(--surface);
  #|  color: var(--fg);
  #|  font: inherit;
  #|  font-size: 0.95rem;
  #|}
  #|.search-bar:focus {
  #|  outline: 2px solid var(--accent);
  #|  border-color: var(--accent);
  #|}
  #|main {
  #|  max-width: 1240px;
  #|  margin: 0 auto;
  #|  padding: 0.5rem 1.5rem 4rem;
  #|}
  #|.grid {
  #|  display: grid;
  #|  grid-template-columns: repeat(auto-fill, minmax(290px, 1fr));
  #|  gap: 1.25rem;
  #|}
  #|.card {
  #|  display: flex;
  #|  flex-direction: column;
  #|  border: 1px solid var(--border);
  #|  border-radius: 12px;
  #|  overflow: hidden;
  #|  background: var(--surface);
  #|  color: inherit;
  #|  text-decoration: none;
  #|  box-shadow: var(--shadow);
  #|  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
  #|}
  #|.card:hover {
  #|  transform: translateY(-3px);
  #|  border-color: var(--accent);
  #|  box-shadow: var(--shadow-hover);
  #|}
  #|.thumb-wrap {
  #|  position: relative;
  #|  aspect-ratio: 4 / 3;
  #|  background: radial-gradient(circle at 50% 45%, rgba(100, 145, 210, 0.14), transparent 75%);
  #|  display: flex;
  #|  align-items: center;
  #|  justify-content: center;
  #|  overflow: hidden;
  #|  border-bottom: 1px solid var(--border);
  #|}
  #|.thumb-wrap img {
  #|  width: 100%;
  #|  height: 100%;
  #|  object-fit: contain;
  #|  display: block;
  #|}
  #|.motion-badge {
  #|  position: absolute;
  #|  top: 0.55rem;
  #|  right: 0.55rem;
  #|  display: inline-flex;
  #|  align-items: center;
  #|  gap: 0.3rem;
  #|  padding: 0.18rem 0.55rem;
  #|  border-radius: 999px;
  #|  background: rgba(9, 105, 218, 0.9);
  #|  color: #ffffff;
  #|  font-size: 0.72rem;
  #|  font-weight: 650;
  #|  letter-spacing: 0.02em;
  #|  box-shadow: 0 2px 6px rgba(0, 0, 0, 0.22);
  #|  backdrop-filter: blur(4px);
  #|  pointer-events: none;
  #|}
  #|.thumb-placeholder {
  #|  color: var(--muted);
  #|  font-size: 0.9rem;
  #|}
  #|.card-body {
  #|  padding: 0.95rem 1.05rem 1.1rem;
  #|  display: flex;
  #|  flex-direction: column;
  #|  gap: 0.35rem;
  #|  flex: 1;
  #|}
  #|.card-tag {
  #|  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  #|  font-size: 0.78rem;
  #|  color: var(--accent);
  #|  font-weight: 600;
  #|}
  #|.card-title {
  #|  margin: 0;
  #|  font-size: 1.08rem;
  #|  font-weight: 650;
  #|}
  #|.card-desc {
  #|  margin: 0;
  #|  font-size: 0.88rem;
  #|  color: var(--muted);
  #|  display: -webkit-box;
  #|  -webkit-line-clamp: 3;
  #|  -webkit-box-orient: vertical;
  #|  overflow: hidden;
  #|}
  #|footer {
  #|  max-width: 1240px;
  #|  margin: 0 auto;
  #|  padding: 1.5rem;
  #|  border-top: 1px solid var(--border);
  #|  color: var(--muted);
  #|  font-size: 0.85rem;
  #|  display: flex;
  #|  flex-wrap: wrap;
  #|  justify-content: space-between;
  #|  gap: 0.75rem;
  #|}
  #|footer a { color: var(--accent); text-decoration: none; }
  #|footer a:hover { text-decoration: underline; }
  #|

///|
let breadcrumb_css : String =
  #|<style>
  #|.gh-pages-nav {
  #|  display: flex;
  #|  flex-wrap: wrap;
  #|  align-items: center;
  #|  justify-content: space-between;
  #|  gap: 0.75rem;
  #|  margin: -1rem 0 1.4rem;
  #|  padding-bottom: 0.75rem;
  #|  border-bottom: 1px solid var(--border);
  #|  font-size: 0.9rem;
  #|}
  #|.gh-pages-nav a {
  #|  color: var(--accent);
  #|  text-decoration: none;
  #|  font-weight: 600;
  #|}
  #|.gh-pages-nav a:hover { text-decoration: underline; }
  #|</style>
  #|

// ---------------------------------------------------------------------------
// Path, string, and filesystem helpers
// ---------------------------------------------------------------------------

///|
fn path_join(a : String, b : String) -> String {
  if a == "" {
    b
  } else if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn is_abs_path(p : String) -> Bool {
  p.has_prefix("/")
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for part in text.split("\n") {
    let s = part.to_owned()
    if s.has_suffix("\r") {
      out.push(s[:s.length() - 1].to_owned())
    } else {
      out.push(s)
    }
  }
  out
}

///|
fn html_escape(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#x27;")
}

///|
fn example_prefix(slug : String) -> String {
  let chars = slug.to_array()
  for i, ch in chars {
    if ch == '-' || ch == '_' {
      return slug[:i].to_owned()
    }
  }
  slug
}

///|
/// Numeric value of the leading digits of an example slug (`01` -> 1), or
/// `-1` when the prefix is not all digits.
fn example_number(slug : String) -> Int32 {
  let prefix = example_prefix(slug)
  let mut value = 0
  let mut digits = 0
  for ch in prefix {
    if ch < '0' || ch > '9' {
      return -1
    }
    value = value * 10 + (ch.to_int() - '0'.to_int())
    digits += 1
  }
  if digits == 0 {
    -1
  } else {
    value
  }
}

///|
/// Canonical example ordering: numeric `NN` prefix first (01, 02, ..., 10),
/// then plain lexical order. `Array::sort` cannot be used here because
/// `String::compare` is shortlex (length first), which would order examples
/// by name length instead of by number.
fn compare_slug(a : String, b : String) -> Int32 {
  let na = example_number(a)
  let nb = example_number(b)
  if na >= 0 && nb >= 0 && na != nb {
    na.compare(nb)
  } else {
    a.lexical_compare(b)
  }
}

///|
fn lstrip_zeros(s : String) -> String {
  let mut i = 0
  let chars = s.to_array()
  while i < chars.length() && chars[i] == '0' {
    i += 1
  }
  s[i:].to_owned()
}

///|
fn heavy_fallback_rank(prefix : String) -> Int32 {
  match prefix {
    "09" => 4
    "12" => 3
    "03" => 2
    "04" => 1
    _ => 0
  }
}

///|
fn is_skip_dir(name : String) -> Bool {
  name == "_build" ||
  name == ".mooncakes" ||
  name == ".git" ||
  name == "__pycache__" ||
  name.has_prefix(".")
}

///|
async fn is_dir(path : String) -> Bool noraise {
  (@fs.kind(path) catch { _ => @fs.FileKind::Unknown }) ==
  @fs.FileKind::Directory
}

///|
async fn is_file(path : String) -> Bool noraise {
  (@fs.kind(path) catch { _ => @fs.FileKind::Unknown }) == @fs.FileKind::Regular
}

///|
async fn copy_file(src : String, dst : String) -> Unit raise BuildError {
  let data = @fs.read_file(src) catch {
    err => raise BuildError("cannot read \{src}: \{err}")
  }
  @fs.write_file(dst, data, create_mode=@fs.CreateMode::CreateOrTruncate) catch {
    err => raise BuildError("cannot write \{dst}: \{err}")
  }
}

///|
async fn copy_tree(src : String, dst : String) -> Unit raise BuildError {
  @fs.mkdir(dst, permission=0o755, recursive=true, allow_exist=true) catch {
    err => raise BuildError("cannot mkdir \{dst}: \{err}")
  }
  let entries = @fs.readdir(src, include_hidden=true, sort=true) catch {
    err => raise BuildError("cannot readdir \{src}: \{err}")
  }
  for name in entries {
    let s = path_join(src, name)
    let d = path_join(dst, name)
    if is_dir(s) {
      copy_tree(s, d)
    } else if is_file(s) {
      copy_file(s, d)
    }
  }
}

///|
async fn eprintln(msg : String) -> Unit noraise {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
async fn which_tool(name : String) -> String? noraise {
  let env_vars = @env.get_env_vars()
  let path_val = match env_vars.get("PATH") {
    Some(p) => p
    None => ""
  }
  for dir_view in path_val.split(":") {
    let dir = dir_view.to_owned()
    if dir == "" {
      continue
    }
    let cand = path_join(dir, name)
    let ok = @fs.can_execute(cand) catch { _ => false }
    if ok {
      return Some(cand)
    }
  }
  None
}

// ---------------------------------------------------------------------------
// Module & example discovery + metadata
// ---------------------------------------------------------------------------

///|
fn extract_quoted_field(text : String, field : String) -> String? {
  for line in split_lines(text) {
    let trimmed = line.trim().to_owned()
    if !trimmed.has_prefix(field) {
      continue
    }
    let rest = trimmed[field.length():].trim_start().to_owned()
    if !rest.has_prefix("=") {
      continue
    }
    let after_eq = rest[1:].trim_start().to_owned()
    if after_eq.has_prefix("\"") {
      let inner = after_eq[1:].to_owned()
      match inner.find("\"") {
        Some(end_idx) => return Some(inner[:end_idx].to_owned())
        None => ()
      }
    }
  }
  None
}

///|
async fn read_module_info(repo_root : String) -> (String, String) noraise {
  let text = @fs.read_file(path_join(repo_root, "moon.mod")).text() catch {
    _ => ""
  }
  let name = match extract_quoted_field(text, "name") {
    Some(s) => s
    None => "gmlewis/cad"
  }
  let version = match extract_quoted_field(text, "version") {
    Some(s) => s
    None => "0.0.0"
  }
  (name, version)
}

///|
async fn discover_examples(
  repo_root : String,
) -> Array[(String, String)] noraise {
  let examples_dir = path_join(repo_root, "examples")
  let entries = @fs.readdir(examples_dir, sort=true) catch { _ => [] }
  let found : Array[(String, String)] = []
  for name in entries {
    if name == "common" {
      continue
    }
    let dir = path_join(examples_dir, name)
    if !is_dir(dir) {
      continue
    }
    if is_file(path_join(dir, "moon.pkg")) ||
      is_file(path_join(dir, "main.mbt")) {
      found.push((dir, name))
    }
  }
  found.sort_by(fn(a, b) { compare_slug(a.1, b.1) })
  found
}

///|
fn title_case_slug(slug : String) -> String {
  let chars = slug.to_array()
  let mut start = 0
  while start < chars.length() && chars[start] >= '0' && chars[start] <= '9' {
    start += 1
  }
  if start > 0 &&
    start < chars.length() &&
    (chars[start] == '-' || chars[start] == '_') {
    start += 1
  } else {
    start = 0
  }
  let raw = slug[start:]
    .to_owned()
    .replace_all(old="-", new=" ")
    .replace_all(old="_", new=" ")
  let words : Array[String] = []
  for w_view in raw.split(" ") {
    let w = w_view.to_owned()
    if w == "" {
      continue
    }
    let first = w[:1].to_owned().to_upper()
    let rest = if w.length() > 1 { w[1:].to_owned().to_lower() } else { "" }
    words.push(first + rest)
  }
  words.join(" ")
}

///|
async fn extract_example_meta(
  ex_dir : String,
  slug : String,
) -> (String, String) noraise {
  let mut pretty = title_case_slug(slug)
  let mut desc = ""
  let readme = path_join(ex_dir, "README.md")
  if is_file(readme) {
    let text = @fs.read_file(readme).text() catch { _ => "" }
    let lines = split_lines(text).map(fn(ln) { ln.trim().to_owned() })
    for ln in lines {
      if ln.has_prefix("# ") {
        pretty = ln[2:].trim().to_owned()
        break
      }
    }
    let para : Array[String] = []
    for ln in lines {
      if ln == "" {
        if !para.is_empty() {
          break
        }
        continue
      }
      if ln.has_prefix("#") ||
        ln.has_prefix("```") ||
        ln.has_prefix("|") ||
        ln.has_prefix("![") ||
        ln.has_prefix("---") {
        if !para.is_empty() {
          break
        }
        continue
      }
      para.push(ln)
    }
    if !para.is_empty() {
      desc = para.join(" ")
    }
  }
  if desc == "" {
    let entries = @fs.readdir(ex_dir, sort=true) catch { _ => [] }
    for fname in entries {
      if !fname.has_suffix(".mbt") || fname.has_suffix("_test.mbt") {
        continue
      }
      let text = @fs.read_file(path_join(ex_dir, fname)).text() catch {
        _ => ""
      }
      let lines = split_lines(text)
      let limit = if lines.length() < 40 { lines.length() } else { 40 }
      let para : Array[String] = []
      for i in 0..<limit {
        let s = lines[i].trim().to_owned()
        if s.has_prefix("///|") {
          if !para.is_empty() {
            break
          }
          continue
        }
        if s.has_prefix("///") {
          let body = s[3:].trim().to_owned()
          if body == "" {
            if !para.is_empty() {
              break
            }
            continue
          }
          if para.is_empty() &&
            (
              body == slug ||
              body.has_prefix(slug + " ") ||
              body.has_prefix("#")
            ) {
            continue
          }
          para.push(body)
        } else if !para.is_empty() {
          break
        }
      }
      if !para.is_empty() {
        desc = para.join(" ")
        break
      }
    }
  }
  let final_desc = if desc == "" {
    "Interactive CAD build package for \{slug}."
  } else {
    desc
  }
  (pretty, final_desc)
}

// ---------------------------------------------------------------------------
// Hashing & transitive workspace dependency collection
// ---------------------------------------------------------------------------

///|
fn is_ws_byte(b : Byte) -> Bool {
  b == b' ' || b == b'\t' || b == b'\r' || b == b'\n'
}

///|
fn trimmed_line_eq_data(data : Bytes, start : Int32, end : Int32) -> Bool {
  let mut lo = start
  let mut hi = end
  while lo < hi && is_ws_byte(data[lo]) {
    lo += 1
  }
  while hi > lo && is_ws_byte(data[hi - 1]) {
    hi -= 1
  }
  if hi - lo != 5 {
    return false
  }
  data[lo] == b'D' &&
  data[lo + 1] == b'A' &&
  data[lo + 2] == b'T' &&
  data[lo + 3] == b'A' &&
  data[lo + 4] == b';'
}

///|
async fn hash_step_data(path : String) -> String raise BuildError {
  let data = (@fs.read_file(path) catch {
    err => raise BuildError("cannot read \{path}: \{err}")
  }).binary()
  let h_data = Sha256::new()
  let h_all = Sha256::new()
  let mut in_data = false
  let n = data.length()
  let mut line_start = 0
  let mut i = 0
  while i < n {
    if data[i] == b'\n' || i == n - 1 {
      let line_end = i + 1
      if !in_data {
        for k in line_start..<line_end {
          h_all.update_byte(data[k])
        }
        if trimmed_line_eq_data(data, line_start, line_end) {
          in_data = true
          for k in line_start..<line_end {
            h_data.update_byte(data[k])
          }
        }
      } else {
        for k in line_start..<line_end {
          h_data.update_byte(data[k])
        }
      }
      line_start = line_end
    }
    i += 1
  }
  if in_data {
    h_data.finalize_hex()
  } else {
    h_all.finalize_hex()
  }
}

///|
fn extract_all_quoted_strings(text : String) -> Array[String] {
  let out : Array[String] = []
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    if chars[i] == '"' {
      i += 1
      let buf = StringBuilder()
      while i < n && chars[i] != '"' {
        buf.write_char(chars[i])
        i += 1
      }
      if i < n && chars[i] == '"' {
        out.push(buf.to_string())
        i += 1
      }
    } else {
      i += 1
    }
  }
  out
}

///|
fn strip_line_comments(text : String) -> String {
  let out : Array[String] = []
  for line in split_lines(text) {
    match line.find("//") {
      Some(idx) => out.push(line[:idx].to_owned())
      None => out.push(line)
    }
  }
  out.join("\n")
}

///|
async fn parse_moon_work(repo_root : String) -> Map[String, String] noraise {
  let modules : Map[String, String] = Map([])
  let member_dirs : Array[String] = []
  let repo_res = @fs.realpath(repo_root) catch { _ => repo_root }
  let work_file = path_join(repo_res, "moon.work")
  if is_file(work_file) {
    let text = @fs.read_file(work_file).text() catch { _ => "" }
    match text.find("members") {
      Some(m_idx) => {
        let rest = text[m_idx:].to_owned()
        match rest.find("[") {
          Some(l_idx) => {
            let after_l = rest[l_idx + 1:].to_owned()
            match after_l.find("]") {
              Some(r_idx) => {
                let inner = after_l[:r_idx].to_owned()
                for rel in extract_all_quoted_strings(inner) {
                  let joined = if is_abs_path(rel) {
                    rel
                  } else {
                    path_join(repo_res, rel)
                  }
                  let resolved = @fs.realpath(joined) catch { _ => "" }
                  if resolved != "" && is_dir(resolved) {
                    member_dirs.push(resolved)
                  }
                }
              }
              None => ()
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  if !member_dirs.contains(repo_res) {
    member_dirs.insert(0, repo_res)
  }
  for d in member_dirs {
    let mod_file = path_join(d, "moon.mod")
    if !is_file(mod_file) {
      continue
    }
    let mod_text = @fs.read_file(mod_file).text() catch { _ => "" }
    match extract_quoted_field(mod_text, "name") {
      Some(name) => modules[name] = d
      None => ()
    }
  }
  modules
}

///|
async fn parse_moon_pkg_imports(pkg_path : String) -> Array[String] noraise {
  if !is_file(pkg_path) {
    return []
  }
  let text = @fs.read_file(pkg_path).text() catch { _ => "" }
  let imports : Array[String] = []
  let mut cursor = 0
  let n = text.length()
  while cursor < n {
    let slice = text[cursor:].to_owned()
    match slice.find("import") {
      None => break
      Some(rel) => {
        let after_imp = cursor + rel + 6
        let rest = text[after_imp:].to_owned()
        let trimmed_rest = rest.trim_start().to_owned()
        if !trimmed_rest.has_prefix("{") {
          cursor = after_imp
          continue
        }
        let open_pos = after_imp + (rest.length() - trimmed_rest.length())
        let after_open = text[open_pos + 1:].to_owned()
        match after_open.find("}") {
          None => break
          Some(close_rel) => {
            let body = after_open[:close_rel].to_owned()
            let after_close = open_pos + 1 + close_rel + 1
            let tail = text[after_close:].trim_start().to_owned()
            let mut skip_block = false
            if tail.has_prefix("for") {
              let after_for = tail[3:].trim_start().to_owned()
              if after_for.has_prefix("\"test\"") ||
                after_for.has_prefix("\"wbtest\"") {
                skip_block = true
              }
            }
            if !skip_block {
              let clean_body = strip_line_comments(body)
              for pkg in extract_all_quoted_strings(clean_body) {
                imports.push(pkg)
              }
            }
            cursor = after_close
          }
        }
      }
    }
  }
  imports
}

///|
fn is_pkg_source_file(name : String) -> Bool {
  if name.has_prefix(".") || name == ".DS_Store" {
    return false
  }
  if name.has_suffix("_test.mbt") || name.has_suffix("_wbtest.mbt") {
    return false
  }
  if name.has_suffix(".md") || name == "pkg.generated.mbti" {
    return false
  }
  if name == "moon.pkg" || name == "moon.pkg.json" {
    return true
  }
  name.has_suffix(".mbt") ||
  name.has_suffix(".c") ||
  name.has_suffix(".h") ||
  name.has_suffix(".json") ||
  name.has_suffix(".py")
}

///|
async fn collect_tree_source_files(root_dir : String) -> Array[String] noraise {
  let out : Array[String] = []
  if !is_dir(root_dir) {
    return out
  }
  let queue : Array[String] = [root_dir]
  while !queue.is_empty() {
    let dir = queue.remove(0)
    let entries = @fs.readdir(dir, sort=true) catch { _ => [] }
    for name in entries {
      let full = path_join(dir, name)
      if is_dir(full) {
        if !is_skip_dir(name) {
          queue.push(full)
        }
      } else if is_file(full) && is_pkg_source_file(name) {
        let res = @fs.realpath(full) catch { _ => full }
        out.push(res)
      }
    }
  }
  out
}

///|
fn is_subpath(child : String, parent : String) -> Bool {
  child == parent || child.has_prefix(parent + "/")
}

///|
fn find_owning_member(
  pkg_dir : String,
  workspace_modules : Map[String, String],
) -> String? {
  let mut best : String? = None
  let mut best_len = -1
  for _, mod_dir in workspace_modules {
    if is_subpath(pkg_dir, mod_dir) && mod_dir.length() > best_len {
      best = Some(mod_dir)
      best_len = mod_dir.length()
    }
  }
  best
}

///|
async fn resolve_import_to_dir(
  imp : String,
  workspace_modules : Map[String, String],
) -> String? noraise {
  let mut best_mod : String? = None
  for mod_name, _ in workspace_modules {
    if imp == mod_name || imp.has_prefix(mod_name + "/") {
      match best_mod {
        None => best_mod = Some(mod_name)
        Some(prev) =>
          if mod_name.length() > prev.length() {
            best_mod = Some(mod_name)
          }
      }
    }
  }
  match best_mod {
    None => None
    Some(mod_name) =>
      match workspace_modules.get(mod_name) {
        None => None
        Some(mod_dir) => {
          let mut sub = imp[mod_name.length():].to_owned()
          while sub.has_prefix("/") {
            sub = sub[1:].to_owned()
          }
          let target = if sub == "" { mod_dir } else { path_join(mod_dir, sub) }
          let res = @fs.realpath(target) catch { _ => target }
          if is_dir(res) {
            Some(res)
          } else {
            None
          }
        }
      }
  }
}

///|
async fn collect_example_source_files(
  repo_root : String,
  ex_dir : String,
) -> Array[String] noraise {
  let repo_res = @fs.realpath(repo_root) catch { _ => repo_root }
  let ex_res = @fs.realpath(ex_dir) catch { _ => ex_dir }
  let workspace_modules = parse_moon_work(repo_res)
  let queue : Array[String] = [ex_res]
  let cmd_dir = path_join(ex_res, "cmd")
  if is_file(path_join(cmd_dir, "moon.pkg")) {
    let cmd_res = @fs.realpath(cmd_dir) catch { _ => cmd_dir }
    queue.push(cmd_res)
  }
  let visited : Map[String, Bool] = Map([])
  let collected : Map[String, Bool] = Map([])
  let touched_members : Map[String, Bool] = Map([])
  while !queue.is_empty() {
    let pkg_dir = queue.remove(0)
    if visited.contains(pkg_dir) || !is_dir(pkg_dir) {
      continue
    }
    visited[pkg_dir] = true
    match find_owning_member(pkg_dir, workspace_modules) {
      Some(owner) => touched_members[owner] = true
      None => ()
    }
    let entries = @fs.readdir(pkg_dir, sort=true) catch { _ => [] }
    for name in entries {
      let child = path_join(pkg_dir, name)
      if is_file(child) && is_pkg_source_file(name) {
        let res = @fs.realpath(child) catch { _ => child }
        collected[res] = true
      }
    }
    let pkg_file = path_join(pkg_dir, "moon.pkg")
    for imp in parse_moon_pkg_imports(pkg_file) {
      match resolve_import_to_dir(imp, workspace_modules) {
        Some(target) => if !visited.contains(target) { queue.push(target) }
        None => ()
      }
    }
  }
  for member_dir, _ in touched_members {
    let mod_file = path_join(member_dir, "moon.mod")
    if is_file(mod_file) {
      let res = @fs.realpath(mod_file) catch { _ => mod_file }
      collected[res] = true
    }
  }
  let pipeline_scripts = [
    path_join(repo_res, "build-part.sh"),
    path_join(path_join(repo_res, "examples"), "run-example.sh"),
    path_join(path_join(repo_res, "scripts"), "step_to_glb.py"),
  ]
  for sp in pipeline_scripts {
    if is_file(sp) {
      let res = @fs.realpath(sp) catch { _ => sp }
      collected[res] = true
    }
  }
  // The helpers that assemble the site are MoonBit packages; their whole tree
  // is a hash input, so an edit to any of them rebuilds the pages.
  for pkg in ["explode-plan", "check-explode", "render-views"] {
    for
      p in collect_tree_source_files(
        path_join(path_join(repo_res, "scripts"), pkg),
      ) {
      collected[p] = true
    }
  }
  let out : Array[String] = []
  for p, _ in collected {
    out.push(p)
  }
  out.sort()
  out
}

///|
async fn get_tool_versions() -> Map[String, String] noraise {
  let mut solidcraft_ver = "missing"
  let sc_res : (Int32, String, String)? = try {
    let (code, stdout_data, stderr_data) = @process.collect_output(
      "solidcraft-cli",
      ["--version"],
    )
    let out_s = stdout_data.text() catch { _ => "" }
    let err_s = stderr_data.text() catch { _ => "" }
    Some((code, out_s, err_s))
  } catch {
    _ => None
  }
  match sc_res {
    Some((0, out_s, err_s)) => {
      let trimmed = if out_s.trim() != "" {
        out_s.trim().to_owned()
      } else {
        err_s.trim().to_owned()
      }
      solidcraft_ver = if trimmed == "" { "present" } else { trimmed }
    }
    _ => ()
  }
  let occt_path = match which_tool("occt-draw") {
    Some(p) => p
    None =>
      match which_tool("DRAWEXE") {
        Some(p) => p
        None => "missing"
      }
  }
  { "solidcraft-cli": solidcraft_ver, "occt": occt_path }
}

///|
fn rel_label(repo_root : String, path : String) -> String {
  let prefix = if repo_root.has_suffix("/") {
    repo_root
  } else {
    repo_root + "/"
  }
  if path.has_prefix(prefix) {
    path[prefix.length():].to_owned()
  } else {
    path
  }
}

///|
async fn hash_file_into(
  h : Sha256,
  label : String,
  path : String,
) -> Unit raise BuildError {
  h.update_str(label)
  h.update_byte(b'\x00')
  let data = (@fs.read_file(path) catch {
    err => raise BuildError("cannot read \{path}: \{err}")
  }).binary()
  h.update_bytes(data)
  h.update_byte(b'\x00')
}

///|
fn hash_tool_versions(h : Sha256, tool_versions : Map[String, String]) -> Unit {
  let keys : Array[String] = []
  for k, _ in tool_versions {
    keys.push(k)
  }
  keys.sort()
  for k in keys {
    let v = match tool_versions.get(k) {
      Some(s) => s
      None => ""
    }
    h.update_str("tool:\{k}=\{v}")
    h.update_byte(b'\x00')
  }
}

///|
async fn compute_source_hash(
  repo_root : String,
  ex_dir : String,
  tool_versions : Map[String, String],
) -> String raise BuildError {
  let repo_res = @fs.realpath(repo_root) catch { _ => repo_root }
  let h = Sha256::new()
  let files = collect_example_source_files(repo_res, ex_dir)
  for p in files {
    hash_file_into(h, rel_label(repo_res, p), p)
  }
  hash_tool_versions(h, tool_versions)
  h.finalize_hex()
}

///|
async fn compute_geometry_hash(
  repo_root : String,
  build_dir : String,
  tool_versions : Map[String, String],
) -> String raise BuildError {
  let repo_res = @fs.realpath(repo_root) catch { _ => repo_root }
  let h = Sha256::new()
  let assembly_step = path_join(build_dir, "assembly.step")
  let asm_hash = if is_file(assembly_step) {
    hash_step_data(assembly_step)
  } else {
    "missing"
  }
  h.update_str("assembly.step:\{asm_hash}")
  h.update_byte(b'\x00')
  let exploded_step = path_join(build_dir, "exploded.step")
  let exp_hash = if is_file(exploded_step) {
    hash_step_data(exploded_step)
  } else {
    "none"
  }
  h.update_str("exploded.step:\{exp_hash}")
  h.update_byte(b'\x00')
  let offsets_json = path_join(build_dir, "explode-offsets.json")
  if is_file(offsets_json) {
    hash_file_into(h, "explode-offsets.json", offsets_json)
  } else {
    h.update_str("explode-offsets.json:none")
    h.update_byte(b'\x00')
  }
  let post_set : Map[String, Bool] = Map([])
  for rel in ["scripts/step_to_glb.py"] {
    let p = path_join(repo_res, rel)
    if is_file(p) {
      let res = @fs.realpath(p) catch { _ => p }
      post_set[res] = true
    }
  }
  for pkg in ["explode-plan", "check-explode", "render-views"] {
    for
      p in collect_tree_source_files(
        path_join(path_join(repo_res, "scripts"), pkg),
      ) {
      post_set[p] = true
    }
  }
  let post_files : Array[String] = []
  for p, _ in post_set {
    post_files.push(p)
  }
  post_files.sort()
  for p in post_files {
    hash_file_into(h, rel_label(repo_res, p), p)
  }
  hash_tool_versions(h, tool_versions)
  h.finalize_hex()
}

///|
async fn compute_template_hash(
  repo_root : String,
  ex_dir : String,
  repo_url : String,
) -> String raise BuildError {
  let h = Sha256::new()
  let candidates = [
    ("example/README.md", path_join(ex_dir, "README.md")),
    (
      "scripts/md-view.css",
      path_join(path_join(repo_root, "scripts"), "md-view.css"),
    ),
    (
      "scripts/viewer.js",
      path_join(path_join(repo_root, "scripts"), "viewer.js"),
    ),
    (
      "scripts/build-gh-pages/main.mbt",
      path_join(
        path_join(path_join(repo_root, "scripts"), "build-gh-pages"),
        "main.mbt",
      ),
    ),
  ]
  for pair in candidates {
    let (label, p) = pair
    if is_file(p) {
      hash_file_into(h, label, p)
    } else {
      h.update_str("\{label}:none")
      h.update_byte(b'\x00')
    }
  }
  h.update_str("repo_url:\{repo_url}")
  h.update_byte(b'\x00')
  h.finalize_hex()
}

// ---------------------------------------------------------------------------
// Manifest load / save
// ---------------------------------------------------------------------------

///|
async fn load_manifest(
  cache_dir : String?,
) -> Map[String, Map[String, String]] noraise {
  let dir = match cache_dir {
    Some(d) => d
    None => return Map([])
  }
  let mpath = path_join(dir, "manifest.json")
  if !is_file(mpath) {
    return Map([])
  }
  let text = @fs.read_file(mpath).text() catch { _ => return Map([]) }
  let data = @json.parse(text) catch { _ => return Map([]) }
  match data {
    Object(root_obj) => {
      match root_obj.get("schema") {
        Some(Number(n, ..)) =>
          if n.to_int() != manifest_schema {
            return Map([])
          }
        _ => return Map([])
      }
      match root_obj.get("examples") {
        Some(Object(ex_obj)) => {
          let out : Map[String, Map[String, String]] = Map([])
          for slug, entry in ex_obj {
            match entry {
              Object(fields) => {
                let m : Map[String, String] = Map([])
                for k, v in fields {
                  match v {
                    String(s) => m[k] = s
                    _ => ()
                  }
                }
                out[slug] = m
              }
              _ => ()
            }
          }
          out
        }
        _ => Map([])
      }
    }
    _ => Map([])
  }
}

///|
async fn save_manifest(
  site_dir : String,
  entries : Map[String, Map[String, String]],
) -> Unit raise BuildError {
  let keys : Array[String] = []
  for k, _ in entries {
    keys.push(k)
  }
  keys.sort_by(fn(a, b) { compare_slug(a, b) })
  let ex_map : Map[String, Json] = Map([])
  for k in keys {
    match entries.get(k) {
      Some(m) => {
        let fkeys : Array[String] = []
        for fk, _ in m {
          fkeys.push(fk)
        }
        fkeys.sort()
        let obj : Map[String, Json] = Map([])
        for fk in fkeys {
          match m.get(fk) {
            Some(v) => obj[fk] = Json::string(v)
            None => ()
          }
        }
        ex_map[k] = Json::object(obj)
      }
      None => ()
    }
  }
  let payload = Json::object({
    "examples": Json::object(ex_map),
    "schema": Json::number(manifest_schema.to_double()),
  })
  let out_path = path_join(site_dir, "manifest.json")
  @fs.write_file(
    out_path,
    payload.stringify(indent=2) + "\n",
    create_mode=@fs.CreateMode::CreateOrTruncate,
  ) catch {
    err => raise BuildError("cannot write \{out_path}: \{err}")
  }
}

// ---------------------------------------------------------------------------
// Command runner & page rendering
// ---------------------------------------------------------------------------

///|
async fn default_runner(
  cmd : String,
  args : Array[String],
  cwd : String,
) -> Int32 raise BuildError {
  @process.run(cmd, args, cwd~) catch {
    err => raise BuildError("failed to run \{cmd}: \{err}")
  }
}

///|
async fn run_checked(
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
  cmd : String,
  args : Array[String],
  cwd : String,
) -> Unit raise BuildError {
  let code = runner(cmd, args, cwd)
  if code != 0 {
    let full = cmd + " " + args.join(" ")
    raise BuildError("command exited with status \{code}: \{full}")
  }
}

///|
async fn precompile_moonbit(
  repo_root : String,
  example_dirs : Array[(String, String)],
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
) -> Unit raise BuildError {
  let targets : Array[String] = []
  for pair in example_dirs {
    let (ex_dir, slug) = pair
    let target = if is_dir(path_join(ex_dir, "cmd")) {
      "examples/\{slug}/cmd"
    } else {
      "examples/\{slug}"
    }
    targets.push(target)
  }
  let explode_plan_main = path_join(
    path_join(path_join(repo_root, "scripts"), "explode-plan"),
    "main.mbt",
  )
  if is_file(explode_plan_main) {
    targets.push("scripts/explode-plan")
  }
  let label = if targets.is_empty() {
    "all"
  } else {
    targets.length().to_string()
  }
  println("==> Pre-compiling MoonBit targets (\{label}) ...")
  let args : Array[String] = ["build", "--release", ..targets]
  run_checked(runner, "moon", args, repo_root)
}

///|
async fn build_example_package(
  repo_root : String,
  slug : String,
  reuse_build : Bool,
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
) -> String raise BuildError {
  let prefix = example_prefix(slug)
  let build_dir = path_join(path_join(repo_root, "build"), prefix)
  if reuse_build &&
    is_file(path_join(build_dir, "START-HERE.md")) &&
    is_file(path_join(build_dir, "assembly.glb")) {
    println("==> Reusing existing build package: build/\{prefix}/")
    return build_dir
  }
  println("==> Building \{slug} via ./build-part.sh \{prefix} --no-html ...")
  run_checked(runner, "./build-part.sh", [prefix, "--no-html"], repo_root)
  build_dir
}

///|
async fn make_card_from_site(
  ex_dir : String,
  slug : String,
  site_ex_dir : String,
) -> Card noraise {
  let (title, desc) = extract_example_meta(ex_dir, slug)
  let mut thumb_rel = ""
  let views_dst = path_join(site_ex_dir, "views")
  if is_file(path_join(site_ex_dir, "motion-demo.gif")) {
    thumb_rel = "examples/\{slug}/motion-demo.gif"
  } else if is_file(path_join(views_dst, "isometric.png")) {
    thumb_rel = "examples/\{slug}/views/isometric.png"
  } else if is_file(path_join(views_dst, "iso.png")) {
    thumb_rel = "examples/\{slug}/views/iso.png"
  } else if is_dir(views_dst) {
    let entries = @fs.readdir(views_dst, sort=true) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".png") {
        thumb_rel = "examples/\{slug}/views/\{name}"
        break
      }
    }
  }
  { slug, title, desc, href: "examples/\{slug}/", thumb: thumb_rel, }
}

///|
async fn maybe_generate_motion_gif(
  repo_root : String,
  slug : String,
  build_dir : String,
  site_ex_dir : String,
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
) -> Unit noraise {
  let out_gif = path_join(site_ex_dir, "motion-demo.gif")
  if is_file(out_gif) {
    return
  }

  //
  let motions_path = if is_file(path_join(build_dir, "motions.json")) {
    path_join(build_dir, "motions.json")
  } else if is_file(path_join(site_ex_dir, "motions.json")) {
    path_join(site_ex_dir, "motions.json")
  } else {
    return
  }

  //
  let run_sh = path_join(
    path_join(path_join(repo_root, "tools"), "motion-gif"),
    "run.sh",
  )
  if !is_file(run_sh) {
    return
  }

  //
  let build_gltf = path_join(build_dir, "assembly.gltf")
  let site_gltf = path_join(site_ex_dir, "assembly.gltf")
  let build_glb = path_join(build_dir, "assembly.glb")
  let site_glb = path_join(site_ex_dir, "assembly.glb")
  let mut source_gltf = ""
  let mut temp_glb = ""
  if is_file(build_gltf) {
    source_gltf = build_gltf
  } else if is_file(site_gltf) {
    source_gltf = site_gltf
  } else {
    let glb_src = if is_file(build_glb) {
      build_glb
    } else if is_file(site_glb) {
      site_glb
    } else {
      ""
    }
    if glb_src == "" {
      return
    }
    let tmp_path = "/tmp/motion-gif-raw-\{slug}.glb"
    let dec_code = runner(
      "npx",
      ["--yes", "@gltf-transform/cli", "copy", glb_src, tmp_path],
      repo_root,
    ) catch {
      BuildError(msg) => {
        eprintln(
          "warning: motion-gif GLB decompress failed for \{slug}: \{msg}",
        )
        -1
      }
    }
    if dec_code != 0 || !is_file(tmp_path) {
      eprintln(
        "warning: motion-gif could not decompress \{glb_src} for \{slug}; skipping motion-demo.gif",
      )
      @fs.remove(tmp_path) catch {
        _ => ()
      }
      return
    }
    source_gltf = tmp_path
    temp_glb = tmp_path
  }

  //
  let args : Array[String] = [
    "--gltf", source_gltf, "--motions", motions_path, "--out", out_gif,
  ]
  let explode_path = if is_file(path_join(build_dir, "explode.json")) {
    path_join(build_dir, "explode.json")
  } else if is_file(path_join(site_ex_dir, "explode.json")) {
    path_join(site_ex_dir, "explode.json")
  } else {
    ""
  }
  if explode_path != "" {
    args.push("--explode")
    args.push(explode_path)
  }

  //
  println("==> Rendering motion-demo.gif for \{slug} ...")
  let code = runner(run_sh, args, repo_root) catch {
    BuildError(msg) => {
      eprintln("warning: motion-gif failed for \{slug}: \{msg}")
      -1
    }
  }
  if code != 0 {
    eprintln(
      "warning: motion-gif exited with status \{code} for \{slug}; continuing without motion-demo.gif",
    )
  }

  //
  if temp_glb != "" {
    @fs.remove(temp_glb) catch {
      _ => ()
    }
  }
}

///|
fn strip_embedded_assembly_scripts(html_text : String) -> String {
  let mut cur = html_text
  for
    marker in [
      "<script id=\"embedded-assembly-glb\"", "<script id=\"embedded-assembly-gltf\"",
    ] {
    while true {
      match cur.find(marker) {
        None => break
        Some(start) => {
          let rest = cur[start:].to_owned()
          match rest.find("</script>") {
            None => break
            Some(rel_end) => {
              let mut after = start + rel_end + 9
              let chars = cur.to_array()
              while after < chars.length() &&
                    (
                      chars[after] == ' ' ||
                      chars[after] == '\t' ||
                      chars[after] == '\r' ||
                      chars[after] == '\n'
                    ) {
                after += 1
              }
              cur = cur[:start].to_owned() + cur[after:].to_owned()
            }
          }
        }
      }
    }
  }
  cur
}

///|
async fn render_example_page(
  repo_root : String,
  ex_dir : String,
  slug : String,
  build_dir : String,
  site_ex_dir : String,
  repo_url : String,
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
) -> Card raise BuildError {
  @fs.mkdir(site_ex_dir, permission=0o755, recursive=true, allow_exist=true) catch {
    err => raise BuildError("cannot mkdir \{site_ex_dir}: \{err}")
  }
  let start_md = path_join(build_dir, "START-HERE.md")
  let out_html = path_join(site_ex_dir, "index.html")
  let css_path = path_join(path_join(repo_root, "scripts"), "md-view.css")
  let (title, desc) = extract_example_meta(ex_dir, slug)
  run_checked(
    runner,
    "pandoc",
    [
      start_md,
      "-o",
      out_html,
      "--standalone",
      "--css",
      css_path,
      "--embed-resources",
      "--resource-path",
      build_dir,
      "--metadata",
      "title=\{slug} — \{title}",
      "--metadata",
      "lang=en",
    ],
    repo_root,
  )
  let has_glb = is_file(path_join(build_dir, "assembly.glb"))
  let asset_names = if has_glb {
    ["assembly.glb", "explode.json", "motions.json", "motion-demo.gif"]
  } else {
    ["assembly.gltf", "explode.json", "motions.json", "motion-demo.gif"]
  }
  for fname in asset_names {
    let src = path_join(build_dir, fname)
    if is_file(src) {
      copy_file(src, path_join(site_ex_dir, fname))
    }
  }
  maybe_generate_motion_gif(repo_root, slug, build_dir, site_ex_dir, runner)
  if has_glb {
    let stale_gltf = path_join(site_ex_dir, "assembly.gltf")
    if is_file(stale_gltf) {
      @fs.remove(stale_gltf) catch {
        _ => ()
      }
    }
  }
  let vjs = path_join(path_join(repo_root, "scripts"), "viewer.js")
  if is_file(vjs) {
    copy_file(vjs, path_join(site_ex_dir, "viewer.js"))
  } else if is_file(path_join(build_dir, "viewer.js")) {
    copy_file(
      path_join(build_dir, "viewer.js"),
      path_join(site_ex_dir, "viewer.js"),
    )
  }
  let views_src = path_join(build_dir, "views")
  let views_dst = path_join(site_ex_dir, "views")
  let mut thumb_rel = ""
  if is_dir(views_src) {
    @fs.mkdir(views_dst, permission=0o755, recursive=true, allow_exist=true) catch {
      err => raise BuildError("cannot mkdir \{views_dst}: \{err}")
    }
    let entries = @fs.readdir(views_src, sort=true) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".png") {
        copy_file(path_join(views_src, name), path_join(views_dst, name))
      }
    }
    if is_file(path_join(views_dst, "isometric.png")) {
      thumb_rel = "examples/\{slug}/views/isometric.png"
    } else if is_file(path_join(views_dst, "iso.png")) {
      thumb_rel = "examples/\{slug}/views/iso.png"
    } else {
      let dst_entries = @fs.readdir(views_dst, sort=true) catch { _ => [] }
      for name in dst_entries {
        if name.has_suffix(".png") {
          thumb_rel = "examples/\{slug}/views/\{name}"
          break
        }
      }
    }
  }
  if is_file(path_join(site_ex_dir, "motion-demo.gif")) {
    thumb_rel = "examples/\{slug}/motion-demo.gif"
  }
  let mut page_html = @fs.read_file(out_html).text() catch {
    err => raise BuildError("cannot read \{out_html}: \{err}")
  }
  let back_script =
    #|<script>
    #|  (() => {
    #|    const a = document.getElementById("back-to-catalog");
    #|    if (!a) return;
    #|    const normUrl = (u) => {
    #|      const p = new URL(u, location.href);
    #|      const path = p.pathname.endsWith("/index.html") ? p.pathname.slice(0, -10) : p.pathname;
    #|      return p.origin + path;
    #|    };
    #|    a.addEventListener("click", (ev) => {
    #|      if (ev.metaKey || ev.ctrlKey || ev.shiftKey || ev.altKey || ev.button !== 0) return;
    #|      try {
    #|        const target = normUrl(a.getAttribute("href"));
    #|        if (history.length > 1 && document.referrer && normUrl(document.referrer) === target) {
    #|          ev.preventDefault();
    #|          history.back();
    #|        }
    #|      } catch (_) {}
    #|    });
    #|  })();
    #|</script>
    #|
  let nav = breadcrumb_css +
    "<nav class=\"gh-pages-nav\"><a id=\"back-to-catalog\" href=\"../../\">← All Examples</a>" +
    "<a href=\"\{html_escape(repo_url)}/tree/master/examples/\{html_escape(slug)}\" target=\"_blank\" rel=\"noopener\">View Source on GitHub ↗</a></nav>\n" +
    back_script
  match page_html.find("<body>") {
    Some(idx) =>
      page_html = page_html[:idx + 6].to_owned() +
        "\n" +
        nav +
        page_html[idx + 6:].to_owned()
    None => ()
  }
  page_html = strip_embedded_assembly_scripts(page_html)
  @fs.write_file(
    out_html,
    page_html,
    create_mode=@fs.CreateMode::CreateOrTruncate,
  ) catch {
    err => raise BuildError("cannot write \{out_html}: \{err}")
  }
  { slug, title, desc, href: "examples/\{slug}/", thumb: thumb_rel, }
}

///|
async fn write_catalog_index(
  site_dir : String,
  module_name : String,
  version : String,
  repo_url : String,
  cards : Array[Card],
) -> Unit raise BuildError {
  cards.sort_by(fn(a, b) { compare_slug(a.slug, b.slug) })
  let card_buf = StringBuilder()
  for c in cards {
    let thumb = if c.thumb != "" {
      "<img src=\"\{html_escape(c.thumb)}\" alt=\"\{html_escape(c.title)}\" loading=\"lazy\">"
    } else {
      "<span class=\"thumb-placeholder\">Interactive 3D Assembly</span>"
    }
    let badge = if c.thumb.has_suffix("/motion-demo.gif") {
      "<span class=\"motion-badge\">3D Motion</span>"
    } else {
      ""
    }
    let search_raw = "\{c.slug} \{c.title} \{c.desc}".to_lower()
    card_buf.write_string(
      "<a class=\"card\" href=\"\{html_escape(c.href)}\" data-search=\"\{html_escape(search_raw)}\">\n" +
      "  <div class=\"thumb-wrap\">\{thumb}\{badge}</div>\n" +
      "  <div class=\"card-body\">\n" +
      "    <div class=\"card-tag\">examples/\{html_escape(c.slug)}</div>\n" +
      "    <h2 class=\"card-title\">\{html_escape(c.title)}</h2>\n" +
      "    <p class=\"card-desc\">\{html_escape(c.desc)}</p>\n" +
      "  </div>\n" +
      "</a>",
    )
  }
  let esc_mod = html_escape(module_name)
  let esc_ver = html_escape(version)
  let esc_url = html_escape(repo_url)
  let count_s = cards.length().to_string()
  let doc = "<!DOCTYPE html>\n" +
    "<html lang=\"en\">\n" +
    "<head>\n" +
    "  <meta charset=\"utf-8\">\n" +
    "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n" +
    "  <title>\{esc_mod} — Interactive CAD Catalog</title>\n" +
    "  <style>\{catalog_css}</style>\n" +
    "</head>\n" +
    "<body>\n" +
    "  <header class=\"hero\">\n" +
    "    <div class=\"hero-top\">\n" +
    "      <h1>\{esc_mod}</h1>\n" +
    "      <div class=\"hero-links\">\n" +
    "        <span class=\"pill\">v\{esc_ver}</span>\n" +
    "        <a class=\"pill\" href=\"\{esc_url}\" target=\"_blank\" rel=\"noopener\">GitHub Repo ↗</a>\n" +
    "      </div>\n" +
    "    </div>\n" +
    "    <p class=\"subtitle\">\n" +
    "      Interactive 3D assembly catalog generated from MoonBit CAD source code.\n" +
    "      Click any build below for its interactive exploding 3D viewer, bill of materials,\n" +
    "      3D-printing guide, and step-by-step assembly procedure.\n" +
    "    </p>\n" +
    "    <input type=\"search\" id=\"filter\" class=\"search-bar\" placeholder=\"Filter \{count_s} examples…\" aria-label=\"Filter examples\">\n" +
    "  </header>\n" +
    "  <main>\n" +
    "    <div class=\"grid\" id=\"catalog-grid\">\n" +
    "      \{card_buf.to_string()}\n" +
    "    </div>\n" +
    "  </main>\n" +
    "  <footer>\n" +
    "    <span>Generated locally by <code>./publish-gh-pages.sh</code> (\{count_s} examples)</span>\n" +
    "    <a href=\"\{esc_url}\" target=\"_blank\" rel=\"noopener\">\{esc_url}</a>\n" +
    "  </footer>\n" +
    "  <script>\n" +
    "    try { if (\"scrollRestoration\" in history) history.scrollRestoration = \"manual\"; } catch (_) {}\n" +
    "    const input = document.getElementById(\"filter\");\n" +
    "    const grid = document.getElementById(\"catalog-grid\");\n" +
    "    const cards = Array.from(document.querySelectorAll(\"#catalog-grid .card\"));\n" +
    "    const SCROLL_KEY = \"moonbit-cad-catalog-scroll\";\n" +
    "    const FILTER_KEY = \"moonbit-cad-catalog-filter\";\n" +
    "    let restored = false;\n" +
    "    let scrollTimer = null;\n" +
    "    function applyFilter() {\n" +
    "      const q = input.value.trim().toLowerCase();\n" +
    "      for (const c of cards) {\n" +
    "        const hay = c.getAttribute(\"data-search\") || \"\";\n" +
    "        c.style.display = !q || hay.includes(q) ? \"\" : \"none\";\n" +
    "      }\n" +
    "    }\n" +
    "    function saveState() {\n" +
    "      try {\n" +
    "        sessionStorage.setItem(SCROLL_KEY, String(window.scrollY || 0));\n" +
    "        sessionStorage.setItem(FILTER_KEY, input.value || \"\");\n" +
    "      } catch (_) {}\n" +
    "    }\n" +
    "    function restoreState() {\n" +
    "      restored = false;\n" +
    "      try {\n" +
    "        const savedFilter = sessionStorage.getItem(FILTER_KEY);\n" +
    "        if (savedFilter !== null && input.value !== savedFilter) {\n" +
    "          input.value = savedFilter;\n" +
    "          applyFilter();\n" +
    "        }\n" +
    "        const savedY = sessionStorage.getItem(SCROLL_KEY);\n" +
    "        if (savedY !== null) {\n" +
    "          const y = Number(savedY);\n" +
    "          if (!Number.isNaN(y) && y > 0) {\n" +
    "            window.scrollTo(0, y);\n" +
    "            requestAnimationFrame(() => {\n" +
    "              window.scrollTo(0, y);\n" +
    "              requestAnimationFrame(() => {\n" +
    "                window.scrollTo(0, y);\n" +
    "                restored = true;\n" +
    "              });\n" +
    "            });\n" +
    "            return;\n" +
    "          }\n" +
    "        }\n" +
    "      } catch (_) {}\n" +
    "      restored = true;\n" +
    "    }\n" +
    "    input.addEventListener(\"input\", () => {\n" +
    "      applyFilter();\n" +
    "      saveState();\n" +
    "    });\n" +
    "    window.addEventListener(\"scroll\", () => {\n" +
    "      if (!restored) return;\n" +
    "      if (scrollTimer) clearTimeout(scrollTimer);\n" +
    "      scrollTimer = setTimeout(saveState, 100);\n" +
    "    }, { passive: true });\n" +
    "    if (grid) {\n" +
    "      grid.addEventListener(\"click\", (ev) => {\n" +
    "        if (ev.target && ev.target.closest && ev.target.closest(\"a.card\")) {\n" +
    "          saveState();\n" +
    "        }\n" +
    "      });\n" +
    "    }\n" +
    "    window.addEventListener(\"pagehide\", () => {\n" +
    "      if (restored) saveState();\n" +
    "    });\n" +
    "    window.addEventListener(\"pageshow\", restoreState);\n" +
    "    restoreState();\n" +
    "  </script>\n" +
    "</body>\n" +
    "</html>\n"
  let index_path = path_join(site_dir, "index.html")
  @fs.write_file(index_path, doc, create_mode=@fs.CreateMode::CreateOrTruncate) catch {
    err => raise BuildError("cannot write \{index_path}: \{err}")
  }
  let nojekyll = path_join(site_dir, ".nojekyll")
  @fs.write_file(nojekyll, "", create_mode=@fs.CreateMode::CreateOrTruncate) catch {
    err => raise BuildError("cannot write \{nojekyll}: \{err}")
  }
}

///|
async fn copy_cached_geometry_to_build(
  cached_ex_dir : String,
  build_dir : String,
) -> Unit raise BuildError {
  @fs.mkdir(build_dir, permission=0o755, recursive=true, allow_exist=true) catch {
    err => raise BuildError("cannot mkdir \{build_dir}: \{err}")
  }
  let has_glb = is_file(path_join(cached_ex_dir, "assembly.glb"))
  let asset_names = if has_glb {
    ["assembly.glb", "explode.json", "motions.json", "motion-demo.gif"]
  } else {
    ["assembly.gltf", "explode.json", "motions.json", "motion-demo.gif"]
  }
  for fname in asset_names {
    let src = path_join(cached_ex_dir, fname)
    if is_file(src) {
      copy_file(src, path_join(build_dir, fname))
    }
  }
  let views_src = path_join(cached_ex_dir, "views")
  if is_dir(views_src) {
    let views_dst = path_join(build_dir, "views")
    @fs.mkdir(views_dst, permission=0o755, recursive=true, allow_exist=true) catch {
      err => raise BuildError("cannot mkdir \{views_dst}: \{err}")
    }
    let entries = @fs.readdir(views_src, sort=true) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".png") {
        copy_file(path_join(views_src, name), path_join(views_dst, name))
      }
    }
  }
}

///|
async fn process_example_worker(
  repo_root : String,
  work : PendingWork,
  site_dir : String,
  cache_dir : String?,
  tool_versions : Map[String, String],
  repo_url : String,
  reuse_build : Bool,
  no_cache : Bool,
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
) -> WorkerResult raise BuildError {
  let slug = work.slug
  let prefix = example_prefix(slug)
  let build_dir = path_join(path_join(repo_root, "build"), prefix)
  let site_ex_dir = path_join(path_join(site_dir, "examples"), slug)
  if reuse_build {
    let _ = build_example_package(repo_root, slug, true, runner)
    let geometry_hash = compute_geometry_hash(
      repo_root, build_dir, tool_versions,
    )
    let card = render_example_page(
      repo_root,
      work.ex_dir,
      slug,
      build_dir,
      site_ex_dir,
      repo_url,
      runner,
    )
    let entry : Map[String, String] = {
      "source_hash": work.source_hash,
      "geometry_hash": geometry_hash,
      "template_hash": work.template_hash,
    }
    return { slug, card, entry, tier: "tier3", }
  }
  let cached_ex_dir : String? = match cache_dir {
    Some(cd) => Some(path_join(path_join(cd, "examples"), slug))
    None => None
  }
  let cached_geom_hash = match work.cached_entry.get("geometry_hash") {
    Some(h) => h
    None => ""
  }
  let has_cached_geom = match cached_ex_dir {
    Some(ced) =>
      !no_cache &&
      is_file(path_join(ced, "assembly.glb")) &&
      cached_geom_hash != ""
    None => false
  }
  match (has_cached_geom, cached_ex_dir) {
    (true, Some(ced)) => {
      println(
        "==> [Tier 2 check] Generating STEP for \{slug} via ./build-part.sh \{prefix} --generate-only ...",
      )
      run_checked(
        runner,
        "./build-part.sh",
        [prefix, "--generate-only"],
        repo_root,
      )
      let geometry_hash = compute_geometry_hash(
        repo_root, build_dir, tool_versions,
      )
      if geometry_hash == cached_geom_hash {
        println(
          "==> [Tier 2 HIT] Geometry unchanged for \{slug}; reusing cached GLB & views",
        )
        copy_cached_geometry_to_build(ced, build_dir)
        let card = render_example_page(
          repo_root,
          work.ex_dir,
          slug,
          build_dir,
          site_ex_dir,
          repo_url,
          runner,
        )
        let entry : Map[String, String] = {
          "source_hash": work.source_hash,
          "geometry_hash": geometry_hash,
          "template_hash": work.template_hash,
        }
        return { slug, card, entry, tier: "tier2", }
      }
      println(
        "==> [Tier 3] Geometry changed for \{slug}; running ./build-part.sh \{prefix} --post-only --no-html ...",
      )
      run_checked(
        runner,
        "./build-part.sh",
        [prefix, "--post-only", "--no-html"],
        repo_root,
      )
      let card = render_example_page(
        repo_root,
        work.ex_dir,
        slug,
        build_dir,
        site_ex_dir,
        repo_url,
        runner,
      )
      let entry : Map[String, String] = {
        "source_hash": work.source_hash,
        "geometry_hash": geometry_hash,
        "template_hash": work.template_hash,
      }
      return { slug, card, entry, tier: "tier3", }
    }
    _ => ()
  }
  println(
    "==> [Tier 3] Building \{slug} via ./build-part.sh \{prefix} --no-html ...",
  )
  run_checked(runner, "./build-part.sh", [prefix, "--no-html"], repo_root)
  let geometry_hash = compute_geometry_hash(repo_root, build_dir, tool_versions)
  let card = render_example_page(
    repo_root,
    work.ex_dir,
    slug,
    build_dir,
    site_ex_dir,
    repo_url,
    runner,
  )
  let entry : Map[String, String] = {
    "source_hash": work.source_hash,
    "geometry_hash": geometry_hash,
    "template_hash": work.template_hash,
  }
  { slug, card, entry, tier: "tier3", }
}

///|
async fn schedule_weight(
  repo_root : String,
  slug : String,
) -> (Int32, Int64, String) noraise {
  let prefix = example_prefix(slug)
  let step_path = path_join(
    path_join(path_join(repo_root, "build"), prefix),
    "assembly.step",
  )
  if is_file(step_path) {
    let sz = @fs.file_size(step_path) catch { _ => 0L }
    return (0, -sz, slug)
  }
  let rank = heavy_fallback_rank(prefix).to_int64()
  (1, -rank, slug)
}

///|
fn fmt_tenths(elapsed_ms : Int64) -> String {
  let tenths = (elapsed_ms + 50L) / 100L
  let whole = tenths / 10L
  let frac = tenths % 10L
  "\{whole}.\{frac}"
}

// ---------------------------------------------------------------------------
// CLI parsing & main orchestration
// ---------------------------------------------------------------------------

///|
fn print_usage() -> Unit {
  println(
    "usage: moon run scripts/build-gh-pages -- [--out DIR] [--only CSV] [--reuse-build] [--style-only] [--cache-from DIR] [--no-cache|--force] [--jobs N] [--repo-url URL]",
  )
  println("")
  println("Build GitHub Pages catalog for moonbit-cad.")
}

///|
fn parse_cli_args(argv : Array[String]) -> CliArgs raise BuildError {
  let mut out = "_site"
  let mut only = ""
  let mut reuse_build = false
  let mut style_only = false
  let mut cache_from = ""
  let mut no_cache = false
  let mut jobs = 4
  let mut repo_url = "https://github.com/gmlewis/moonbit-cad"
  let mut show_help = false
  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    if arg == "-h" || arg == "--help" {
      show_help = true
      i += 1
    } else if arg == "--out" {
      if i + 1 >= argv.length() {
        raise BuildError("missing value for --out")
      }
      out = argv[i + 1]
      i += 2
    } else if arg.has_prefix("--out=") {
      out = arg[6:].to_owned()
      i += 1
    } else if arg == "--only" {
      if i + 1 >= argv.length() {
        raise BuildError("missing value for --only")
      }
      only = argv[i + 1]
      i += 2
    } else if arg.has_prefix("--only=") {
      only = arg[7:].to_owned()
      i += 1
    } else if arg == "--reuse-build" {
      reuse_build = true
      i += 1
    } else if arg == "--style-only" {
      style_only = true
      i += 1
    } else if arg == "--cache-from" {
      if i + 1 >= argv.length() {
        raise BuildError("missing value for --cache-from")
      }
      cache_from = argv[i + 1]
      i += 2
    } else if arg.has_prefix("--cache-from=") {
      cache_from = arg[13:].to_owned()
      i += 1
    } else if arg == "--no-cache" || arg == "--force" {
      no_cache = true
      i += 1
    } else if arg == "--jobs" {
      if i + 1 >= argv.length() {
        raise BuildError("missing value for --jobs")
      }
      jobs = @string.parse_int(argv[i + 1]) catch {
        _ => raise BuildError("invalid --jobs value: \{argv[i + 1]}")
      }
      i += 2
    } else if arg.has_prefix("--jobs=") {
      let raw = arg[7:].to_owned()
      jobs = @string.parse_int(raw) catch {
        _ => raise BuildError("invalid --jobs value: \{raw}")
      }
      i += 1
    } else if arg == "--repo-url" {
      if i + 1 >= argv.length() {
        raise BuildError("missing value for --repo-url")
      }
      repo_url = argv[i + 1]
      i += 2
    } else if arg.has_prefix("--repo-url=") {
      repo_url = arg[11:].to_owned()
      i += 1
    } else {
      raise BuildError("unknown argument: \{arg}")
    }
  }
  {
    out,
    only,
    reuse_build,
    style_only,
    cache_from,
    no_cache,
    jobs: if jobs < 1 {
      1
    } else {
      jobs
    },
    repo_url,
    show_help,
  }
}

///|
async fn run_build_site(
  argv : Array[String],
  repo_root : String,
  tool_versions_override : Map[String, String]?,
  runner : async (String, Array[String], String) -> Int32 raise BuildError,
) -> Int32 raise BuildError {
  let start_ms = @async.now()
  let cli = parse_cli_args(argv)
  if cli.show_help {
    print_usage()
    return 0
  }
  let site_dir = if is_abs_path(cli.out) {
    cli.out
  } else {
    path_join(repo_root, cli.out)
  }
  let mut cache_dir : String? = None
  if cli.cache_from != "" && !cli.no_cache {
    let cd = if is_abs_path(cli.cache_from) {
      cli.cache_from
    } else {
      path_join(repo_root, cli.cache_from)
    }
    if is_dir(cd) {
      cache_dir = Some(cd)
    }
  }
  let only_tokens : Array[String] = []
  let only_stripped : Array[String] = []
  for part in cli.only.split(",") {
    let t = part.trim().to_owned().to_lower()
    if t != "" {
      only_tokens.push(t)
      only_stripped.push(lstrip_zeros(t))
    }
  }
  let all_examples = discover_examples(repo_root)
  let examples : Array[(String, String)] = if only_tokens.is_empty() {
    all_examples
  } else {
    let filtered : Array[(String, String)] = []
    for pair in all_examples {
      let slug = pair.1
      let pref = example_prefix(slug).to_lower()
      if only_tokens.contains(slug.to_lower()) ||
        only_tokens.contains(pref) ||
        only_stripped.contains(lstrip_zeros(pref)) {
        filtered.push(pair)
      }
    }
    if filtered.is_empty() {
      eprintln("error: no examples matched --only \{cli.only}")
      return 2
    }
    filtered
  }
  if cli.style_only && !is_dir(site_dir) {
    eprintln("error: --style-only requires an existing \{site_dir} directory")
    return 2
  }
  @fs.mkdir(site_dir, permission=0o755, recursive=true, allow_exist=true) catch {
    err => raise BuildError("cannot mkdir \{site_dir}: \{err}")
  }
  @fs.mkdir(
    path_join(site_dir, "examples"),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  ) catch {
    err => raise BuildError("cannot mkdir examples dir: \{err}")
  }
  // Preserve api/ from cache if site_dir/api does not already exist.
  match cache_dir {
    Some(cd) => {
      let cached_api = path_join(cd, "api")
      let site_api = path_join(site_dir, "api")
      if is_dir(cached_api) && !(@fs.exists(site_api) catch { _ => false }) {
        copy_tree(cached_api, site_api)
      }
    }
    None => ()
  }
  let (module_name, version) = read_module_info(repo_root)
  if cli.style_only {
    let cards : Array[Card] = []
    for pair in examples {
      let (ex_dir, slug) = pair
      let site_ex_dir = path_join(path_join(site_dir, "examples"), slug)
      let prefix = example_prefix(slug)
      let build_dir = path_join(path_join(repo_root, "build"), prefix)
      if is_file(path_join(build_dir, "START-HERE.md")) && is_dir(site_ex_dir) {
        println("==> Refreshing HTML/CSS/JS for examples/\{slug}/ ...")
        cards.push(
          render_example_page(
            repo_root,
            ex_dir,
            slug,
            build_dir,
            site_ex_dir,
            cli.repo_url,
            runner,
          ),
        )
      } else if is_file(path_join(site_ex_dir, "index.html")) {
        println("==> Updating viewer.js for examples/\{slug}/ ...")
        let vjs = path_join(path_join(repo_root, "scripts"), "viewer.js")
        if is_file(vjs) {
          copy_file(vjs, path_join(site_ex_dir, "viewer.js"))
        }
        cards.push(make_card_from_site(ex_dir, slug, site_ex_dir))
      }
    }
    write_catalog_index(site_dir, module_name, version, cli.repo_url, cards)
    let elapsed_s = fmt_tenths(@async.now() - start_ms)
    println(
      "==> Built \{cards.length()} example page(s) into \{site_dir} in \{elapsed_s}s",
    )
    return 0
  }
  let tool_versions = match tool_versions_override {
    Some(tv) => tv
    None => get_tool_versions()
  }
  let cached_manifest = if !cli.no_cache {
    load_manifest(cache_dir)
  } else {
    Map([])
  }
  let existing_site_manifest = if !only_tokens.is_empty() {
    load_manifest(Some(site_dir))
  } else {
    Map([])
  }
  let cards_by_slug : Map[String, Card] = Map([])
  let manifest_entries : Map[String, Map[String, String]] = Map([])
  for k, v in existing_site_manifest {
    manifest_entries[k] = v
  }
  let mut tier1 = 0
  let mut tier2 = 0
  let mut tier3 = 0
  // Phase 1: classify examples into Tier 1 hits vs builds needing execution.
  let pending_work : Array[PendingWork] = []
  let use_cache = !(cache_dir is None) && !cli.no_cache && !cli.reuse_build
  for pair in examples {
    let (ex_dir, slug) = pair
    let source_hash = compute_source_hash(repo_root, ex_dir, tool_versions)
    let template_hash = compute_template_hash(repo_root, ex_dir, cli.repo_url)
    let cached_entry : Map[String, String] = match cached_manifest.get(slug) {
      Some(m) => m
      None => Map([])
    }
    let cached_ex_dir : String? = match cache_dir {
      Some(cd) => Some(path_join(path_join(cd, "examples"), slug))
      None => None
    }
    let site_ex_dir = path_join(path_join(site_dir, "examples"), slug)
    let tier1_hit = match cached_ex_dir {
      Some(ced) =>
        use_cache &&
        is_file(path_join(ced, "index.html")) &&
        is_file(path_join(ced, "assembly.glb")) &&
        cached_entry.get("source_hash") == Some(source_hash) &&
        cached_entry.get("template_hash") == Some(template_hash)
      None => false
    }
    match (tier1_hit, cached_ex_dir) {
      (true, Some(ced)) => {
        println("==> [Tier 1 HIT] Reusing cached examples/\{slug}/ verbatim")
        let ced_res = @fs.realpath(ced) catch { _ => ced }
        let site_res = @fs.realpath(site_ex_dir) catch { _ => site_ex_dir }
        if ced_res != site_res {
          if (@fs.exists(site_ex_dir) catch { _ => false }) {
            @fs.rmdir(site_ex_dir, recursive=true, allow_missing=true) catch {
              _ => ()
            }
          }
          copy_tree(ced, site_ex_dir)
        }
        if is_file(path_join(site_ex_dir, "assembly.glb")) {
          let stale_gltf = path_join(site_ex_dir, "assembly.gltf")
          if is_file(stale_gltf) {
            @fs.remove(stale_gltf) catch {
              _ => ()
            }
          }
        }
        cards_by_slug[slug] = make_card_from_site(ex_dir, slug, site_ex_dir)
        let geom_hash = match cached_entry.get("geometry_hash") {
          Some(g) => g
          None => ""
        }
        manifest_entries[slug] = {
          "source_hash": source_hash,
          "geometry_hash": geom_hash,
          "template_hash": template_hash,
        }
        tier1 += 1
      }
      _ =>
        pending_work.push({
          ex_dir,
          slug,
          source_hash,
          template_hash,
          cached_entry,
        })
    }
  }
  // Phase 2: pre-compile MoonBit once before parallel fan-out.
  let mut needs_moonbit = false
  if !pending_work.is_empty() {
    if cli.reuse_build {
      for w in pending_work {
        let bdir = path_join(
          path_join(repo_root, "build"),
          example_prefix(w.slug),
        )
        if !(is_file(path_join(bdir, "START-HERE.md")) &&
          is_file(path_join(bdir, "assembly.glb"))) {
          needs_moonbit = true
          break
        }
      }
    } else {
      needs_moonbit = true
    }
  }
  if needs_moonbit {
    let pending_pairs = pending_work.map(fn(w) { (w.ex_dir, w.slug) })
    precompile_moonbit(repo_root, pending_pairs, runner)
  }
  // Phase 3: schedule heaviest examples first and run in parallel.
  if !pending_work.is_empty() {
    let weighted : Array[((Int32, Int64, String), PendingWork)] = []
    for w in pending_work {
      let key = schedule_weight(repo_root, w.slug)
      weighted.push((key, w))
    }
    weighted.sort_by(fn(a, b) {
      let ka = a.0
      let kb = b.0
      if ka.0 != kb.0 {
        ka.0.compare(kb.0)
      } else if ka.1 != kb.1 {
        ka.1.compare(kb.1)
      } else {
        ka.2.compare(kb.2)
      }
    })
    let tasks : Array[async () -> WorkerResult] = []
    for item in weighted {
      let w = item.1
      tasks.push(async fn() {
        process_example_worker(
          repo_root,
          w,
          site_dir,
          cache_dir,
          tool_versions,
          cli.repo_url,
          cli.reuse_build,
          cli.no_cache,
          runner,
        )
      })
    }
    let effective_jobs = if cli.jobs < tasks.length() {
      cli.jobs
    } else {
      tasks.length()
    }
    let results = @async.all(tasks, max_concurrent=effective_jobs) catch {
      BuildError(msg) => raise BuildError(msg)
      err => raise BuildError("worker failed: \{err}")
    }
    for r in results {
      cards_by_slug[r.slug] = r.card
      manifest_entries[r.slug] = r.entry
      if r.tier == "tier1" {
        tier1 += 1
      } else if r.tier == "tier2" {
        tier2 += 1
      } else {
        tier3 += 1
      }
    }
  }
  // Remove stale example subdirectories on full builds (preserving site_dir/api/).
  if only_tokens.is_empty() {
    let valid_slugs : Map[String, Bool] = Map([])
    for pair in all_examples {
      valid_slugs[pair.1] = true
    }
    let examples_out_dir = path_join(site_dir, "examples")
    if is_dir(examples_out_dir) {
      let children = @fs.readdir(examples_out_dir, sort=true) catch { _ => [] }
      for child_name in children {
        let child = path_join(examples_out_dir, child_name)
        if is_dir(child) && !valid_slugs.contains(child_name) {
          @fs.rmdir(child, recursive=true, allow_missing=true) catch {
            _ => ()
          }
        }
      }
    }
    let filtered_manifest : Map[String, Map[String, String]] = Map([])
    for k, v in manifest_entries {
      if valid_slugs.contains(k) {
        filtered_manifest[k] = v
      }
    }
    save_manifest(site_dir, filtered_manifest)
  } else {
    save_manifest(site_dir, manifest_entries)
  }
  // Emit cards in canonical example slug order, keeping already-built pages
  // from site_dir when --only updates a subset.
  let ordered_cards : Array[Card] = []
  let card_sources = if only_tokens.is_empty() {
    examples
  } else {
    all_examples
  }
  for pair in card_sources {
    let (ex_dir, slug) = pair
    match cards_by_slug.get(slug) {
      Some(c) => ordered_cards.push(c)
      None => {
        let site_ex_dir = path_join(path_join(site_dir, "examples"), slug)
        if is_file(path_join(site_ex_dir, "index.html")) {
          ordered_cards.push(make_card_from_site(ex_dir, slug, site_ex_dir))
        }
      }
    }
  }
  write_catalog_index(
    site_dir,
    module_name,
    version,
    cli.repo_url,
    ordered_cards,
  )
  let elapsed_s = fmt_tenths(@async.now() - start_ms)
  println(
    "==> Built \{ordered_cards.length()} example page(s) into \{site_dir}",
  )
  println(
    "==> Summary: \{tier1} reused (Tier 1), \{tier2} geometry-reused (Tier 2), \{tier3} rebuilt (Tier 3) in \{elapsed_s}s",
  )
  0
}

///|
async fn main {
  let raw = @env.args()
  let argv : Array[String] = []
  for i in 1..<raw.length() {
    argv.push(raw[i])
  }
  let repo_root = @fs.realpath(".") catch { _ => "." }
  let code = run_build_site(argv, repo_root, None, default_runner) catch {
    BuildError(msg) => {
      eprintln("error: \{msg}")
      1
    }
  }
  if code != 0 {
    @env.exit(code)
  }
}
