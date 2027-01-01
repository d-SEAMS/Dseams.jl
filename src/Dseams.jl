# Copyright (c) d-SEAMS developers
"""
    Dseams

Julia front for the d-SEAMS engine. Calls `libseams_lang` with `ccall`.

The library comes from `libseams_jll`. A local build is used instead when
the `SEAMS_LANG_LIB` environment variable or the `libseams_lang`
preference names it; see [`Dseams.library_path`](@ref) for the order and
[`Dseams.set_library!`](@ref) for the preference.

CxxWrap is not required. Ice Ih (`data/ice1h.lammpstrj`, every
atom) is 128 hexagonal waters and 256 primitive six-rings.

The C API names re-exported here call `libseams` through
[`Dseams.capi_library_path`](@ref) and are System, seams_system_count, seams_system_read,
seams_chill, seams_steinhardt, seams_cages,
seams_signature_cages, seams_neighbours_knn, seams_rdf, seams_running_cn,
seams_coordination, seams_hbonds, seams_density_axis, seams_fingerprint,
seams_contact_pairs, seams_domains, seams_prisms, seams_monolayer,
seams_rings_vertices, seams_site_table, SeamsError, ChillPlus,
RingHistogram, CageScore, SteinhardtOrder, SignatureCages, and Q4Q6.
"""
module Dseams

using Libdl
using Preferences: load_preference, set_preferences!, delete_preferences!

export Frame, nop, nframes, read_frame, has_chemfiles, has_readcon, features, neighbour_pairs, chill_plus, cages, primitive_rings, steinhardt, signature_cages, symmetry, jump_tau90, q4_q6

const DATA = normpath(joinpath(@__DIR__, "..", "data"))

"""
    example_path(name)

Path of a trajectory shipped with the package. `ice1h.lammpstrj` is a
128-molecule ice Ih cell, `exampleTraj.lammpstrj` a TIP4P/ice frame and
`nucleation_f1.lammpstrj` a frame of an mW nucleation run.
"""
function example_path(name::AbstractString)
    for directory in (DATA, normpath(joinpath(@__DIR__, "..", "examples")))
        path = joinpath(directory, name)
        isfile(path) && return path
    end
    error("no example named $(repr(name)); see readdir(Dseams.DATA) and examples/")
end

"""
    ice_ih_path()

Path of the Ice Ih example, `example_path("ice1h.lammpstrj")`.
"""
ice_ih_path() = example_path("ice1h.lammpstrj")

export System, seams_system_count, seams_system_read, seams_chill, seams_steinhardt, seams_cages, seams_signature_cages
export seams_neighbours_knn, seams_rdf, seams_running_cn, seams_coordination, seams_hbonds
export DirectedHbond, HbondLifetime, seams_directed_hbonds, seams_hbond_lifetime_push!, seams_hbond_lifetime_curve, seams_hbond_lifetime_fit
export seams_voronoi
export seams_soap
export seams_density_axis, seams_fingerprint, seams_contact_pairs, seams_domains, seams_prisms
export seams_monolayer, seams_rings_vertices, seams_site_table
export SeamsError, ChillPlus, RingHistogram, CageScore, SteinhardtOrder, SignatureCages, Q4Q6

const ICE_NAMES = (
    "cubic",
    "hexagonal",
    "water",
    "interfacial",
    "clathrate",
    "interClathrate",
    "unclassified",
    "reCubic",
    "reHex",
)

const _JLL = Base.PkgId(Base.UUID("7f1e8526-9a03-57ab-a5c6-46114804ed15"), "libseams_jll")

# The JLL is loaded only when no local build is named. Loading both would
# put two libyodaLib with one soname in the process. The answer is nothing
# where the JLL has no build.
function _jll_library(product::Symbol)
    jll = Base.require(_JLL)
    Base.invokelatest(jll.is_available) || return nothing
    Base.invokelatest(getproperty, jll, product)
end

const _NO_JLL_BUILD = "libseams_jll has no build for $(Sys.MACHINE)"
const _NAME_A_BUILD =
    "Build seams-core and name its libseams_lang with Dseams.set_library!(path) or SEAMS_LANG_LIB."

