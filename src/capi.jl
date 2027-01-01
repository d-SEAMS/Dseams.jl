# Copyright (c) d-SEAMS developers
# ccall layer over include/seams.h. Included inside Seams and Dseams.

using Libdl

"""A failed `libseams` call. `message` is the text from `seams_handle_error`."""
struct SeamsError <: Exception
    message::String
end

Base.showerror(io::IO, err::SeamsError) = print(io, err.message)

# Open a library of the engine. `named_by` is the setting or the package that
# gave `path`, and `remedy` what to do when it does not open.
function _open_library(path::AbstractString, named_by::AbstractString, remedy::AbstractString)
    try
        return dlopen(path)
    catch err
        err isa ErrorException || rethrow()
        error("the d-SEAMS engine did not open. $(repr(path)) comes from $(named_by).\n$(err.msg)\n$(remedy)")
    end
end

const _seams_dl = Ref{Ptr{Cvoid}}(C_NULL)
const _seams_syms_lock = ReentrantLock()
const _seams_syms = Dict{Symbol,Ptr{Cvoid}}()

function _seams_so()
    if _seams_dl[] == C_NULL
        lock(_seams_syms_lock) do
            if _seams_dl[] == C_NULL
                empty!(_seams_syms)
                _seams_dl[] = _open_library(_capi_library()...)
            end
        end
    end
    _seams_dl[]
end

function _seams_sym(name::Symbol)
    ptr = get(_seams_syms, name, C_NULL)
    ptr != C_NULL && return ptr
    lock(_seams_syms_lock) do
        get!(_seams_syms, name) do
            dlsym(_seams_so(), name)
        end
    end
end

function _seams_check(code::Integer, handle::Ptr{Cvoid}=C_NULL)
    code == 0 && return
    err = unsafe_string(ccall(_seams_sym(:seams_handle_error), Ptr{Cchar}, (Ptr{Cvoid},), handle))
    if isempty(err)
        err = unsafe_string(ccall(_seams_sym(:seams_status_string), Ptr{Cchar}, (Cint,), Cint(code)))
    end
    throw(SeamsError(isempty(err) ? "dseams call failed" : err))
end

"""
    System()

One frame from `seams_system_create`. The finalizer calls `seams_system_destroy`.
Neighbour, ring, and cage handles copied out of it stay valid after `System` is freed.

A `System` that has not read a frame holds no atoms: `seams_system_count`
is 0 and every analysis throws [`SeamsError`](@ref).
"""
mutable struct System
    ptr::Ptr{Cvoid}
    function System()
        ptr = ccall(_seams_sym(:seams_system_create), Ptr{Cvoid}, ())
        ptr == C_NULL && throw(SeamsError("null system"))
        sys = new(ptr)
        finalizer(sys) do s
            s.ptr == C_NULL && return
            ccall(_seams_sym(:seams_system_destroy), Cvoid, (Ptr{Cvoid},), s.ptr)
            s.ptr = C_NULL
        end
        return sys
    end
end

function Base.show(io::IO, sys::System)
    n = sys.ptr == C_NULL ? 0 : seams_system_count(sys)
    print(io, "System(", n, " atoms)")
end

"""
    seams_system_count(sys)

Atom count stored on `sys`, or 0 when the handle is empty.
"""
function seams_system_count(sys::System)
    Int(ccall(_seams_sym(:seams_system_count), Cint, (Ptr{Cvoid},), sys.ptr))
end

function _count(sys::System)
    seams_system_count(sys)
end

"""
    seams_system_read(sys, path, frame=1, type_filter=-1)

Read one frame into `sys`. `frame` is 1-based. A negative filter keeps every atom.
The previous frame is kept when the call throws [`SeamsError`](@ref). A frame
with no atoms, or none of the kept type, is an error, not an empty `System`.
"""
function seams_system_read(sys::System, path::AbstractString, frame::Integer=1, type_filter::Integer=-1)
    _seams_check(ccall(_seams_sym(:seams_system_read), Cint,
                       (Ptr{Cvoid}, Cstring, Cint, Cint),
                       sys.ptr, path, frame, type_filter), sys.ptr)
    return sys
end

"""
    seams_chill(sys; cutoff=3.5, type=0, graph=0, rule=0)

Original CHILL labels and nine population counts. `cutoff` is angstrom.
`graph` 0 is cutoff, 1 is mutual. `rule` 0 is published, 1 is OVITO.
"""
function seams_chill(sys::System; cutoff::Real=3.5, type::Integer=0, graph::Integer=0, rule::Integer=0)
    n = _count(sys)
    labels = Vector{Int32}(undef, n)
    counts = Vector{Int32}(undef, 9)
    _seams_check(ccall(_seams_sym(:seams_chill), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Int32}, Csize_t, Ptr{Int32}),
                       sys.ptr, cutoff, type, graph, rule, labels, n, counts), sys.ptr)
    return labels, counts
