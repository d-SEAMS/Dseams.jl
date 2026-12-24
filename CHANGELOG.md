# Changelog

All notable changes to Dseams.jl are documented in this file.

The format is [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the version follows the d-SEAMS engine release in `libseams_jll`.

Unreleased notes live in [`docs/newsfragments/`](docs/newsfragments/) and are
assembled by [towncrier](https://towncrier.readthedocs.io/).

<!-- towncrier release notes start -->

## [2.20.3] - 2026-12-24

[2.20.3]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.20.3

### Added

- The manual links to its public dashboard, usage figures and citations, and a
  button displays one sentence per line.

### Developer

- The tests of the engine lookup pass with the `libseams_jll` that Yggdrasil
  builds. It opens its libraries as it loads, so the case of a platform with no
  build uses a package of its own.

### Changed

- The engine is seams-core 2.20.3. No result changes. The
  [engine changelog](https://github.com/d-SEAMS/seams-core/blob/v2.20.3/CHANGELOG.md)
  lists what is new.


## [2.20.1] - 2026-12-23

[2.20.1]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.20.1

### Changed

- The engine is seams-core 2.20.1, which takes linkcell 0.8.8. No result
  changes. The
  [engine changelog](https://github.com/d-SEAMS/seams-core/blob/v2.20.1/CHANGELOG.md)
  lists what is new.

### Fixed

- `CITATION.cff` names the day of the release.


## [2.20.0] - 2026-12-22

[2.20.0]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.20.0

### Added

- `dev/develop_jll.jl` sets up the released engine: `dev/libseams_jll`
  downloads the x86_64 Linux tarball of the matching seams-core release and
  checks its hashes, so a checkout runs without a local seams-core build.

### Changed

- An engine library that does not open is an error that names the setting or
  package it came from, the loader's reason and what to do. An empty
  `SEAMS_LIB` counts as not set, as an empty `SEAMS_LANG_LIB` already did.
- The engine is seams-core 2.20.0. Two atoms are neighbours when their
  nearest images are strictly closer than the cutoff, and a pair within
  rounding of the cutoff is settled exactly from the stored coordinates. The
  list no longer depends on the box origin, the atom order or the number of
  threads. The
  [engine changelog](https://github.com/d-SEAMS/seams-core/blob/v2.20.0/CHANGELOG.md)
  lists the corrections to RDF bins, Steinhardt orders, SOAP and ion shells.


## [2.19.0] - 2026-12-19

[2.19.0]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.19.0

### Changed

- Development builds use the rgsafemath engine and compare the CHILL+
  labels and counts for FP64, compensated and reproducible arithmetic.


## [2.18.8] - 2026-12-19

[2.18.8]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.18.8

### Changed

- Pin `seams-core` v2.18.8 (pinning `rgsafemath` v0.8.0 and `linkcell` v0.8.7).


## [2.18.7] - 2026-12-19

[2.18.7]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.18.7


### Added

- Add a fresh-subprocess test verifying CHILL+ parity under `SEAMS_PRODUCT=ozaki-ii` and `SEAMS_SUM=repro` on `ice1h.lammpstrj` and `exampleTraj.lammpstrj`.

### Changed

- Pin `seams-core` v2.18.7 (pinning `rgsafemath` v0.7.0 and fixing cross-architecture double-double ring counts with disabled FP contraction).

### Fixed

- Sync `codemeta.json` via `cogapp` in `ci/version/files.txt` (fixing stale `2.16.3`) and re-read the `gh-pages` branch head inside the CI Pages build wait loop.


## [2.18.5] - 2026-12-17

[2.18.5]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.18.5


### Changed

- Pin `seams-core` v2.18.5 (avoiding `seams_path_nframes` PLT interposition in `bindings/cxx/seams_lang.cpp`).


## [2.18.4] - 2026-12-17

[2.18.4]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.18.4


### Changed

- Pin `seams-core` v2.18.4 (with optional `rgsafemath` v0.6.0 backend and `linkcell` v0.8.6).


## [2.18.2] - 2026-12-17

[2.18.2]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.18.2


### Changed

- Pin `seams-core` v2.18.2 (optional `rgsafemath` v0.5.3 compensated/Ozaki-II/reproducible backend, `linkcell` v0.8.6, and upstream structure-reader guards) and harmonize TurtleTech repository standards.


## [2.16.3] - 2026-12-05

[2.16.3]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.16.3

### Added

- Expose certified periodic Voronoi volumes, surface areas, image-resolved faces
  and vertices through the native Julia interface.
- Expose directed hydrogen-bond geometry with persistent atom IDs and
  native streaming intermittent correlation and continuous survival.


## [2.16.2] - 2026-12-05

[2.16.2]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.16.2

### Changed

- Match the d-SEAMS 2.16.2 library ABI and test the bindings against its ring-census fixes.


## [2.16.1] - 2026-12-03

[2.16.1]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.16.1


### Added

- Show how to count hydrogen bonds in a mixed water frame using the Julia API.
- Show how to read an oxygen RDF and check the integrated first-shell coordination in Julia.


## [2.16.0] - 2026-12-02

[2.16.0]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.16.0

### Changed

- Build and test the Julia bindings against the matching seams-core release.


## [2.14.2] - 2026-11-24

[2.14.2]: https://github.com/d-SEAMS/Dseams.jl/tree/v2.14.2

### Added

- Public feature-query functions (`features()`, `has_chemfiles()`, and `has_readcon()`) reporting whether the loaded `libseams_lang` engine supports chemfiles (PDB, GRO, DCD, CIF) and `readcon-core` (`.con`), plus feature-gated `.con`, PDB, and GRO reader tests.
- Tests for empty frames across the public API: a frame with no atoms, a frame of atoms of no kept species, and a frame with atoms and no neighbour inside the cutoff, for Dseams and for the `seams_*` calls.

### Developer

- Org-mode developer guides (`docs/orgmode/contributing/developer/`) and release automation with cocogitto (`cog.toml`), towncrier (`towncrier.toml`), and cogapp (`ci/version/files.txt`).

### Changed

- Dseams builds and tests against seams-core 2.14.2 and pins libseams_jll to the matching engine version.
- The docstrings state what an empty frame gives from each analysis, and that the `"mutual"` graph is the four nearest neighbours with no bound from `cutoff + 1.5`, which only sizes the search cells.

### Fixed

- Indexing a `RingHistogram` with a size that has no ring returns 0 in place of throwing `KeyError`, so a frame with no atoms or no ring of that size gives a count.
- The Dseams manual points to the Yggdrasil recipe for the matching engine release.
- The low-level C API and the science tutorial use the matching `libseams_jll` library when the package runs without local library overrides.
- The Dseams manual's "The engine library" section, on `libseams_jll`, `Dseams.set_library!`, `LocalPreferences.toml`, `SEAMS_LANG_LIB`, and `Overrides.toml`, is restored after being dropped from the reader rewrite.
- The Seams quick-run example reads a trajectory into a `System` and calls `six_rings(sys).count`, in place of the no-argument `six_rings()` call that `six_rings` does not accept.
- The getting-started smoke test no longer escapes `"` inside a single-quoted shell string, which Julia read as a `ParseError`.
- `llms.txt` links to the manual at the site root, the same base the sitemap and `robots.txt` use.
- `llms.txt` lists the getting-started page.
- `read_frame` throws `SeamsError` for a frame below 1 or past the last frame of the file, and for chemfiles-only formats (such as PDB and GRO) when the loaded engine was built without chemfiles.
- `steinhardt` throws `SeamsError` for a degree other than 3, 4, 6, 8, or 12.


## [2.14.0] - 2026-11-17

### Changed

- Dseams.jl is its own repository. Dseams is at the root, Seams is under
  `lib/Seams`, and CI builds seams-core at tag `v2.14.0`. Earlier
  history is in [d-SEAMS/seams-core](https://github.com/d-SEAMS/seams-core)
  under `bindings/julia`.
- The Julia examples from seams-core `docs/examples` are in `examples/`;
  the tests run them and the manual shows them.
- Seams declares `julia = "1.10"`, the oldest Julia that CI tests, in
  place of 1.9.
