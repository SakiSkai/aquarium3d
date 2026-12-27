# Contributing

Thanks for your interest in contributing to Aquarium 3D!

## Ground rules

1. **Document only what exists.** This is a technology demo; claims about features
   must match the actual code. If you add a feature, document it (README /
   CHANGELOG / docs).
2. **No DOF, blur, vignette or chromatic aberration** — anywhere, in any render
   path. This is a hard project rule: the look comes from shaders and lighting,
   not post-processing. Please do not add such effects.
3. **Assets must be license-clean.** Before adding any third-party asset, record
   it in [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md) with source and
   license. Only accept freely redistributable assets (CC0, CC BY, MIT, etc.) and
   preserve their original license terms.

## Development setup

- Godot **4.8-stable** (Forward+ compatible GPU, Vulkan).
- Clone and run:

  ```
  godot --path .
  ```

  or open the folder in the Godot editor and press **F5**.

## Testing

- Smoke test from the editor or an exported build with `--auto-shot`: it takes a
  few screenshots and exits; a healthy run has **empty stderr**.
- `--pause-test` exercises the VHS freeze-frame overlay.
- `--rt` opts into the ray-tracing extension; on stacks without hardware
  acceleration structures it must degrade gracefully to the raster path.
- Verify exported builds run with zero stderr before opening a pull request
  (see [docs/EXPORT.md](docs/EXPORT.md) for the known 4.8 pitfalls).

## Code conventions

- GDScript only (no C#/GDExtension) unless a change genuinely requires it.
- Shaders: keep them fragment-only where possible — see the `vertex()` pitfall
  documented in [docs/EXPORT.md](docs/EXPORT.md).
- Commit messages: short imperative subject line, blank line, then details if
  needed. One logical change per commit.

## Pull requests

- Keep PRs focused; describe what you changed and how you tested it.
- Include screenshots for visual changes (save them to `screenshots/`, which is
  git-ignored — attach them to the PR instead).
- Generated caches (`.godot/`, `build/`, `tools/`, logs) are git-ignored; don't
  commit them.