end

"""
    seams_steinhardt(sys, order; cutoff=3.5, average=false)

Local Steinhardt `q_l` on the cutoff shell. `order` is 3, 4, 6, 8, or 12.
`average=true` also returns the Lechner-Dellago mean.
"""
function seams_steinhardt(sys::System, order::Integer; cutoff::Real=3.5, average::Bool=false)
    n = _count(sys)
    ql = Vector{Float64}(undef, n)
    bar = average ? Vector{Float64}(undef, n) : Float64[]
    _seams_check(ccall(_seams_sym(:seams_steinhardt), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Ptr{Float64}, Csize_t, Ptr{Float64}, Csize_t),
                       sys.ptr, cutoff, 0, order, ql, n,
                       average ? pointer(bar) : C_NULL, average ? n : 0), sys.ptr)
    return ql, bar
end

"""
    seams_cages(sys; cutoff=3.5, graph=2, k=4, complete=false)

Disjoint cage counts `(n_hex, n_cubic, n_water, n_both)`. The cage handle is freed before return.
"""
function seams_cages(sys::System; cutoff::Real=3.5, graph::Integer=2, k::Integer=4, complete::Bool=false)
    out = Ref{Ptr{Cvoid}}(C_NULL)
    _seams_check(ccall(_seams_sym(:seams_cages), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Cint, Ptr{Ptr{Cvoid}}),
                       sys.ptr, cutoff, 0, graph, k, complete ? 1 : 0, out), sys.ptr)
    n_hex = Ref{Cint}(0)
    n_cubic = Ref{Cint}(0)
    n_water = Ref{Cint}(0)
    n_both = Ref{Cint}(0)
    try
        _seams_check(ccall(_seams_sym(:seams_cages_counts), Cint,
                           (Ptr{Cvoid}, Ptr{Cint}, Ptr{Cint}, Ptr{Cint}, Ptr{Cint}),
                           out[], n_hex, n_cubic, n_water, n_both), out[])
    finally
        ccall(_seams_sym(:seams_cages_destroy), Cvoid, (Ptr{Cvoid},), out[])
    end
    return Int(n_hex[]), Int(n_cubic[]), Int(n_water[]), Int(n_both[])
end

"""
    seams_signature_cages(sys, spec; cutoff=3.5, graph=0)

Closed cages of one ring census. Returns `(n_cages, n_atoms)`.
"""
function seams_signature_cages(sys::System, spec::AbstractString; cutoff::Real=3.5, graph::Integer=0)
    n_cages = Ref{Csize_t}(0)
    n_atoms = Ref{Csize_t}(0)
    _seams_check(ccall(_seams_sym(:seams_signature_cages), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cstring, Ptr{Csize_t}, Ptr{Csize_t}),
                       sys.ptr, cutoff, 0, graph, spec, n_cages, n_atoms), sys.ptr)
    return Int(n_cages[]), Int(n_atoms[])
end

"""
    seams_neighbours_knn(sys; k=4, cutoff=3.5, mutual=true)

Number of neighbour-list columns. The handle is freed before return.
"""
function seams_neighbours_knn(sys::System; k::Integer=4, cutoff::Real=3.5, mutual::Bool=true)
    out = Ref{Ptr{Cvoid}}(C_NULL)
    _seams_check(ccall(_seams_sym(:seams_neighbours_knn), Cint,
                       (Ptr{Cvoid}, Cint, Cdouble, Cint, Cint, Ptr{Ptr{Cvoid}}),
                       sys.ptr, k, cutoff, 0, mutual ? 1 : 0, out), sys.ptr)
    n_offsets = Ref{Csize_t}(0)
    nnz = Ref{Csize_t}(0)
    try
        _seams_check(ccall(_seams_sym(:seams_neighbours_copy), Cint,
                           (Ptr{Cvoid}, Ptr{Cint}, Csize_t, Ptr{Csize_t}, Ptr{Cint}, Csize_t, Ptr{Csize_t}),
                           out[], C_NULL, 0, n_offsets, C_NULL, 0, nnz), out[])
    finally
        ccall(_seams_sym(:seams_neighbours_destroy), Cvoid, (Ptr{Cvoid},), out[])
    end
    return Int(nnz[])
end

