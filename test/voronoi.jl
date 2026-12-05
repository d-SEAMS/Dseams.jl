# Copyright (c) d-SEAMS developers
@testset "Periodic Voronoi cell geometry" begin
    sys = seams_system_read(System(), Dseams.example_path("voronoi-one.lammpstrj"))
    cells = seams_voronoi(sys)
    @test cells.volumes ≈ [27.0] atol=1e-12
    @test cells.surface_areas ≈ [54.0] atol=1e-12
    @test cells.site_offsets == [0, 6]
    @test cells.face_areas ≈ fill(9.0, 6) atol=1e-12
    @test cells.neighbours == fill(1, 6)
    @test size(cells.shifts) == (3, 6)
    @test Set(Tuple(c) for c in eachcol(cells.shifts)) ==
        Set([(-1,0,0), (1,0,0), (0,-1,0), (0,1,0), (0,0,-1), (0,0,1)])
    @test cells.face_offsets == collect(0:4:24)
    @test size(cells.vertex_offsets) == (3, 24)
    @test all(abs.(cells.vertex_offsets) .<= 1.5 + 1e-12)
    @test_throws SeamsError seams_voronoi(sys; seed_radius=-1)
end