# The lookups below answer with a library, what named it, and what to do when
# it does not open. A wrong setting is not passed over for a later one.

# The local build that a setting names, or nothing.
function _local_language_library()
    path = get(ENV, "SEAMS_LANG_LIB", "")
    isempty(path) || return path, "SEAMS_LANG_LIB", "Correct it, or unset it to use libseams_jll."
    path = load_preference(@__MODULE__, "libseams_lang", "")
    isempty(path) || return path, "the libseams_lang preference",
        "Correct it with Dseams.set_library!(path), or use libseams_jll again with Dseams.set_library!(nothing)."
    return nothing
end

function _language_library()
    named = _local_language_library()
    named === nothing || return named
    path = _jll_library(:libseams_lang_path)
    path === nothing || return path, "libseams_jll", _NAME_A_BUILD
    return "libseams_lang",
        "the loader path (SEAMS_LANG_LIB and the libseams_lang preference are not set, and $(_NO_JLL_BUILD))",
        _NAME_A_BUILD
end

"""
    library_path()

The `libseams_lang` that Dseams opens, which is the first of

1. `ENV["SEAMS_LANG_LIB"]`,
2. the `libseams_lang` preference, see [`Dseams.set_library!`](@ref),
3. the one in `libseams_jll`, where that has a build for this platform,
4. `"libseams_lang"` on the loader path.

The first call into the engine opens it. When it does not open, the error
names the setting it came from, the loader's reason and what to do. A
setting that names no library is an error and does not fall through to the
next one.
"""
library_path() = first(_language_library())

function _capi_library()
    path = get(ENV, "SEAMS_LIB", "")
    isempty(path) || return path, "SEAMS_LIB", "Correct it, or unset it."
    named = _local_language_library()
    named === nothing || return "libseams",
        "the loader path ($(named[2]) names a local engine, and SEAMS_LIB is not set)",
        "Set SEAMS_LIB to the libseams of the same build."
    path = _jll_library(:libseams_path)
    path === nothing || return path, "libseams_jll", "Build seams-core and name its libseams in SEAMS_LIB."
    return "libseams", "the loader path (SEAMS_LIB is not set, and $(_NO_JLL_BUILD))",
        "Build seams-core and name its libseams in SEAMS_LIB."
end

"""
    capi_library_path()

The `libseams` behind the re-exported C API: `ENV["SEAMS_LIB"]`, else the
one in `libseams_jll`, else `"libseams"` on the loader path. When
`SEAMS_LANG_LIB` or the `libseams_lang` preference names a local engine,
`libseams_jll` is not used, so `SEAMS_LIB` names the `libseams` of the same
build. It is opened, and fails, as in [`Dseams.library_path`](@ref).
"""
capi_library_path() = first(_capi_library())

"""
    set_library!(path)
    set_library!(nothing)

Use the `libseams_lang` at `path` (for instance `build/bindings` of a
seams-core checkout) instead of the one in `libseams_jll`, or go back to
the JLL with `nothing`. Stored in `LocalPreferences.toml` of the active
project; restart Julia to take effect.
"""
function set_library!(path::AbstractString)
    isfile(path) || error("no file at $(repr(path))")
    set_preferences!(@__MODULE__, "libseams_lang" => abspath(path); force = true)
    @info "Dseams will use $(abspath(path)) after a restart"
end

function set_library!(::Nothing)
    delete_preferences!(@__MODULE__, "libseams_lang"; force = true)
    @info "Dseams will use libseams_jll after a restart"
end

# Julia 1.13 rejects a runtime library name inside ccall. The handle is
# opened once and each symbol pointer is cached after the first lookup.
const _dl = Ref{Ptr{Cvoid}}(C_NULL)
const _syms_lock = ReentrantLock()
const _syms = Dict{Symbol,Ptr{Cvoid}}()

function _so()
    if _dl[] == C_NULL
        lock(_syms_lock) do
            if _dl[] == C_NULL
                empty!(_syms)
                _dl[] = _open_library(_language_library()...)
            end
        end
    end
    _dl[]
end