"""
    seams_rdf(sys; rmax=6.0, bins=8, type_i=0, type_j=0)

Partial radial distribution. Returns `(r, g, volume)`. `r` is angstrom.
"""
function seams_rdf(sys::System; rmax::Real=6.0, bins::Integer=8,
                   type_i::Integer=0, type_j::Integer=0)
    n_out = Ref{Csize_t}(0)
    volume = Ref{Float64}(0.0)
    if bins > 0
        r = Vector{Float64}(undef, Int(bins))
        g = Vector{Float64}(undef, Int(bins))
        _seams_check(ccall(_seams_sym(:seams_rdf), Cint,
                           (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Ptr{Cint}, Csize_t, Ptr{Csize_t}, Ptr{Float64}),
                           sys.ptr, rmax, bins, type_i, type_j, r, g, C_NULL, length(r), n_out, volume), sys.ptr)
        n = Int(n_out[])
        n < length(r) && (resize!(r, n); resize!(g, n))
        return r, g, volume[]
    end
    _seams_check(ccall(_seams_sym(:seams_rdf), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Ptr{Cint}, Csize_t, Ptr{Csize_t}, Ptr{Float64}),
                       sys.ptr, rmax, bins, type_i, type_j, C_NULL, C_NULL, C_NULL, 0, n_out, volume), sys.ptr)
    r = Vector{Float64}(undef, n_out[])
    g = Vector{Float64}(undef, n_out[])
    _seams_check(ccall(_seams_sym(:seams_rdf), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Ptr{Cint}, Csize_t, Ptr{Csize_t}, Ptr{Float64}),
                       sys.ptr, rmax, bins, type_i, type_j, r, g, C_NULL, n_out[], n_out, C_NULL), sys.ptr)
    return r, g, volume[]
end

"""
    seams_running_cn(sys; rmax=6.0, bins=8, type_i=0, type_j=0)

Running coordination number along the partial RDF.
"""
function seams_running_cn(sys::System; rmax::Real=6.0, bins::Integer=8,
                          type_i::Integer=0, type_j::Integer=0)
    n_out = Ref{Csize_t}(0)
    if bins > 0
        r = Vector{Float64}(undef, Int(bins))
        cn = Vector{Float64}(undef, Int(bins))
        _seams_check(ccall(_seams_sym(:seams_running_cn), Cint,
                           (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Csize_t, Ptr{Csize_t}),
                           sys.ptr, rmax, bins, type_i, type_j, r, cn, length(cn), n_out), sys.ptr)
        n = Int(n_out[])
        n < length(cn) && resize!(cn, n)
        return cn
    end
    _seams_check(ccall(_seams_sym(:seams_running_cn), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Csize_t, Ptr{Csize_t}),
                       sys.ptr, rmax, bins, type_i, type_j, C_NULL, C_NULL, 0, n_out), sys.ptr)
    r = Vector{Float64}(undef, n_out[])
    cn = Vector{Float64}(undef, n_out[])
    _seams_check(ccall(_seams_sym(:seams_running_cn), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Csize_t, Ptr{Csize_t}),
                       sys.ptr, rmax, bins, type_i, type_j, r, cn, n_out[], n_out), sys.ptr)
    return cn
end

"""
    seams_coordination(sys; rmax=3.5, bins=8, type_i=0, type_j=0)

Coordination number integrated to `rmax` angstrom.
"""
function seams_coordination(sys::System; rmax::Real=3.5, bins::Integer=8,
                            type_i::Integer=0, type_j::Integer=0)
    cn = Ref{Float64}(0.0)
    _seams_check(ccall(_seams_sym(:seams_coordination), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Float64}),
                       sys.ptr, rmax, bins, type_i, type_j, cn), sys.ptr)
    return cn[]
end

"""
    seams_hbonds(sys; cutoff=3.5, oxygen_type=1, hydrogen_type=2, dist=2.42, angle=30.0)

Hydrogen-bond count. Distances are angstrom. `angle` is degrees.
"""
function seams_hbonds(sys::System; cutoff::Real=3.5, oxygen_type::Integer=1, hydrogen_type::Integer=2,
                      dist::Real=2.42, angle::Real=30.0)
    n_bonds = Ref{Cint}(0)
    _seams_check(ccall(_seams_sym(:seams_hbonds), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cdouble, Cdouble, Ptr{Cint}),
                       sys.ptr, cutoff, oxygen_type, hydrogen_type, dist, angle, n_bonds), sys.ptr)
    return Int(n_bonds[])
end

# Layout of seams_directed_hbond in seams.h; stored indices are zero-based.
struct _DirectedHbond
    size::UInt32
    donor::UInt32
    hydrogen::UInt32
    acceptor::UInt32
    d_AH::Cdouble
    d_DA::Cdouble
    angle::Cdouble
end

"""
    DirectedHbond

One directed bond with persistent atom IDs `donor`, `hydrogen`, and
`acceptor`; minimum-image distances `d_DA` and `d_AH` in angstrom;
and acceptor-first `angle` in degrees.
"""
struct DirectedHbond
    donor::Int
    hydrogen::Int
    acceptor::Int
    d_DA::Float64
    d_AH::Float64
    angle::Float64
end

