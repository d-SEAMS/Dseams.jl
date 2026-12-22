# Copyright (c) d-SEAMS developers
using Test
using Seams

function diamond(nrep)
    a = 2.75 * 4 / sqrt(3)
    fcc = ((0.0, 0.0, 0.0), (0.5, 0.5, 0.0), (0.5, 0.0, 0.5), (0.0, 0.5, 0.5))
    basis = ((0.0, 0.0, 0.0), (0.25, 0.25, 0.25))
    cols = NTuple{3,Float64}[]
    for i in 0:nrep-1, j in 0:nrep-1, k in 0:nrep-1, shift in fcc, site in basis
        push!(cols, ((i + shift[1] + site[1]) * a,
                     (j + shift[2] + site[2]) * a,
                     (k + shift[3] + site[3]) * a))
    end
    xyz = reduce(hcat, collect.(cols))
    return xyz, nrep * a
end

@testset "cubic ice" begin
    set_num_threads(1)
    @test num_threads() == 1
    @test !isempty(version())
    xyz, edge = diamond(2)
    sys = System()
    set_ortho!(sys, xyz, (edge, edge, edge))
    labels, counts = chill_plus(sys; rule=Seams.PUBLISHED)
    @test all(labels .== 0)
    @test counts[1] == length(labels)
    labels, counts = chill_plus(sys; graph=Seams.MUTUAL, rule=Seams.OVITO)
    @test counts[1] == length(labels)
    q4, q6 = q4q6(sys)
    @test sum(q6) / length(q6) > 0.3
    @test all(isfinite, q4)
    six, fraction = six_rings(sys)
    @test six > 0
    @test fraction > 0.5
end

# A process opens the library once, so each case is its own process.
@testset "a library that does not open" begin
    missing_file = joinpath(mktempdir(), "libseams.so")
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -e "using Seams; System()"`
    loader_path = Sys.isapple() ? "DYLD_LIBRARY_PATH" : "LD_LIBRARY_PATH"
    for (setting, texts) in (
        missing_file => ("$(repr(missing_file)) comes from SEAMS_LIB", "unset it"),
        nothing => ("SEAMS_LIB is not set", "Build seams-core and name its libseams in SEAMS_LIB"),
        "" => ("SEAMS_LIB is not set", "Build seams-core and name its libseams in SEAMS_LIB"),
    )
        err = IOBuffer()
        child = addenv(cmd, "SEAMS_LIB" => setting, loader_path => nothing)
        proc = run(pipeline(ignorestatus(child); stderr = err))
        text = String(take!(err))
        @test !success(proc)
        for expected in texts
            @test occursin(expected, text)
        end
    end
end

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