function _sym(name::Symbol)
    ptr = get(_syms, name, C_NULL)
    ptr != C_NULL && return ptr
    lock(_syms_lock) do
        get!(_syms, name) do
            dlsym(_so(), name)
        end
    end
end

"""
    engine_version()

Version of the engine behind the loaded `libseams_lang`.

```jldoctest
julia> using Dseams

julia> VersionNumber(Dseams.engine_version()) >= v"2.14.0"
true
```
"""
engine_version() = unsafe_string(ccall(_sym(:seams_lang_version), Ptr{Cchar}, ()))

_need_file(path) = isfile(path) || error("no trajectory at $(repr(path))")

function _check(code::Integer)
    code == 0 && return
    err = unsafe_string(ccall(_sym(:seams_last_error), Ptr{Cchar}, ()))
    isempty(err) && (err = "dseams call failed")
    throw(SeamsError(err))
end

const _CHEMFILES_EXTENSIONS = ("pdb", "gro", "dcd", "xtc", "trr", "cif", "mmcif", "mol2", "nc")
const _FEATURES_LOCK = ReentrantLock()
const _FEATURES = Ref{Union{Nothing,NamedTuple{(:chemfiles, :readcon),Tuple{Bool,Bool}}}}(nothing)

function _probe_features()
    so = _so()
    sym_chem = dlsym(so, :seams_lang_has_chemfiles; throw_error = false)
    sym_con = dlsym(so, :seams_lang_has_readcon; throw_error = false)
    if sym_chem !== nothing && sym_con !== nothing
        return (
            chemfiles = ccall(sym_chem, Cint, ()) != 0,
            readcon = ccall(sym_con, Cint, ()) != 0,
        )
    end
    dir = mktempdir()
    try
        chem = if sym_chem !== nothing
            ccall(sym_chem, Cint, ()) != 0
        else
            cif = joinpath(dir, "probe.cif")
            write(
                cif,
                "data_probe\n" *
                "_cell_length_a 10.0\n_cell_length_b 10.0\n_cell_length_c 10.0\n" *
                "_cell_angle_alpha 90.0\n_cell_angle_beta 90.0\n_cell_angle_gamma 90.0\n" *
                "loop_\n_atom_site_label\n_atom_site_type_symbol\n" *
                "_atom_site_Cartn_x\n_atom_site_Cartn_y\n_atom_site_Cartn_z\n" *
                "O1 O 1.0 1.0 1.0\n",
            )
            ccall(dlsym(so, :seams_path_nframes), Cint, (Cstring,), cif) > 0
        end
        con = if sym_con !== nothing
            ccall(sym_con, Cint, ()) != 0
        else
            con_path = joinpath(dir, "probe.con")
            write(
                con_path,
                "Random Number Seed\n{\"con_spec_version\":2}\n" *
                "10.0 10.0 10.0\n90.0 90.0 90.0\n0 0\n1 0 1\n1\n1\n16.0\nO\n" *
                "Coordinates of Component 1\n 1.0 1.0 1.0 0 0\n",
            )
            ptr = ccall(dlsym(so, :seams_frame_read), Ptr{Cvoid}, (Cstring, Cint, Cint), con_path, 1, -1)
            if ptr != C_NULL
                ccall(dlsym(so, :seams_frame_free), Cvoid, (Ptr{Cvoid},), ptr)
                true
            else
                false
            end
        end
        return (chemfiles = chem, readcon = con)
    finally
        rm(dir; recursive = true, force = true)
    end
end

"""
    features()

Optional reader backends supported by the loaded `libseams_lang`, returned as
`(chemfiles = Bool, readcon = Bool)`.

```jldoctest
julia> using Dseams

julia> keys(features()) == (:chemfiles, :readcon)
true
```
"""
function features()
    lock(_FEATURES_LOCK) do
        cached = _FEATURES[]
        if cached === nothing
            cached = _probe_features()
            _FEATURES[] = cached
        end
        cached
    end
end

"""
    has_chemfiles()

`true` when the loaded engine was built with chemfiles support (PDB, GRO, DCD,
CIF, and related trajectory formats), `false` when only the native LAMMPS and
XYZ readers are built in.

```jldoctest
julia> using Dseams

julia> has_chemfiles() isa Bool
true
```
"""
has_chemfiles() = features().chemfiles