"""
    seams_directed_hbonds(sys, donor_types, acceptor_types;
                          hydrogen_type=2, cutoff=3.5, dist=2.42,
                          angle=30.0, exclude_same_mol=true)

Identify directed donor-hydrogen-acceptor triplets in a system that
retains all atom types and molecule IDs. Select heavy-atom donor and
acceptor species independently. Return a vector of [`DirectedHbond`](@ref)
with stored atom IDs, not frame indices. The geometry uses angstrom
and degrees; zero angle is linear.

A pair may contribute more than one hydrogen. The lifetime accumulator
deduplicates donor-acceptor pairs.

```jldoctest
julia> frame = System();

julia> try
           seams_directed_hbonds(frame, [2], [2]; hydrogen_type=1)
       catch err
           err isa SeamsError
       end
true
```
"""
function seams_directed_hbonds(sys::System, donor_types::AbstractVector{<:Integer},
                                acceptor_types::AbstractVector{<:Integer};
                                hydrogen_type::Integer=2, cutoff::Real=3.5,
                                dist::Real=2.42, angle::Real=30.0,
                                exclude_same_mol::Bool=true)
    donors = Vector{Cint}(donor_types)
    acceptors = Vector{Cint}(acceptor_types)
    n = Ref{Csize_t}(0)
    GC.@preserve sys begin
        _seams_check(ccall(_seams_sym(:seams_directed_hbonds), Cint,
                           (Ptr{Cvoid}, Cdouble, Cdouble, Cdouble, Ptr{Cint}, Csize_t,
                            Ptr{Cint}, Csize_t, Cint, Cint, Ptr{_DirectedHbond}, Csize_t, Ref{Csize_t}),
                           sys.ptr, cutoff, dist, angle, donors, length(donors),
                           acceptors, length(acceptors), hydrogen_type, exclude_same_mol,
                           C_NULL, 0, n), sys.ptr)
        n[] == 0 && return DirectedHbond[]
        blank = _DirectedHbond(sizeof(_DirectedHbond), 0, 0, 0, 0.0, 0.0, 0.0)
        raw = fill(blank, Int(n[]))
        _seams_check(ccall(_seams_sym(:seams_directed_hbonds), Cint,
                           (Ptr{Cvoid}, Cdouble, Cdouble, Cdouble, Ptr{Cint}, Csize_t,
                            Ptr{Cint}, Csize_t, Cint, Cint, Ptr{_DirectedHbond}, Csize_t, Ref{Csize_t}),
                           sys.ptr, cutoff, dist, angle, donors, length(donors),
                           acceptors, length(acceptors), hydrogen_type, exclude_same_mol,
                           raw, length(raw), n), sys.ptr)
        ids = Vector{Cint}(undef, seams_system_count(sys))
        _seams_check(ccall(_seams_sym(:seams_system_ids), Cint,
                           (Ptr{Cvoid}, Ptr{Cint}, Csize_t), sys.ptr, ids, length(ids)), sys.ptr)
        return DirectedHbond[
            DirectedHbond(ids[Int(e.donor) + 1], ids[Int(e.hydrogen) + 1],
                          ids[Int(e.acceptor) + 1], e.d_DA, e.d_AH, e.angle)
            for e in raw
        ]
    end
end

"""
    HbondLifetime(max_lag, dt; origin_stride=1, directed=true)

Create a native streaming hydrogen-bond lifetime accumulator.
`max_lag` and `origin_stride` count saved frames, and `dt` is their time
spacing. If `directed=false`, the two heavy-atom IDs are unordered.
The finalizer frees the native handle; `close(lifetime)` allows explicit
release.

```jldoctest
julia> lifetime = HbondLifetime(2, 0.5);

julia> close(lifetime)
```
"""
mutable struct HbondLifetime
    ptr::Ptr{Cvoid}
    function HbondLifetime(max_lag::Integer, dt::Real; origin_stride::Integer=1,
                           directed::Bool=true)
        max_lag >= 0 || throw(ArgumentError("max_lag must be nonnegative"))
        origin_stride >= 1 || throw(ArgumentError("origin_stride must be positive"))
        out = Ref{Ptr{Cvoid}}(C_NULL)
        _seams_check(ccall(_seams_sym(:seams_hbond_tcf_create), Cint,
                           (Csize_t, Csize_t, Cdouble, Cint, Ref{Ptr{Cvoid}}),
                           max_lag, origin_stride, dt, directed, out))
        lifetime = new(out[])
        finalizer(close, lifetime)
        return lifetime
    end
end

function Base.close(lifetime::HbondLifetime)
    lifetime.ptr == C_NULL && return nothing
    GC.@preserve lifetime begin
        ccall(_seams_sym(:seams_hbond_tcf_destroy), Cvoid, (Ptr{Cvoid},), lifetime.ptr)
        lifetime.ptr = C_NULL
    end
    return nothing
