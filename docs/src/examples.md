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

## Neighbours, rings and `CHILL+`

`neighbour_pairs`, `primitive_rings`, and `chill_plus` on ice Ih. The
ring dictionary omits empty sizes, so the printed histogram asks for each
size from 0 through 6. Every seams-core language example prints the same
line, `pairs 512 rings 0 0 0 0 0 0 256 chill 0 128 0 0 0 0 0 0 0`.

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "lang_tasks.jl"), String) * "```")
```

## `CHILL+` and q4/q6 on the TIP4P/ice frame

Expected output: `julia api ok`.

```@eval
import Markdown, Dseams
Markdown.parse("```julia\n" * read(joinpath(pkgdir(Dseams), "examples", "julia_api.jl"), String) * "```")
```

## Hydrogen-bond geometry and lifetimes

Use the mixed TIP4P example included in the package. Oxygen is LAMMPS
type 2 and hydrogen is type 1 in this file. A `System` stores one frame.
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
The default cutoffs are 3.5 A between oxygens, 2.42 A between hydrogen and
acceptor, and 30 degrees for the angle.
### Identify individual bonds

The [d-SEAMS methods][dseams-paper] distinguish a count from the
identities of the individual bonds. Load all atom species and select
donor and acceptor types independently. The small dimer example contains
two waters with non-consecutive atom IDs; only one directed bond meets
the default geometry.

```jldoctest
julia> using Dseams

julia> dimer = seams_system_read(System(), Dseams.example_path("water-dimer.lammpstrj"));

julia> edges = seams_directed_hbonds(dimer, [2], [2]; hydrogen_type=1);

julia> bond = only(edges);

julia> (bond.donor, bond.hydrogen, bond.acceptor)
(11, 12, 21)
```

Each edge also has `d_DA` (donor-acceptor), `d_AH` (acceptor-hydrogen)
and `angle` (acceptor-first; zero degrees is linear). In a mixed
trajectory, changing the acceptor type set allows water-framework
bonds to be measured separately from water-water bonds.

### Measure lifetimes

A lifetime calculation follows persistent donor and acceptor IDs
through equally spaced saved frames. Set `dt` to the saved-frame
interval rather than the integration step. An empty frame must still be
pushed. Repeated hydrogen atoms on the same donor-acceptor pair count
once per frame.

This synthetic sequence of saved frames has the hydrogen bond present at 0 ps,
absent at 0.5 ps, and present at 1 ps.

```jldoctest
julia> using Dseams

julia> dimer = seams_system_read(System(), Dseams.example_path("water-dimer.lammpstrj"));

julia> edges = seams_directed_hbonds(dimer, [2], [2]; hydrogen_type=1);

julia> lifetime = HbondLifetime(2, 0.5);

julia> seams_hbond_lifetime_push!(lifetime, edges);

julia> seams_hbond_lifetime_push!(lifetime, empty(edges));

julia> seams_hbond_lifetime_push!(lifetime, edges);

julia> curve = seams_hbond_lifetime_curve(lifetime);

julia> Tuple(curve.lag_time)
(0.0, 0.5, 1.0)

julia> Tuple(curve.intermittent)
(1.0, 0.0, 1.0)

julia> Tuple(curve.continuous)
(1.0, 0.0, 0.0)
```

![Intermittent and continuous hydrogen-bond curves for a bond that breaks and reforms](assets/hbond-break-return.svg)

The intermittent correlation allows reforming pairs. Continuous
survival requires the pair to remain present at every saved frame.
The intermittent curve therefore recovers at 1 ps, while continuous
survival remains zero. The `n_origins` field counts the origin frames
that fit at each lag. Breaks faster than the saved-frame spacing fall
below temporal resolution.

For a trajectory saved every 0.5 ps, the following loop measures
correlations out to 10 ps. Replace the file name and species IDs with
those of your own trajectory.

```julia
path = "trajectory.lammpstrj"
frame = System()
lifetime = HbondLifetime(20, 0.5)
for i in 1:nframes(path)
    seams_system_read(frame, path, i, -1)
    edges = seams_directed_hbonds(frame, [2], [2]; hydrogen_type=1)
    seams_hbond_lifetime_push!(lifetime, edges)
end
curve = seams_hbond_lifetime_curve(lifetime)
fit = seams_hbond_lifetime_fit(lifetime)
close(lifetime)
```

`seams_hbond_lifetime_fit(lifetime; t_start=0.0, t_end=0.0)` returns integrated
and single-exponential relaxation times `(; tau_c_int, tau_c_exp, tau_s_int,
tau_s_exp)` for the intermittent `C_HB(t)` and continuous `S_HB(t)` curves.

## Periodic cell tessellation geometry

The ordinary Voronoi cell contains the positions closest to a site.
The [d-SEAMS methods][dseams-paper] construct certified periodic cells
with image-resolved faces. The [`VORO++` paper](https://doi.org/10.1063/1.3215722)
describes the reference periodic construction.

A one-site 3 A cube fills exactly one cell.

```jldoctest
julia> using Dseams

julia> sys = seams_system_read(System(), Dseams.example_path("voronoi-one.lammpstrj"));

julia> cells = seams_voronoi(sys);

julia> (round(only(cells.volumes); digits=8), round(only(cells.surface_areas); digits=8))
(27.0, 54.0)

julia> length(cells.face_areas)
6

julia> all(cells.neighbours .== 1)
true
```

![One-site periodic cube showing the cell and its six translated neighbours](assets/voronoi-one-site.svg)

Each face touches a translated image of the same generator.
The columns of `shifts` are lattice image triples. The one-based
`neighbours` are indices into the input frame, whereas
`site_offsets` and `face_offsets` count faces and vertices from zero.
To obtain one cell's first face and its Cartesian vertex displacements:

```jldoctest
julia> using Dseams

julia> sys = seams_system_read(System(), Dseams.example_path("voronoi-one.lammpstrj"));

julia> cells = seams_voronoi(sys);

julia> face = Int(cells.site_offsets[1]) + 1;

julia> start = Int(cells.face_offsets[face]) + 1;

julia> stop = Int(cells.face_offsets[face + 1]);

julia> size(cells.vertex_offsets[:, start:stop])
(3, 4)
```

The vertices are displacements from the generator site in `angstrom`.
The engine expands its search until the geometry is certified. A zero
seed radius estimates the starting search radius from the site density.
For a water-filled pore, include the framework sites if they should
bound the water cells, then select the water generator rows. The
inverse cell volume measures local packing rather than phase identity.

## Measure the first oxygen shell in ice Ih

The packaged ice Ih frame contains 128 oxygen sites of LAMMPS type 1.
Read those sites into a `System` before computing the radial distribution
function (RDF) with the [d-SEAMS methods][dseams-paper]. The RDF `g` is
dimensionless. It compares the number of neighbours in each shell with the
number expected from the box-average density.

Use a range of 5 A and 50 bins. The RDF reports bin centres in `r`.
The running coordination counts neighbours within the outer edge of
each corresponding bin. Here bin 35 ends at 3.5 A, the first-shell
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