"""
    has_readcon()

`true` when the loaded engine was built with `readcon-core` support for `.con`
trajectories, `false` otherwise.

```jldoctest
julia> using Dseams

julia> has_readcon() isa Bool
true
```
"""
has_readcon() = features().readcon

"""
    Frame

One frame from `libseams_lang`. The finalizer calls `seams_frame_free`.
Do not use `ptr` after the frame is finalized.
"""
mutable struct Frame
    ptr::Ptr{Cvoid}
    function Frame(ptr::Ptr{Cvoid})
        ptr == C_NULL && error("null frame")
        frame = new(ptr)
        finalizer(frame) do f
            f.ptr == C_NULL && return
            ccall(_sym(:seams_frame_free), Cvoid, (Ptr{Cvoid},), f.ptr)
            f.ptr = C_NULL
        end
        frame
    end
end

"""One frame. `ptr` is owned by the finalizer, which calls `seams_frame_free`."""
function Base.show(io::IO, frame::Frame)
    n = frame.ptr == C_NULL ? 0 : nop(frame)
    print(io, "Frame(", n, " atoms)")
end

"""CHILL+ labels, per-atom names, and the nine-label histogram."""
struct ChillPlus
    labels::Vector{Int32}
    names::Vector{String}
    counts::Dict{String,Int}
end

function Base.show(io::IO, ice::ChillPlus)
    water = get(ice.counts, "water", 0)
    print(io, "ChillPlus(", length(ice.labels), " atoms, water ", water, ")")
end

"""Hexagonal and double-diamond membership. The four counts are disjoint."""
struct CageScore
    cage::Vector{Int32}
    n_ih::Int
    n_ic::Int
    n_water::Int
    n_both::Int
end

function Base.show(io::IO, found::CageScore)
    print(io, "CageScore(hex ", found.n_ih, ", cubic ", found.n_ic, ", both ", found.n_both, ", water ", found.n_water, ")")
end

"""
Primitive-ring histogram. `counts` holds the sizes that occur, and
`hist[size]` is the number of rings of that size, 0 for a size that does
not occur. An empty frame, or one with no ring, gives an empty `counts`.
"""
struct RingHistogram
    counts::Dict{Int,Int}
end

Base.getindex(hist::RingHistogram, size::Integer) = get(hist.counts, Int(size), 0)

function Base.show(io::IO, hist::RingHistogram)
    print(io, "RingHistogram(")
    join(io, ["$(k)=>$(v)" for (k, v) in sort!(collect(hist.counts))], ", ")
    print(io, ")")
end

"""Local Steinhardt `ql` and the Lechner-Dellago `qlbar`."""
struct SteinhardtOrder
    ql::Vector{Float64}
    qlbar::Vector{Float64}
end

function Base.show(io::IO, order::SteinhardtOrder)
    print(io, "SteinhardtOrder(n=", length(order.ql), ")")
end

"""Closed cages of one ring census."""
struct SignatureCages
    cages::Int
    atoms::Int
end

function Base.show(io::IO, sig::SignatureCages)
    print(io, "SignatureCages(", sig.cages, " cages, ", sig.atoms, " atoms)")
end

"""Local and averaged q4 and q6."""
struct Q4Q6
    q4::Vector{Float64}
    q6::Vector{Float64}
    q4bar::Vector{Float64}
    q6bar::Vector{Float64}
end

function Base.show(io::IO, order::Q4Q6)
    print(io, "Q4Q6(n=", length(order.q6), ")")
end

"""
    nframes(path)

Number of frames in a trajectory. Native LAMMPS dumps and XYZ files are always
supported; PDB, GRO, and other chemfiles formats are counted when
[`has_chemfiles`](@ref) is `true`.
"""
function nframes(path::AbstractString)
    _need_file(path)
    n = ccall(_sym(:seams_path_nframes), Cint, (Cstring,), path)
    n < 0 && _check(1)
    Int(n)
end