end

function _lifetime_ptr(lifetime::HbondLifetime)
    lifetime.ptr != C_NULL || throw(SeamsError("closed hydrogen-bond lifetime accumulator"))
    return lifetime.ptr
end

"""
    seams_hbond_lifetime_push!(lifetime, donors, acceptors)
    seams_hbond_lifetime_push!(lifetime, edges)

Add one saved frame. The integer arrays store persistent atom IDs, or
`edges` is the vector from [`seams_directed_hbonds`](@ref). An empty frame
must still be pushed. Repeated pairs count once per frame.

```jldoctest
julia> lifetime = HbondLifetime(1, 0.5);

julia> seams_hbond_lifetime_push!(lifetime, [11], [21]);

julia> seams_hbond_lifetime_push!(lifetime, Int[], Int[]);
```
"""
function seams_hbond_lifetime_push!(lifetime::HbondLifetime,
                                    donors::AbstractVector{<:Integer},
                                    acceptors::AbstractVector{<:Integer})
    length(donors) == length(acceptors) ||
        throw(ArgumentError("donor and acceptor arrays must have equal length"))
    d = Vector{Cint}(donors)
    a = Vector{Cint}(acceptors)
    GC.@preserve lifetime begin
        ptr = _lifetime_ptr(lifetime)
        _seams_check(ccall(_seams_sym(:seams_hbond_tcf_push), Cint,
                           (Ptr{Cvoid}, Ptr{Cint}, Ptr{Cint}, Csize_t),
                           ptr, d, a, length(d)), ptr)
    end
    return lifetime
end

function seams_hbond_lifetime_push!(lifetime::HbondLifetime, edges::AbstractVector{DirectedHbond})
    return seams_hbond_lifetime_push!(lifetime, Cint[e.donor for e in edges],
                                     Cint[e.acceptor for e in edges])
end

"""
    seams_hbond_lifetime_curve(lifetime)

Return `lag_time`, `intermittent`, `continuous`, and `n_origins`.
Intermittent correlation allows a pair to break and reform. Continuous
survival requires the pair to be present at every saved frame.
`n_origins` counts eligible origin frames at each lag; it decreases
as fewer origin frames fit within the trajectory.

```jldoctest
julia> lifetime = HbondLifetime(2, 0.5);

julia> seams_hbond_lifetime_push!(lifetime, [11], [21]);

julia> seams_hbond_lifetime_push!(lifetime, Int[], Int[]);

julia> seams_hbond_lifetime_push!(lifetime, [11], [21]);

julia> Tuple(seams_hbond_lifetime_curve(lifetime).intermittent)
(1.0, 0.0, 1.0)

julia> Tuple(seams_hbond_lifetime_curve(lifetime).continuous)
(1.0, 0.0, 0.0)
```
"""
function seams_hbond_lifetime_curve(lifetime::HbondLifetime)
    GC.@preserve lifetime begin
        ptr = _lifetime_ptr(lifetime)
        n = Ref{Csize_t}(0)
        _seams_check(ccall(_seams_sym(:seams_hbond_tcf_curve), Cint,
                           (Ptr{Cvoid}, Ptr{Cdouble}, Ptr{Cdouble}, Ptr{Cdouble},
                            Ptr{Csize_t}, Csize_t, Ref{Csize_t}),
                           ptr, C_NULL, C_NULL, C_NULL, C_NULL, 0, n), ptr)
        lag_time = Vector{Float64}(undef, Int(n[]))
        intermittent = similar(lag_time)
        continuous = similar(lag_time)
        n_origins = Vector{Csize_t}(undef, Int(n[]))
        _seams_check(ccall(_seams_sym(:seams_hbond_tcf_curve), Cint,
                           (Ptr{Cvoid}, Ptr{Cdouble}, Ptr{Cdouble}, Ptr{Cdouble},
                            Ptr{Csize_t}, Csize_t, Ref{Csize_t}),
                           ptr, lag_time, intermittent, continuous, n_origins, length(lag_time), n), ptr)
        return (; lag_time, intermittent, continuous, n_origins)
    end
end

