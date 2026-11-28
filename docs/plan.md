# Build Settings Police Implementation Plan

## Direction

Build this as a Swift CLI.

This is an Apple-only tool that operates on Xcode projects, so Swift is the
right default even if Ruby has mature project-file tooling. Use
`tuist/XcodeProj` for structured `.xcodeproj` parsing and writing, and use
`xcodebuild -showBuildSettings` as the authority for effective build-setting
verification.

## Reference Implementation

Tuist has similar migration commands:

- `tuist migration settings-to-xcconfig`
- `tuist migration check-empty-settings`

Use Tuist as a reference for the basic shape of the extractor and checker, but
do not treat it as complete for this tool. See
`tuist-implementation-reference.md` for details.

## Design Decisions

### Each level attaches its own xcconfig

Follow Xcode's own layering: project-level and target-level
`XCBuildConfiguration` objects each point their `baseConfigurationReference`
at an xcconfig for that level, and Xcode's native project-then-target merge
joins them.

- Each project-level `XCBuildConfiguration.baseConfigurationReference` points
  at the project xcconfig for that configuration.
- Each target-level `XCBuildConfiguration.baseConfigurationReference` points
  at the leaf xcconfig for that (target, configuration).
- `#include` chains stay within a level, for example a configuration-specific
  file including the level's shared one. A target file never includes a
  project file.

Example:

```
project Debug -> Project-Debug.xcconfig
  #include "Project.xcconfig"
target Debug  -> Target-Debug.xcconfig
  #include "Target.xcconfig"
```

Include order is parent first, then local overrides:

```xcconfig
#include "Parent.xcconfig"

LOCAL_SETTING = value
```

**Why:** Xcode's build settings editor shows each level's values in its own
column. Attaching project settings at the project level keeps that view
truthful, so people who read settings in Xcode see what they expect.

**Rejected alternative:** attach xcconfigs only at the target leaf and pull
project settings in through `#include` chains. Reading one file would give the
whole tool-managed inheritance picture, but Xcode's editor would show the
project level as empty, which goes against how Xcode users read settings.
Revisit once the tool has migrated a few real projects.

**Tradeoff we are accepting:** inheritance is split between the project
file's attachments and the xcconfig includes, so understanding a target's
settings means reading both levels. `check --managed` guards the layout so
that split stays predictable.

The extractor and `check --managed` command must both enforce this invariant:

- project-level `XCBuildConfiguration.baseConfigurationReference` is the
  project xcconfig for that configuration
- target-level `XCBuildConfiguration.baseConfigurationReference` is the
  per-(target, configuration) leaf xcconfig
- no target xcconfig includes a project xcconfig, so no setting is pulled in
  twice

A test must fail if any part of the invariant is violated.

### Other decisions

- CLI built on `swift-argument-parser`.
- `check` output: plain text + exit code by default; `--format json` for
  machine-readable output.
- Configuration file support is deferred. CLI flags only for v1; revisit
  once a real project needs selective rules.
- All target types (app, test, UI test, aggregate, legacy) treated equally.
- Generated xcconfig filenames derive from the target's name with
  non-standard characters replaced by `_`. If two targets normalize to the
  same filename, append a stable disambiguator and report it in dry-run output.

## Milestones

1. Create the Swift package
   - Add `Package.swift`.
   - Add a CLI executable target backed by `swift-argument-parser`.
   - Add test targets and fixture directories.
   - Add SwiftFormat/SwiftLint or other style configuration if selected.
   - Add repo instructions documenting build, test, and lint commands.

2. Add project parsing
   - Depend on `tuist/XcodeProj`.
   - Load `.xcodeproj` paths.
   - Traverse project and target `XCBuildConfiguration` objects.
   - Read inline `buildSettings`.
   - Read `baseConfigurationReference` paths, but do not assume they are
     resolved settings.

3. Implement `check`
   - Fail if project-level or target-level inline build settings are present.
   - Report target, configuration, and setting keys.
   - Plain-text output + non-zero exit status by default.
   - `--format json` emits machine-readable output for CI pipelines.
   - Check all targets by default.
   - **Release point:** after this milestone, the tool is usable standalone
     as a CI check even before `extract` lands.

