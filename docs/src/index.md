# Dseams

`Dseams.jl` is a Julia front for the [d-SEAMS](https://docs.dseams.info)
engine. It reads LAMMPS trajectories and XYZ files (plus PDB, GRO, and
`.con` when the engine includes chemfiles and `readcon-core`) and exposes
the same core analyses: CHILL+, primitive rings, cage census, Steinhardt
order, shell symmetry, and jump reorientation times.

```julia
using Dseams
f = read_frame(Dseams.ice_ih_path(); type = -1)
chill_plus(f; graph = "cutoff").counts["hexagonal"]       # 128
primitive_rings(f; graph = "cutoff", max_depth = 6)[6]    # 256
```

The [Julia chapter](https://docs.dseams.info/stable/julia.html) of the
d-SEAMS book covers the same interface, and a
[video walk-through](https://odysee.com/dseams-julia:ec237bd28c57b7bdfa2996ccc420c16d9799176f)
shows a full session.

```@raw html
<iframe id="odysee-iframe" title="Dseams.jl walk-through" width="560" height="315" src="https://odysee.com/$/embed/dseams-julia:ec237bd28c57b7bdfa2996ccc420c16d9799176f" allowfullscreen></iframe>
```

## What to read next

- [Getting started](getting-started.md): build the engine, configure
  `Dseams`, and run a smoke test.
- [Examples](examples.md): runnable scripts and expected outputs.
- [API](api.md): function reference for frame analysis and lower-level
  wrappers.

This repository also includes `lib/Seams`, a compact example package
around the lower-level `libseams` C API.

## The engine library

`libseams_jll` provides both engine libraries for Linux (glibc and musl;
x86_64, aarch64, powerpc64le, riscv64) and macOS once the recipe for the
matching seams-core release is merged into Yggdrasil. Until then,
`dev/develop_jll.jl` develops a `libseams_jll` that downloads the engine of
that release for x86_64 Linux with glibc 2.28 or newer. On another
platform, or to use an engine of your own, build
[seams-core](https://github.com/d-SEAMS/seams-core) and name its
`libseams_lang`:

```julia
Dseams.set_library!("/path/to/seams-core/bbdir/bindings/libseams_lang.so")
# restart Julia; Dseams.set_library!(nothing) goes back to the JLL
```

This writes the `libseams_lang` preference to `LocalPreferences.toml`.
The `SEAMS_LANG_LIB` environment variable takes precedence over the
preference. When either one names a local engine, set `SEAMS_LIB` to its
companion C API library.

[`Dseams.library_path`](@ref) lists the whole order: the environment
variable, the preference, `libseams_jll`, then the loader path. A setting
that names no library is an error. When there is no engine at all, the
first call into it says what was tried and how to name one.

To replace the whole JLL artifact with an install prefix instead, use
an `Overrides.toml` in `~/.julia/artifacts`, as for any JLL.

## Choosing the arithmetic

The engine reads its settings once per process. The defaults are
`fp64` products and `left` sums. To use compensated arithmetic with the
development engine, set the environment before Julia starts. For example,
the following command should report 128 hexagonal ice sites.

```bash
SEAMS_PRODUCT=dot2 SEAMS_SUM=neumaier julia --project=. -e '
    using Dseams
    frame = read_frame(Dseams.ice_ih_path(); type = -1)
    println(chill_plus(frame).counts)
'
```

With the development engine, use `SEAMS_PRODUCT=repro SEAMS_SUM=repro`
for reproducible dot products and sums. Reproducible products require
support in the selected engine and rgsafemath 0.7.0 or newer. Check
`seams --features` from the same build when you select a local engine.

## Data used in examples

`Dseams.example_path(name)` resolves the trajectories bundled in `data/`:
`ice1h.lammpstrj` (ice Ih, 128 oxygens), `exampleTraj.lammpstrj` (a
TIP4P/ice frame) and `nucleation_f1.lammpstrj` (one frame of an mW
nucleation run). The `.source.txt` files there record where they came
from.