"""
    seams_hbond_lifetime_fit(lifetime; t_start=0.0, t_end=0.0)

Fit integrated and single-exponential relaxation times for the
intermittent `C_HB(t)` and continuous `S_HB(t)` curves accumulated in
`lifetime`. Setting both `t_start` and `t_end` to `0.0` fits across the
full available lag window. Returns `(; tau_c_int, tau_c_exp, tau_s_int, tau_s_exp)`.

```jldoctest
julia> lifetime = HbondLifetime(2, 0.5);

julia> seams_hbond_lifetime_push!(lifetime, [11], [21]);

julia> seams_hbond_lifetime_push!(lifetime, [11], [21]);

julia> seams_hbond_lifetime_push!(lifetime, Int[], Int[]);

julia> fit = seams_hbond_lifetime_fit(lifetime);

julia> fit.tau_c_int > 0
true
```
"""
function seams_hbond_lifetime_fit(lifetime::HbondLifetime;
                                  t_start::Real=0.0, t_end::Real=0.0)
    tau_c_int = Ref{Float64}(0.0)
    tau_c_exp = Ref{Float64}(0.0)
    tau_s_int = Ref{Float64}(0.0)
    tau_s_exp = Ref{Float64}(0.0)
    GC.@preserve lifetime begin
        ptr = _lifetime_ptr(lifetime)
        _seams_check(ccall(_seams_sym(:seams_hbond_tcf_fit), Cint,
                           (Ptr{Cvoid}, Cdouble, Cdouble, Ptr{Cdouble},
                            Ptr{Cdouble}, Ptr{Cdouble}, Ptr{Cdouble}),
                           ptr, Float64(t_start), Float64(t_end),
                           tau_c_int, tau_c_exp, tau_s_int, tau_s_exp), ptr)
    end
    return (; tau_c_int=tau_c_int[], tau_c_exp=tau_c_exp[],
            tau_s_int=tau_s_int[], tau_s_exp=tau_s_exp[])
end

# Layout of the borrowed C view. Copy arrays before destroying its owner.
struct _VoronoiView
    n_sites::Csize_t
    n_faces::Csize_t
    n_vertices::Csize_t
    volumes::Ptr{Cdouble}
    surface_areas::Ptr{Cdouble}
    site_offsets::Ptr{Csize_t}
    face_areas::Ptr{Cdouble}
    neighbours::Ptr{Cint}
    shifts::Ptr{Cint}
    face_offsets::Ptr{Csize_t}
    vertex_offsets::Ptr{Cdouble}
end

function _copy_view(ptr::Ptr{T}, dims::Tuple) where T
    any(iszero, dims) && return Array{T}(undef, dims)
    return copy(unsafe_wrap(Array, ptr, dims; own=false))
end

"""
    seams_voronoi(sys; seed_radius=0.0)

Ordinary periodic Voronoi geometry of all sites in the system.
`seed_radius` is the initial search radius in angstrom; zero chooses it
from the site density. The native construction certifies every cell.

Return a named tuple with `volumes`, `surface_areas`, zero-based
`site_offsets` delimiting faces, `face_areas`, one-based frame indices
`neighbours`, `shifts` (3 by number of faces), zero-based
`face_offsets` delimiting vertices, and `vertex_offsets` (3 by number
of vertices). Shifts are lattice image triples; vertices are
outward-wound Cartesian displacements in angstrom from the cell's site.
The arrays own their memory independently of the system.

```jldoctest
julia> try
           seams_voronoi(System())
       catch err
           err isa SeamsError
       end
true
```
"""
function seams_voronoi(sys::System; seed_radius::Real=0.0)
    out = Ref{Ptr{Cvoid}}(C_NULL)
    GC.@preserve sys begin
        _seams_check(ccall(_seams_sym(:seams_voronoi_find), Cint,
                           (Ptr{Cvoid}, Cdouble, Ref{Ptr{Cvoid}}),
                           sys.ptr, seed_radius, out), sys.ptr)
    end
    ptr = out[]
    try
        ref = Ref{_VoronoiView}()
        _seams_check(ccall(_seams_sym(:seams_voronoi_get_view), Cint,
                           (Ptr{Cvoid}, Ref{_VoronoiView}), ptr, ref), ptr)
        view = ref[]
        ns, nf, nv = Int(view.n_sites), Int(view.n_faces), Int(view.n_vertices)
        volumes = _copy_view(view.volumes, (ns,))
        surface_areas = _copy_view(view.surface_areas, (ns,))
        site_offsets = _copy_view(view.site_offsets, (ns + 1,))
        face_areas = _copy_view(view.face_areas, (nf,))
        neighbours = Int.(_copy_view(view.neighbours, (nf,))) .+ 1
        shifts = _copy_view(view.shifts, (3, nf))
        face_offsets = _copy_view(view.face_offsets, (nf + 1,))
        vertex_offsets = _copy_view(view.vertex_offsets, (3, nv))
        return (; volumes, surface_areas, site_offsets, face_areas, neighbours,
                shifts, face_offsets, vertex_offsets)
    finally
        ccall(_seams_sym(:seams_voronoi_destroy), Cvoid, (Ptr{Cvoid},), ptr)
    end
end

const _SOAP_ROUTES = (process=Cint(0), component=Cint(1), angle=Cint(2))