"""
    read_frame(path; frame=1, type=0)

Read one frame. Native LAMMPS trajectory dumps and XYZ files are always
supported; PDB, GRO, DCD, and CIF require [`has_chemfiles`](@ref), and `.con`
files require [`has_readcon`](@ref). `frame` is 1-based. `type = 0` guesses
oxygen. A positive type keeps that species. A negative type keeps every atom.

A frame that holds no atoms, or none of the kept `type`, is a valid frame
with `nop(frame) == 0`, and every analysis accepts it. A `frame` below 1,
or past the last one in the file, throws [`SeamsError`](@ref); neither
gives an empty frame.
"""
function read_frame(path::AbstractString; frame::Integer = 1, type::Integer = 0)
    _need_file(path)
    frame >= 1 || throw(SeamsError("frame index starts at 1, got $(frame)"))
    ext = lowercase(lstrip(splitext(path)[2], '.'))
    if ext in _CHEMFILES_EXTENSIONS && !has_chemfiles()
        throw(SeamsError("chemfiles is not in this build; $(uppercase(ext)) input needs it"))
    end
    # The engine answers a frame past the end of a LAMMPS dump with an empty
    # frame, which a zero-atom frame in the file also is, and a later
    # nframes of that file then counts the frame that was asked for. A count
    # of 0 is a format the engine does not count, such as .con.
    count = nframes(path)
    count == 0 || frame <= count || throw(SeamsError("frame $(frame) is past the last frame in this file"))
    ptr = ccall(
        _sym(:seams_frame_read),
        Ptr{Cvoid},
        (Cstring, Cint, Cint),
        path,
        frame,
        type,
    )
    ptr == C_NULL && _check(1)
    Frame(ptr)
end

"""
    nop(frame)

Number of atoms in `frame`.
"""
nop(frame::Frame) = Int(ccall(_sym(:seams_frame_nop), Cint, (Ptr{Cvoid},), frame.ptr))

"""
    chill_plus(frame; cutoff = 3.5, type = 0, graph = "cutoff")

CHILL+ labels. `graph = "cutoff"` (the default) bonds every pair closer
than `cutoff`. `graph = "mutual"` bonds the mutual four nearest
neighbours; `cutoff + 1.5` only sizes the search cells and does not bound
a bond, so an atom with no neighbour within `cutoff` can still be bonded.
A frame with no atoms gives empty `labels` and `names` and nine zero counts.
"""
function chill_plus(frame::Frame; cutoff::Real = 3.5, type::Integer = 0, graph::AbstractString = "cutoff")
    n = nop(frame)
    labels = Vector{Cint}(undef, n)
    counts = Vector{Cint}(undef, 9)
    code = ccall(
        _sym(:seams_frame_chill_plus),
        Cint,
        (Ptr{Cvoid}, Cdouble, Cint, Cstring, Ptr{Cint}, Ptr{Cint}),
        frame.ptr,
        cutoff,
        type,
        graph,
        labels,
        counts,
    )
    _check(code)
    names = [ICE_NAMES[Int(label) + 1] for label in labels]
    histogram = Dict(ICE_NAMES[i] => Int(counts[i]) for i in 1:9)
    ChillPlus(labels, names, histogram)
end

"""
    chill_plus(path; frame=1, type=0, cutoff=3.5, graph="cutoff")

Read `path` and label it. `type` is the trajectory filter, not the
CHILL+ species filter.
"""
function chill_plus(path::AbstractString; frame::Integer=1, type::Integer=0, cutoff::Real=3.5, graph::AbstractString="cutoff")
    chill_plus(read_frame(path; frame=frame, type=type); cutoff=cutoff, graph=graph)
end

