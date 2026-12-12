//! Checks on the committed uv and Poetry fixture trees themselves.
//!
//! Fixtures are read at runtime because `tests/fixtures/**` is excluded from the
//! published crate.

use std::fs;
use std::path::{Path, PathBuf};

const TOOLS: [&str; 2] = ["uv", "poetry"];

fn tool_dir(tool: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests")
        .join("fixtures")
        .join(tool)
}

/// Every file under `root`, as `/`-separated paths relative to it.
fn files_under(root: &Path) -> Vec<String> {
    fn walk(root: &Path, dir: &Path, found: &mut Vec<String>) {
        for entry in fs::read_dir(dir).unwrap_or_else(|err| panic!("{}: {err}", dir.display())) {
            let path = entry.expect("directory entry").path();
            if path.is_dir() {
                walk(root, &path, found);
            } else {
                let relative = path.strip_prefix(root).expect("path under root");
                let parts: Vec<String> = relative
                    .components()
                    .map(|part| part.as_os_str().to_string_lossy().into_owned())
                    .collect();
                found.push(parts.join("/"));
            }
        }
    }

    let mut found = Vec::new();
    walk(root, root, &mut found);
    found.sort();
    found
}

/// A name a dependency scanner would read as a real Python manifest or lock.
fn is_scannable(file_name: &str) -> bool {
    let lower = file_name.to_ascii_lowercase();
    lower.ends_with(".toml")
        || lower.ends_with(".lock")
        || lower.ends_with(".cfg")
        || lower.ends_with(".py")
        || lower.starts_with("pipfile")
        || lower.starts_with("requirements")
}

#[test]
fn fixtures_carry_no_scannable_manifest_names() {
    let mut suffixed = 0;
    for tool in TOOLS {
        for relative in files_under(&tool_dir(tool)) {
            let file_name = relative.rsplit('/').next().expect("file name");
            assert!(
                !is_scannable(file_name),
                "{tool}/{relative} would be read by a dependency scanner; add a `.fixture` suffix"
            );
            if file_name.ends_with(".fixture") {
                suffixed += 1;
            }
        }
    }
    assert!(suffixed > 0, "no `.fixture` manifests found");
}

#[test]
fn every_fixture_is_listed_in_its_readme() {
    for tool in TOOLS {
        let dir = tool_dir(tool);
        let readme = fs::read_to_string(dir.join("README.md")).expect("read fixture README");
        for relative in files_under(&dir) {
            if relative == "README.md" {
                continue;
            }
            assert!(
                readme.contains(&format!("| `{relative}` |")),
                "{tool}/{relative} has no row in {tool}/README.md"
            );
        }
    }
}

#[test]
fn living_sets_record_the_tool_versions() {
    for (tool, version_prefix) in [("uv", "tool: uv "), ("poetry", "tool: Poetry (version ")] {
        let path = tool_dir(tool).join("living").join("VERSIONS");
        let versions = fs::read_to_string(&path)
            .unwrap_or_else(|err| panic!("read {}: {err}", path.display()));
        let lines: Vec<&str> = versions.lines().collect();
        assert!(
            lines.iter().any(|line| line.starts_with(version_prefix)),
            "{tool}: no tool version line in {versions:?}"
        );
        assert!(
            lines.iter().any(|line| line.starts_with("platform: ")),
            "{tool}: no platform line in {versions:?}"
        );
        let captured = lines
            .iter()
            .find_map(|line| line.strip_prefix("captured: "))
            .unwrap_or_else(|| panic!("{tool}: no capture date in {versions:?}"));
        let digits: Vec<bool> = captured.chars().map(|c| c.is_ascii_digit()).collect();
        assert_eq!(
            digits,
            [true, true, true, true, false, true, true, false, true, true],
            "{tool}: capture date {captured:?} is not YYYY-MM-DD"
        );
    }
}
