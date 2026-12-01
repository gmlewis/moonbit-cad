///|
/// Lint committed Markdown: preserve the machine-owned Status block, reject
/// drifty claims and agent-only instructions.
///
/// Usage: moon run scripts/check_docs [--root DIR] [--json]
async fn main {
  let code = cli(@env.args()[1:].to_owned())
  @env.exit(code)
}
