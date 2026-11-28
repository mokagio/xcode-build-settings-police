---
name: migrate-xcproj-build-settings
description: Move every inline build setting of an Xcode 27 JSON-format project (`project.xcproj`) into xcconfig files, one target per commit, proving each step leaves the effective settings unchanged. Use when asked to extract, move or migrate build settings to xcconfigs in a project that has `project.xcproj` instead of `project.pbxproj`.
---

# Migrate `project.xcproj` build settings to xcconfigs

`build-settings-police extract` can't load the JSON project format yet, so you edit `project.xcproj` by hand.
`build-settings-police` still does the parts that must be exact: rendering the xcconfigs, and proving nothing changed.
Never hand-write xcconfig files, and never skip `verify`.

## Before anything else: find police

Resolve the command once and use it for every step below:

1. A copy the project pins, such as `swift run --package-path <BuildTools package> build-settings-police`; look for the dependency in the project's tool packages first.
2. Otherwise, `build-settings-police` on `PATH`.

Run `<command> serialize --help` and `<command> verify --help`.
If neither source exists or either subcommand is missing, stop before touching the project, and suggest to the user one of:

- Pin it in the project's tool package, next to linters, so everyone gets the same version:
  `.package(url: "https://github.com/mokagio/xcode-build-settings-police", revision: "<sha>")`.
- Build it once locally: clone that repository and run `swift build -c release`, then put `.build/release/build-settings-police` on `PATH`.

Continue only once the user has it in place and both help commands succeed.
The steps below write it as `build-settings-police`; substitute the command you resolved.

## Layout

Each target gets three files, or one plus one per configuration:

```
<Target>.xcconfig            settings without a [config=…] condition
<Target>-Debug.xcconfig      #include "<Target>.xcconfig" + the [config=Debug] settings, condition dropped
<Target>-Release.xcconfig    likewise for each configuration
```

Each configuration attaches its own file.
One file attached to every configuration would make `-showBuildSettings` list each conditioned key under the other configurations too, and `verify` could no longer tell that apart from a real change.

Put the files in a folder outside every synchronized folder (`"kind": "folder"` in `files`).
An xcconfig inside one is copied into the target's product, and `verify` can't see that: it compares settings, not bundle contents.

## Setup, once per project

1. List the configurations: `xcodebuild -list -json -project <project>`.
2. Find the SDKs the targets build for, and any argument the project's builds always pass, such as `-clonedSourcePackagesDirPath`.
3. Record the baseline, somewhere git ignores:

   ```sh
   build-settings-police snapshot <project> --output <ignored>/baseline.json \
     --sdk iphoneos --sdk iphonesimulator \
     --xcodebuild-argument -clonedSourcePackagesDirPath --xcodebuild-argument <dir>
   ```

4. Run `verify` against it once (below) and confirm it reports a match.
   Optionally change one setting, confirm `verify` fails, and revert.

Never re-take the baseline mid-migration: every step is checked against the original.

## Per target, one commit each

Start with the smallest `build-settings` block.

1. Copy the target's `build-settings` object from `project.xcproj` into a scratch JSON file, verbatim.
   Trailing commas are fine.
2. Render it:

   ```sh
   build-settings-police serialize --input <scratch>.json --name <Target> \
     --configuration Debug --configuration Release --output-directory <folder>
   ```

   Pass every configuration the project has, in order.
3. Edit `project.xcproj`:
   - Delete the target's `"build-settings": { … },`.
   - Add to the target, one entry per configuration:

     ```
     "specialized-configurations": [
       { "name": "Debug", "file": "<Target>-Debug.xcconfig" },
       { "name": "Release", "file": "<Target>-Release.xcconfig" },
     ],
     ```

   - Add each new file to the top-level `files` array, with its path relative to the project's folder: `{ "path": "<folder>/<file>" },`.
4. Let Xcode write the canonical form, in place:

   ```sh
   xcodebuild -project <project> -convert-project "Xcode 27.0"
   xcodebuild -project <project> -convert-project "Xcode Project"
   ```

   Check `git diff` holds only your change; Xcode moves keys to its preferred order.
5. Run `verify`:

   ```sh
   build-settings-police verify <project> --baseline <ignored>/baseline.json \
     --xcodebuild-argument -clonedSourcePackagesDirPath --xcodebuild-argument <dir>
   ```

   It must report a match.
   On any difference, find the cause and fix the files or the edit; never accept a difference or re-take the baseline.
6. Commit the project file and the new xcconfigs, saying that `verify` reported a match.
   If you script several targets in a row, make the script stop when `verify` fails: piping it into `tail` or `grep` hides its exit status.

## Project level

Do it last.
The project's own `build-settings` block is the top-level one, and the top-level `configurations` array attaches its files: `{ "name": "Debug", "file": "Project-Debug.xcconfig" }`.

If the project attaches no xcconfig yet, follow the target steps with `--name Project`.

If it already attaches one, that file becomes the shared file:

1. If it sits in a synchronized folder, move it next to the others first, in its own commit.
   Search the repo for its path: build scripts and lanes often read values such as `DEVELOPMENT_TEAM` from it.
   An `anchor`/`relative-path` attachment becomes a plain `"file": "<name>.xcconfig"` plus a `files` entry, and any `membership-exceptions` entry for a moved file goes.
2. Render the block into a scratch directory with `serialize --name <existing file's stem>`.
3. Append the rendered shared settings to the existing file, as one block at the end, skipping keys it already sets.
   Inline settings override the file, so a key it already sets must have the same value; if one differs, stop and find out which wins today.
4. Copy the rendered per-configuration files next to it and attach them in `configurations`, replacing the existing file.

Then round-trip, `verify` and commit as for a target.

## Done

When no `build-settings` block is left, the migration is complete: `build-settings-police check <project>` reports no inline settings and exits 0.
Run it in CI or a build phase to keep them out; it fails naming the target, configuration and key as soon as someone changes a setting in Xcode's editor.