"""
    cages(frame; cutoff=3.5, type=0, k=4, graph="seeded")

Hexagonal and double-diamond membership. `cage` is 0 water, 1 hexagonal
only, 2 double-diamond only, 3 both. The four counts are disjoint and
match `seams cages`. `cutoff` is angstrom. A frame with no atoms gives an
empty `cage` and four zero counts.
"""
function cages(frame::Frame; cutoff::Real = 3.5, type::Integer = 0, k::Integer = 4, graph::AbstractString = "seeded")
    n = nop(frame)
    per = Vector{Cint}(undef, n)
    n_hex = Ref{Cint}(0)
    n_cubic = Ref{Cint}(0)
    n_water = Ref{Cint}(0)
    n_both = Ref{Cint}(0)
    code = ccall(
        _sym(:seams_frame_cages),
        Cint,
        (Ptr{Cvoid}, Cdouble, Cint, Cint, Cstring, Cint, Ptr{Cint}, Ptr{Cint}, Ptr{Cint}, Ptr{Cint}, Ptr{Cint}),
        frame.ptr,
        cutoff,
        type,
        k,
        graph,
        0,
        per,
        n_hex,
        n_cubic,
        n_water,
        n_both,
    )
    _check(code)
    # Disjoint counters, the same four numbers `seams cages` prints.
    # cage is 0 water, 1 hexagonal only, 2 double-diamond only, 3 both.
    CageScore(per, Int(n_hex[]), Int(n_cubic[]), Int(n_water[]), Int(n_both[]))
end

"""
    neighbour_pairs(frame; cutoff=3.5, type=0, graph="cutoff")

Directed pairs in the neighbour list. The self entry is omitted. A frame
with no atoms, or no pair within `cutoff`, has 0 pairs. `graph = "mutual"`
is the four nearest neighbours and is not bounded by `cutoff`.
"""
function neighbour_pairs(frame::Frame; cutoff::Real = 3.5, type::Integer = 0, graph::AbstractString = "cutoff")
    code = ccall(
        _sym(:seams_frame_neighbours),
        Cint,
        (Ptr{Cvoid}, Cdouble, Cint, Cstring),
        frame.ptr,
        Cdouble(cutoff),
        Cint(type),
        graph,
    )
    _check(code)
    Int(ccall(_sym(:seams_frame_neighbour_pairs), Cint, (Ptr{Cvoid},), frame.ptr))
end

"""
    primitive_rings(frame; cutoff=3.5, type=0, graph="mutual", max_depth=6)

Histogram of primitive rings. Index with the ring size: `rings[6]`, which
is 0 when there is no such ring. `max_depth` is at least 3, else
[`SeamsError`](@ref). A frame with no atoms or no ring gives an empty
histogram.
"""
function primitive_rings(frame::Frame; cutoff::Real = 3.5, type::Integer = 0, graph::AbstractString = "mutual", max_depth::Integer = 6)
    counts = zeros(Cint, max_depth + 1)
    code = ccall(
        _sym(:seams_frame_rings),
        Cint,
        (Ptr{Cvoid}, Cdouble, Cint, Cstring, Cint, Ptr{Cint}, Cint),
        frame.ptr,
        cutoff,
        type,
        graph,
        max_depth,
        counts,
        length(counts),
    )
    _check(code)
    RingHistogram(Dict(size => Int(counts[size + 1]) for size in 3:max_depth if counts[size + 1] != 0))
end

"""
    steinhardt(frame, order_l; cutoff=3.5, type=0, graph=nothing)

Local Steinhardt parameter. `order_l` is 3, 4, 6, 8, or 12, and any other
degree throws [`SeamsError`](@ref). Omitting `graph` uses the cutoff shell.
`"mutual"` is the four nearest neighbours, not bounded by `cutoff`. An
atom with an empty shell has `ql` and `qlbar` equal to 0, and a frame with
no atoms gives empty vectors.
"""
function steinhardt(frame::Frame, order_l::Integer; cutoff::Real = 3.5, type::Integer = 0, graph::Union{Nothing,AbstractString} = nothing)
    order_l in (3, 4, 6, 8, 12) || throw(SeamsError("order is 3, 4, 6, 8, or 12, got $(order_l)"))
    n = nop(frame)
    ql = Vector{Cdouble}(undef, n)
    qlbar = Vector{Cdouble}(undef, n)
    # No graph argument is the cutoff shell. A name selects that graph.
    code = if graph === nothing
        ccall(
            _sym(:seams_frame_steinhardt),
            Cint,
            (Ptr{Cvoid}, Cdouble, Cint, Cint, Ptr{Cdouble}, Ptr{Cdouble}),
            frame.ptr,
            cutoff,
            type,
            order_l,
            ql,
            qlbar,
        )
    else
        ccall(
            _sym(:seams_frame_steinhardt_graph),
            Cint,
            (Ptr{Cvoid}, Cdouble, Cint, Cint, Cstring, Ptr{Cdouble}, Ptr{Cdouble}),
            frame.ptr,
            cutoff,
            type,
            order_l,
            graph,
            ql,
            qlbar,
        )
    end
    _check(code)
    SteinhardtOrder(ql, qlbar)
