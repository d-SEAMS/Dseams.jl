# Dseams

Julia front for the [d-SEAMS](https://docs.dseams.info) engine: CHILL+,
primitive rings, ice cages, Steinhardt parameters and shell symmetry on
LAMMPS trajectories. The engine comes from `libseams_jll`, built from
[seams-core](https://github.com/d-SEAMS/seams-core).

```julia
using Dseams
f = read_frame(Dseams.ice_ih_path(); type = -1)
chill_plus(f; graph = "cutoff").counts["hexagonal"]   # 128
```

## Documentation

- Manual, with the examples and the API reference:
  <https://julia.dseams.info/>
- The Julia chapter of the d-SEAMS book:
  <https://docs.dseams.info/stable/julia.html>
- A video walk-through of the package:
  <https://odysee.com/dseams-julia:ec237bd28c57b7bdfa2996ccc420c16d9799176f>

## The engine

Dseams and `libseams_jll` are not in the General registry yet. Until they
are, work from a checkout:

```sh
julia --project=. dev/develop_jll.jl
julia --project=. -e 'using Pkg; Pkg.test()'
```

`dev/develop_jll.jl` develops `dev/libseams_jll`, which downloads the
engine of the matching seams-core release and checks its hashes. The
release has a build for x86_64 Linux with glibc 2.28 or newer. Elsewhere,
build seams-core (`ninja -C build bindings/libseams_lang.so
src/libseams.so` in a configured checkout) and name its two libraries:

```sh
export SEAMS_LANG_LIB=/path/to/seams-core/build/bindings/libseams_lang.so
export SEAMS_LIB=/path/to/seams-core/build/src/libseams.so
```

Dseams opens the first `libseams_lang` of this list:

1. `SEAMS_LANG_LIB`
2. the `libseams_lang` preference that `Dseams.set_library!` writes
3. the one in `libseams_jll`
4. `libseams_lang` on the loader path

Either of the first two keeps `libseams_jll` from loading. A setting that
names no library is an error rather than a step to the next entry, and
when no entry gives an engine the error says what was tried. `SEAMS_LIB`
overrides the `libseams` (`include/seams.h`) behind the re-exported
`seams_*` calls. Without overrides, those calls use the matching library
from `libseams_jll`.

The local build used in CI links rgsafemath. To check the engine, run
`julia --project=. test/safe_math.jl` with both library paths set. Each
mode runs in a separate Julia process and compares every CHILL+ label.
The registered package uses its pinned `libseams_jll` unless you select
a local engine.

Two more settings turn on checks against a seams-core checkout:
`DSEAMS_ROOT` (the larger trajectories in `input/traj`), and
`SEAMS_CPP_ORACLE` with `SEAMS_SOURCE_ROOT` (the `binding_oracle` program
in `build/bindings` compares the `seams.h` calls with the C++ census).
`.github/workflows/CI.yml` sets all of them.

## Layout

| Path | Contents |
|---|---|
| `Project.toml`, `src/`, `test/`, `data/` | Dseams, the registered package |
| `docs/` | Dseams manual (`julia --project=docs docs/make.jl`), published with `llms.txt` |
| `examples/` | Scripts from the seams-core docs; `test/examples.jl` runs them |
| `dev/` | `develop_jll.jl`, the `libseams_jll` that downloads the released engine, and `bind_release.jl`, which points it at a release |
| `lib/Seams/` | Seams, an unregistered example of the `libseams` C API |

`src/capi.jl` and `lib/Seams/src/capi.jl` are the same file, as are the
two `test/cpp_match.jl`; the Dseams tests fail when they differ.

## Development

Dseams.jl holds only Julia code. The engine, its C API (`include/seams.h`)
and the C ABI that Dseams calls (`bindings/cxx/seams_lang.h`) are in
[d-SEAMS/seams-core](https://github.com/d-SEAMS/seams-core), together
with the Yggdrasil recipe for `libseams_jll`. A change to analysis
results goes there first; this repository then moves to the released
engine. The contributing guide at the repository root has the
conventions, and `CHANGELOG.md` the changes by release.

To work against a local seams-core checkout, build its libraries and
point the package at them:

```sh
cd /path/to/seams-core
meson setup bbdir
ninja -C bbdir bindings/libseams_lang.so bindings/binding_oracle src/libseams.so

cd /path/to/Dseams.jl
CORE=/path/to/seams-core
export SEAMS_LANG_LIB=$CORE/bbdir/bindings/libseams_lang.so
export SEAMS_LIB=$CORE/bbdir/src/libseams.so
export DSEAMS_ROOT=$CORE SEAMS_SOURCE_ROOT=$CORE
export SEAMS_CPP_ORACLE=$CORE/bbdir/bindings/binding_oracle
julia --project=. dev/develop_jll.jl
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=docs docs/make.jl
```

CI does the same against the matching seams-core tag, pinned as
`SEAMS_CORE_REF` in `.github/workflows/CI.yml`.

## Release order

1. seams-core tags the engine release.
2. `libseams_jll` of that version is registered in General from the
   Yggdrasil recipe.
3. `SEAMS_CORE_REF` moves to that tag, `Project.toml` pins the same
   `libseams_jll` version exactly, `dev/bind_release.jl` points
   `dev/libseams_jll` at the tarball of that release, and CI runs on
   `main`.
4. The `Register Dseams` workflow asks JuliaRegistrator to register that
   commit. TagBot tags `vX.Y.Z` once General merges it, and the tag
   publishes that version of the manual.

Dseams cannot be registered before step 2: General refuses a package
whose `[compat]` names an unregistered dependency.