"""
    seams_soap(sys; n_max=4, l_max=4, cutoff=3.5, sigma=0.5, route=:process)

SOAP power spectrum of every atom, as a matrix with one column for each atom.

`n_max` is the number of radial functions and `l_max` the largest degree of
the spherical harmonics. `cutoff` and `sigma`, the width of the Gaussians, are
in angstrom. The entries of a column run over the pairs of radial functions
`(k, k')` with `k <= k'`, and over the degree fastest.

`route` is `:component`, the faster one, or `:angle`, which sums over the
spherical harmonics of the library, as earlier releases did. The two agree to
rounding. `:process` takes the route that the environment variable
`SEAMS_SOAP` names, or `:component`. An engine built with rgdesc has a route of
its own and refuses the other two.

```jldoctest
julia> try
           seams_soap(System(); route=:angle)
       catch err
           err isa SeamsError
       end
true
```
"""
function seams_soap(sys::System; n_max::Integer=4, l_max::Integer=4, cutoff::Real=3.5,
                    sigma::Real=0.5, route::Symbol=:process)
    haskey(_SOAP_ROUTES, route) ||
        throw(ArgumentError("route is :process, :component or :angle, not $(repr(route))"))
    width = Ref{Csize_t}(0)
    # Without an array the call returns only the entries of one atom.
    spectra(values, capacity) =
        _seams_check(ccall(_seams_sym(:seams_soap_spectrum_route), Cint,
                           (Ptr{Cvoid}, Cint, Cint, Cdouble, Cdouble, Cint, Ptr{Cdouble},
                            Csize_t, Ptr{Cdouble}, Csize_t, Ref{Csize_t}),
                           sys.ptr, n_max, l_max, cutoff, sigma, _SOAP_ROUTES[route], values,
                           capacity, C_NULL, 0, width), sys.ptr)
    GC.@preserve sys begin
        spectra(C_NULL, 0)
        values = Matrix{Float64}(undef, Int(width[]), seams_system_count(sys))
        spectra(values, length(values))
        return values
    end
end

"""
    seams_density_axis(sys; type=0, bins=4, axis=2)

Number density along one cell axis. Returns the density column.
"""
function seams_density_axis(sys::System; type::Integer=0, bins::Integer=4, axis::Integer=2)
    n_out = Ref{Csize_t}(0)
    if bins > 0
        z = Vector{Float64}(undef, Int(bins))
        rho = Vector{Float64}(undef, Int(bins))
        _seams_check(ccall(_seams_sym(:seams_density_axis), Cint,
                           (Ptr{Cvoid}, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Csize_t, Ptr{Csize_t}),
                           sys.ptr, type, bins, axis, z, rho, length(rho), n_out), sys.ptr)
        n = Int(n_out[])
        n < length(rho) && resize!(rho, n)
        return rho
    end
    _seams_check(ccall(_seams_sym(:seams_density_axis), Cint,
                       (Ptr{Cvoid}, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Csize_t, Ptr{Csize_t}),
                       sys.ptr, type, bins, axis, C_NULL, C_NULL, 0, n_out), sys.ptr)
    z = Vector{Float64}(undef, n_out[])
    rho = Vector{Float64}(undef, n_out[])
    _seams_check(ccall(_seams_sym(:seams_density_axis), Cint,
                       (Ptr{Cvoid}, Cint, Cint, Cint, Ptr{Float64}, Ptr{Float64}, Csize_t, Ptr{Csize_t}),
                       sys.ptr, type, bins, axis, z, rho, n_out[], n_out), sys.ptr)
    return rho
end

"""
    seams_fingerprint(sys; cutoff=3.5, hops=2)

Frame-key length and the sum of the stored ring census. The handle is freed before return.
"""
function seams_fingerprint(sys::System; cutoff::Real=3.5, hops::Integer=2)
    out = Ref{Ptr{Cvoid}}(C_NULL)
    _seams_check(ccall(_seams_sym(:seams_fingerprint), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Cint, Cint, Ptr{Ptr{Cvoid}}),
                       sys.ptr, cutoff, 0, 4, 0, hops, 0, out), sys.ptr)
    n_out = Ref{Csize_t}(0)
    counts = zeros(Int32, 13)
    try
        _seams_check(ccall(_seams_sym(:seams_fingerprint_key), Cint,
                           (Ptr{Cvoid}, Ptr{Cchar}, Csize_t, Ptr{Csize_t}),
                           out[], C_NULL, 0, n_out), out[])
        _seams_check(ccall(_seams_sym(:seams_fingerprint_rings), Cint,
                           (Ptr{Cvoid}, Ptr{Int32}, Csize_t),
                           out[], counts, 13), out[])
    finally
        ccall(_seams_sym(:seams_fingerprint_destroy), Cvoid, (Ptr{Cvoid},), out[])
    end
    return Int(n_out[]), Int(sum(counts))
end