end

"""
    signature_cages(frame, spec; cutoff=3.5, type=0, graph="cutoff")

Closed cages whose ring census matches `spec`, for example `"512"`. A frame
with no atoms or no closed cage has 0 cages and 0 atoms.
"""
function signature_cages(frame::Frame, spec::AbstractString; cutoff::Real = 3.5, type::Integer = 0, graph::AbstractString = "cutoff")
    n_cages = Ref{Cint}(0)
    n_atoms = Ref{Cint}(0)
    code = ccall(
        _sym(:seams_frame_signature),
        Cint,
        (Ptr{Cvoid}, Cdouble, Cint, Cstring, Cstring, Ptr{Cint}, Ptr{Cint}),
        frame.ptr,
        cutoff,
        type,
        graph,
        spec,
        n_cages,
        n_atoms,
    )
    _check(code)
    SignatureCages(Int(n_cages[]), Int(n_atoms[]))
end

"""
    jump_tau90(first, second, dt=1.0; oxygen_type=1, hydrogen_type=2)

Time for an H-H vector to rotate 90 degrees between two frames.
Returns `dt` when any water rotates that far, and `NaN` otherwise: when
none does, when a frame has no water, or when `dt` is not positive.
"""
function jump_tau90(first::Frame, second::Frame, dt::Real = 1.0; oxygen_type::Integer = 1, hydrogen_type::Integer = 2)
    tau = Ref{Cdouble}(0.0)
    code = ccall(
        _sym(:seams_frames_jump_tau90),
        Cint,
        (Ptr{Cvoid}, Ptr{Cvoid}, Cdouble, Cint, Cint, Ptr{Cdouble}),
        first.ptr,
        second.ptr,
        dt,
        oxygen_type,
        hydrogen_type,
        tau,
    )
    _check(code)
    tau[]
end

"""
    symmetry(frame; shell_rmsd=0.12)

Per-atom shell label. 0 is ice Ih, 1 is ice Ic, 2 is stacking disorder,
and -1 is anything else, which includes an atom with no neighbours. A frame
with no atoms gives an empty vector.
"""
function symmetry(frame::Frame; shell_rmsd::Real = 0.12)
    n = nop(frame)
    labels = Vector{Cint}(undef, n)
    code = ccall(
        _sym(:seams_frame_symmetry),
        Cint,
        (Ptr{Cvoid}, Cdouble, Ptr{Cint}),
        frame.ptr,
        shell_rmsd,
        labels,
    )
    _check(code)
    labels
end

"""
    q4_q6(frame; cutoff=3.5, type=0)

Local and Lechner-Dellago q4 and q6 on the cutoff shell. `cutoff` is angstrom.
An atom with an empty shell has 0 for all four values, and a frame with no
atoms gives empty vectors.
"""
function q4_q6(frame::Frame; cutoff::Real = 3.5, type::Integer = 0)
    n = nop(frame)
    q4 = Vector{Cdouble}(undef, n)
    q6 = Vector{Cdouble}(undef, n)
    q4bar = Vector{Cdouble}(undef, n)
    q6bar = Vector{Cdouble}(undef, n)
    code = ccall(
        _sym(:seams_frame_q4_q6),
        Cint,
        (Ptr{Cvoid}, Cdouble, Cint, Ptr{Cdouble}, Ptr{Cdouble}, Ptr{Cdouble}, Ptr{Cdouble}),
        frame.ptr,
        cutoff,
        type,
        q4,
        q6,
        q4bar,
        q6bar,
    )
    _check(code)
    Q4Q6(q4, q6, q4bar, q6bar)
end

# lib/Seams/src/capi.jl is the same file; test/runtests.jl checks that the
# two copies agree.
include("capi.jl")

end
