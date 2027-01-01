using Test
using Dseams

# The counts and the relative tolerance are the R front checks in
# tests/testthat/test-ice.R of the dseams R package.

const tip = Dseams.example_path("exampleTraj.lammpstrj")
const nucleation = Dseams.example_path("nucleation_f1.lammpstrj")
const root = get(ENV, "DSEAMS_ROOT", "")

@testset "library and examples" begin
    @test !isempty(Dseams.library_path())
    @test VersionNumber(Dseams.engine_version()) >= v"2.14.0"
    @test_throws ErrorException Dseams.example_path("missing.lammpstrj")
    @test_throws ErrorException read_frame(joinpath(mktempdir(), "missing.lammpstrj"))
end

@testset "ice Ih" begin
    frame = read_frame(Dseams.ice_ih_path(); type = -1)
    @test nop(frame) == 128
    @test nframes(Dseams.ice_ih_path()) == 1
    @test chill_plus(frame; graph = "cutoff").counts["hexagonal"] == 128
    @test primitive_rings(frame; graph = "cutoff", max_depth = 6)[6] == 256
    @test cages(frame; graph = "cutoff").n_ih == 128
end

@testset "CHILL+ on the mixed frame" begin
    frame = read_frame(tip; type = 2)
    @test nop(frame) == 250
    ice = chill_plus(frame)
    @test get(ice.counts, "clathrate", 0) == 0
    @test ice.counts["interClathrate"] == 9
    @test ice.counts["water"] == 241
    cutoff = chill_plus(frame; graph = "cutoff")
    @test ice.labels == cutoff.labels
    mutual = chill_plus(frame; graph = "mutual")
    @test mutual.counts["clathrate"] == 1
    @test mutual.counts["interClathrate"] == 7
    @test mutual.counts["water"] == 242
    rings = primitive_rings(frame; max_depth = 8)
    @test rings[6] == 224
    sig = signature_cages(frame, "512")
    @test sig.cages >= 0 && sig.atoms >= 0
    labels = symmetry(frame)
    @test length(labels) == nop(frame)
    q3 = steinhardt(frame, 3)
    finite = filter(isfinite, q3.ql)
    got = sum(finite) / length(finite)
    # Orthorhombic frames use the cutoff shell. 0.389362 is the four-nearest mean.
    @test isapprox(got, 0.374897; rtol = 1e-4)
    @test neighbour_pairs(frame) > 0
end

@testset "seeded cages match with offload" begin
    frame = read_frame(nucleation; type = 1)
    delete!(ENV, "SEAMS_OFFLOAD")
    host = cages(frame; graph = "seeded")
    ENV["SEAMS_OFFLOAD"] = "1"
    off = cages(frame; graph = "seeded")
    delete!(ENV, "SEAMS_OFFLOAD")
    @test off.cage == host.cage
    @test off.n_ih == host.n_ih
    @test off.n_ic == host.n_ic
    @test off.n_both == host.n_both
    @test off.n_water == host.n_water
    @test host.n_ih + host.n_ic + host.n_both + host.n_water == length(host.cage)
    @test host.n_both > 0
    order = q4_q6(frame)
    @test length(order.q6) == nop(frame)
    tau = jump_tau90(frame, frame, 1.0)
    @test isnan(tau) || isfinite(tau)
end

@testset "CHILL+ parity under ozaki-ii and repro sum" begin
    ih_ref = chill_plus(read_frame(Dseams.ice_ih_path(); type = -1); graph = "cutoff")
    tip_frame = read_frame(tip; type = 2)
    tip_ref = chill_plus(tip_frame; graph = "cutoff")
    tip_mut_ref = chill_plus(tip_frame; graph = "mutual")
    code = """
    using Dseams
    ih = chill_plus(read_frame(Dseams.ice_ih_path(); type = -1); graph = "cutoff")
    tf = read_frame(Dseams.example_path("exampleTraj.lammpstrj"); type = 2)
    tc = chill_plus(tf; graph = "cutoff")
    tm = chill_plus(tf; graph = "mutual")
    fmt(r) = string(join([get(r.counts, k, 0) for k in Dseams.ICE_NAMES], ","), "|", join(r.labels, ","))
    println(fmt(ih), ";", fmt(tc), ";", fmt(tm))
    """
    cmd = addenv(
        `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -e $code`,
        "SEAMS_PRODUCT" => "ozaki-ii",
        "SEAMS_SUM" => "repro",
    )
    out = IOBuffer()
    err = IOBuffer()
    proc = run(pipeline(ignorestatus(cmd); stdout = out, stderr = err))
    text = strip(String(take!(out)))
    success(proc) || @error "ozaki-ii subprocess failed" text String(take!(err))
    @test success(proc)
    fmt(r) = string(join([get(r.counts, k, 0) for k in Dseams.ICE_NAMES], ","), "|", join(r.labels, ","))
    expected = string(fmt(ih_ref), ";", fmt(tip_ref), ";", fmt(tip_mut_ref))
    @test text == expected
end

# Seams carries its own copy of the ccall layer and of the oracle check, so
# that each package directory is complete. The copies must not drift.
@testset "shared files agree with lib/Seams" begin
    seams = joinpath(pkgdir(Dseams), "lib", "Seams")
    @test read(joinpath(seams, "src", "capi.jl")) ==
          read(joinpath(pkgdir(Dseams), "src", "capi.jl"))
    @test read(joinpath(seams, "test", "cpp_match.jl")) ==
          read(joinpath(@__DIR__, "cpp_match.jl"))
end

# DSEAMS_ROOT names a seams-core checkout, which has the larger
# trajectories and the originals of the copies in data/.
if !isempty(root)
    @testset "checkout data" begin
        for name in readdir(Dseams.DATA)
            original = joinpath(root, "input", "traj", name)
            @test read(original) == read(joinpath(Dseams.DATA, name))
        end
        cubic = joinpath(root, "input", "traj", "mW_cubic.lammpstrj")
        frame = read_frame(cubic; type = 1)
        @test chill_plus(frame).counts["cubic"] == 4096
        @test cages(frame).n_ic == 4096
        @test nframes(cubic) >= 1
    end
end

include("emptyframes.jl")
include("hbond_lifetime.jl")
include("voronoi.jl")
include("soap.jl")

include("readers.jl")

include("engine_lookup.jl")

include("examples.jl")

# seams.h against the C++ census, when a seams-core build names the oracle
# (SEAMS_CPP_ORACLE) and SEAMS_SOURCE_ROOT is its checkout.
oracle = get(ENV, "SEAMS_CPP_ORACLE", "")
cpp_match = joinpath(@__DIR__, "cpp_match.jl")
if !isempty(oracle) && isfile(oracle) && isfile(cpp_match)
    @testset "seams.h matches the C++ path" begin
        include(cpp_match)
        check_seams_against_cpp()
    end
end