"""
    seams_contact_pairs(sys, spec)

Mutual nearest unlike contacts. Returns `(n_pairs, n_cation, n_anion)`.
"""
function seams_contact_pairs(sys::System, spec::AbstractString)
    n_pairs = Ref{Csize_t}(0)
    n_cation = Ref{Cint}(0)
    n_anion = Ref{Cint}(0)
    _seams_check(ccall(_seams_sym(:seams_contact_pairs), Cint,
                       (Ptr{Cvoid}, Cstring, Ptr{Csize_t}, Ptr{Cint}, Ptr{Cint}),
                       sys.ptr, spec, n_pairs, n_cation, n_anion), sys.ptr)
    return Int(n_pairs[]), Int(n_cation[]), Int(n_anion[])
end

"""
    seams_domains(sys, spec; cutoff=3.5, subset=0)

Largest domain. `subset` 0 is apolar and 1 is polar.
Returns `(n_subset, largest, percolation)`.
"""
function seams_domains(sys::System, spec::AbstractString; cutoff::Real=3.5, subset::Integer=0)
    n_subset = Ref{Cint}(0)
    largest = Ref{Cint}(0)
    percolation = Ref{Float64}(0.0)
    _seams_check(ccall(_seams_sym(:seams_domains), Cint,
                       (Ptr{Cvoid}, Cdouble, Cstring, Cint, Ptr{Cint}, Ptr{Cint}, Ptr{Float64}),
                       sys.ptr, cutoff, spec, subset, n_subset, largest, percolation), sys.ptr)
    return Int(n_subset[]), Int(largest[]), percolation[]
end

"""
    seams_prisms(sys; cutoff=3.5)

Perfect prism counts by ring size. Index 7 (1-based) is size 6.
"""
function seams_prisms(sys::System; cutoff::Real=3.5)
    perfect = zeros(Int32, 7)
    imperfect = zeros(Int32, 7)
    _seams_check(ccall(_seams_sym(:seams_prisms), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Ptr{Int32}, Ptr{Int32}, Csize_t),
                       sys.ptr, cutoff, 0, perfect, imperfect, 7), sys.ptr)
    return perfect
end

"""
    seams_monolayer(sys; cutoff=3.5, max_depth=6, sheet_area=100.0)

Primitive-ring histogram of a monolayer. `sheet_area` is square angstrom.
"""
function seams_monolayer(sys::System; cutoff::Real=3.5, max_depth::Integer=6, sheet_area::Real=100.0)
    counts = zeros(Int32, max_depth + 1)
    _seams_check(ccall(_seams_sym(:seams_monolayer), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cdouble, Ptr{Int32}, Csize_t),
                       sys.ptr, cutoff, 0, max_depth, sheet_area, counts, length(counts)), sys.ptr)
    return counts
end

"""
    seams_rings_vertices(sys; cutoff=3.5, max_depth=6, index=0)

Atom indices of one primitive ring. The ring handle is freed before return.
Throws [`SeamsError`](@ref) when `index` is out of range, which is every
index when the frame has no ring.
"""
function seams_rings_vertices(sys::System; cutoff::Real=3.5, max_depth::Integer=6, index::Integer=0)
    out = Ref{Ptr{Cvoid}}(C_NULL)
    _seams_check(ccall(_seams_sym(:seams_rings_find), Cint,
                       (Ptr{Cvoid}, Cdouble, Cint, Cint, Cint, Ptr{Ptr{Cvoid}}),
                       sys.ptr, cutoff, 0, 0, max_depth, out), sys.ptr)
    n_out = Ref{Csize_t}(0)
    try
        _seams_check(ccall(_seams_sym(:seams_rings_vertices), Cint,
                           (Ptr{Cvoid}, Cint, Ptr{Cint}, Csize_t, Ptr{Csize_t}),
                           out[], index, C_NULL, 0, n_out), out[])
        atoms = Vector{Int32}(undef, n_out[])
        _seams_check(ccall(_seams_sym(:seams_rings_vertices), Cint,
                           (Ptr{Cvoid}, Cint, Ptr{Int32}, Csize_t, Ptr{Csize_t}),
                           out[], index, atoms, n_out[], n_out), out[])
        return atoms
    finally
        ccall(_seams_sym(:seams_rings_destroy), Cvoid, (Ptr{Cvoid},), out[])
    end
end

"""
    seams_site_table(sys, spec)

Per-atom site kind from a site-table spec such as `"1=waterO"`.
"""
function seams_site_table(sys::System, spec::AbstractString)
    n = _count(sys)
    kinds = Vector{Int32}(undef, n)
    _seams_check(ccall(_seams_sym(:seams_site_table), Cint,
                       (Ptr{Cvoid}, Cstring, Ptr{Int32}, Csize_t),
                       sys.ptr, spec, kinds, n), sys.ptr)
    return kinds
end
