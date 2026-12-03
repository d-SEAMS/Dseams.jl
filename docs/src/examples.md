# Examples

All scripts in `examples/` are exercised by `test/examples.jl`. Each
script runs in its own process and the test checks both exit status and
printed output.

Run the scripts that only use bundled data:

```bash
julia --project=. examples/lang_tasks.jl
julia --project=. examples/julia_api.jl
```

Run the scripts that use trajectories from a `seams-core` checkout:

```bash
export DSEAMS_ROOT=/path/to/seams-core
julia --project=. examples/core_counts.jl
julia --project=. examples/minimal_julia.jl "$DSEAMS_ROOT/input/traj/genice_sI.lammpstrj"
julia --project=. examples/science_tutorials.jl "$DSEAMS_ROOT"
```

## Neighbours, rings and CHILL+

`neighbour_pairs`, `primitive_rings`, and `chill_plus` on ice Ih. The
ring dictionary omits empty sizes, so the printed histogram asks for each
size from 0 through 6. Every seams-core language example prints the same
line, `pairs 512 rings 0 0 0 0 0 0 256 chill 0 128 0 0 0 0 0 0 0`.

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "lang_tasks.jl"), String) * "```")
```

## CHILL+ and q4/q6 on the TIP4P/ice frame

Expected output: `julia api ok`.

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "julia_api.jl"), String) * "```")
```

## Count hydrogen bonds in a water frame

Use the mixed TIP4P example shipped with the package. Oxygen is LAMMPS
type 2 and hydrogen is type 1 in this file. A `System` holds one frame.
Read frame 1 with the default atom filter so both types remain available,
then tell `seams_hbonds` which types to use.

```jldoctest
julia> using Dseams

julia> path = Dseams.example_path("exampleTraj.lammpstrj");

julia> water = seams_system_read(System(), path);

julia> seams_hbonds(water; oxygen_type=2, hydrogen_type=1)
460
```

Use the type IDs from your trajectory when you repeat the calculation.
The default cutoffs are 3.5 angstrom between oxygens, 2.42 angstrom
between hydrogen and acceptor, and 30 degrees for the angle.
For curves that follow individual bonds across saved frames, see the
[Python trajectory tutorial](https://python.dseams.info/tutorials/hydrogen-bonds.html).

## Measure the first oxygen shell in ice Ih

The packaged ice Ih frame contains 128 oxygen sites of LAMMPS type 1.
Read those sites into a `System` before computing the radial distribution
with the [d-SEAMS methods][dseams-paper]. The RDF `g` is dimensionless.
It compares the number of neighbours in each shell with the number
expected from the box-average density.

Use a range of 5 Å and 50 bins. The RDF reports bin centres in `r`.
The running coordination counts neighbours within the outer edge of
each corresponding bin. Here bin 35 ends at 3.5 Å, the first-shell
boundary for this frame.

```jldoctest
julia> using Dseams

julia> path = Dseams.example_path("ice1h.lammpstrj");

julia> ice = seams_system_read(System(), path, 1, 1);

julia> r, g, volume = seams_rdf(ice; rmax=5.0, bins=50);

julia> length(r), length(g)
(50, 50)

julia> running = seams_running_cn(ice; rmax=5.0, bins=50);

julia> isapprox(running[35], seams_coordination(ice; rmax=3.5, bins=35))
true

julia> seams_neighbours_knn(ice; k=4, cutoff=3.5) / seams_system_count(ice)
4.0
```

The coordination calculated from the RDF integral depends on its
finite-cell normalization. The mutual neighbour graph gives four
neighbours per site here by counting both directions of each pair.
For another structure, locate the first minimum of its RDF before
choosing the coordination cutoff.

[dseams-paper]: https://doi.org/10.1021/acs.jcim.0c00031

## Ice Ih and sII census

Expected output:
`julia hexagonal 128 rings6 256 clathrate 136 rings5 144`.

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "core_counts.jl"), String) * "```")
```

## The GenIce sI cell

Expected output: `julia example ok`.

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "minimal_julia.jl"), String) * "```")
```

## Science tutorials on the C API

The interface and nucleus layer stacks and the clathrate cage counts,
called through `libseams` with `ccall` and no package beyond `Libdl`.

Expected output includes:

- `interface hexagonal 352 water 434 interfacial 49 cubic 1`
- `nucleus cubic 47 hexagonal 62 water 3589 interfacial 240`
- `cages sII 512 16`
- `cages sH 51268 4`

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "science_tutorials.jl"), String) * "```")
```
