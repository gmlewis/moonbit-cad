///|
/// `version` is on a line by itself so tools can automatically bump it.
let version = "0.2.38"

///|
/// Returns the package version string (synced from `moon.mod` by the release
/// tooling); used to stamp generated STEP/3MF files.
pub fn get_version() -> String {
  version
}