4. Implement `check --managed`
   - Includes the default inline-settings checks.
   - Also fails if the generated-layout invariant is violated:
     - project-level `XCBuildConfiguration.baseConfigurationReference` is not
       the expected project xcconfig
     - target-level `XCBuildConfiguration.baseConfigurationReference` is not
       the expected per-(target, configuration) leaf xcconfig
   - This mode is for projects already managed by Build Settings Police.

5. Implement `.xcconfig` serialization
   - Preserve Xcode-compatible syntax.
   - Handle scalar values and array values.
   - Preserve `$(inherited)`.
   - Quote values only when Xcode syntax requires it.
   - Emit stable sorted output to avoid noisy diffs.

6. Implement hierarchy planning
   - Model settings by scope:
     - project shared
     - project configuration-specific
     - target shared
     - target configuration-specific
   - Hoist settings to the highest level where descendants agree.
   - Keep lower-level files for real overrides only.

7. Decide existing `.xcconfig` handling
   - Detect existing `baseConfigurationReference` files.
   - Decide whether to include them, wrap them, or stop with a clear diagnostic.
   - Never silently discard existing `.xcconfig` behavior.
   - This decision must be made before the mutating `extract` command ships.

8. Implement `extract --dry-run`
   - Compute the generated `.xcconfig` file set.
   - Show planned file writes and project-file updates.
   - Show inline settings that would be removed.
   - Show filename normalization and collision disambiguation.
   - Do not mutate files.

9. Implement `extract`
   - Generate hierarchical `.xcconfig` files.
   - Add `#include` chains for inheritance within a level.
   - Attach project xcconfigs to project-level configs and leaf xcconfigs to
     target-level configs (see Design Decisions).
   - Remove migrated inline `buildSettings`.
   - Name generated files after the target, replacing non-standard
     characters with `_`, with stable disambiguation for collisions.
   - Add generated `.xcconfig` files to the project navigator if that proves
     useful for real projects.

10. Add verification
   - Capture `xcodebuild -showBuildSettings` before extraction.
   - Capture it again after extraction.
   - Compare effective settings per target and configuration.
   - Start with direct project builds:
     `xcodebuild -project App.xcodeproj -target Target -configuration Debug -showBuildSettings`.
   - Treat workspace and scheme support as follow-up unless needed by the first
     real fixture project.
   - Make this comparison the correctness gate.

11. Add tests
    - Minimal single-target project.
    - Multiple targets.
    - Debug and Release differences.
    - Existing `.xcconfig` references.
    - Shared settings that should be hoisted.
    - Values with spaces, quotes, lists, conditionals, and `$(inherited)`.
    - Filename normalization collisions.
    - Idempotence: running extraction twice should be a no-op.
    - Layout invariant: assert project-level configs point at the expected
      project xcconfig and target-level configs point at the
      expected leaf file. This belongs to `check --managed` and protects the
      Design Decisions tradeoff from quiet regressions.

12. Document usage
    - Show `check` for CI.
    - Show `check --managed` for projects already migrated by this tool.
    - Show `extract --dry-run`.
    - Show full extraction workflow.
    - Document limitations around existing `.xcconfig` files and verification.

## Core Commands

```bash
build-settings-police check path/to/App.xcodeproj
build-settings-police check path/to/App.xcodeproj --managed
build-settings-police check path/to/App.xcodeproj --format json
build-settings-police extract path/to/App.xcodeproj --output Config
build-settings-police extract path/to/App.xcodeproj --output Config --dry-run
build-settings-police verify path/to/App.xcodeproj
```

## Non-Negotiables

- The tool must not rely on hand-written `.pbxproj` string editing.
- The tool must not claim semantic preservation without comparing
  `xcodebuild -showBuildSettings`.
- Existing `.xcconfig` references must be handled explicitly.
- Output must be stable and idempotent.
- `check` must be CI-friendly from the first usable version.
- Each level attaches its own xcconfig: project xcconfigs at the project
  level, per-(target, configuration) leaves at the target level, and no target
  file includes a project file. See Design Decisions for the rationale and the
  `check --managed` mode that enforces it.
