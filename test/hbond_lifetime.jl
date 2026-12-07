# Copyright (c) d-SEAMS developers

@testset "Native directed hydrogen bonds and lifetime" begin
    frame = seams_system_read(System(), Dseams.example_path("water-dimer.lammpstrj"))
    edges = seams_directed_hbonds(frame, [2], [2]; hydrogen_type=1)
    @test length(edges) == 1
    edge = only(edges)
    @test (edge.donor, edge.hydrogen, edge.acceptor) == (11, 12, 21)
    @test edge.d_DA ≈ 2.8 atol=1e-12
    @test edge.d_AH ≈ 1.8 atol=1e-12
    @test edge.angle ≈ 0.0 atol=1e-10
    @test isempty(seams_directed_hbonds(frame, [2], [3]; hydrogen_type=1))

    life = HbondLifetime(2, 0.5)
    seams_hbond_lifetime_push!(life, vcat(edges, edges))
    seams_hbond_lifetime_push!(life, empty(edges))
    seams_hbond_lifetime_push!(life, edges)
    curve = seams_hbond_lifetime_curve(life)
    @test curve.lag_time == [0.0, 0.5, 1.0]
    @test curve.intermittent == [1.0, 0.0, 1.0]
    @test curve.continuous == [1.0, 0.0, 0.0]
    @test curve.n_origins == [3, 2, 1]
    fit = seams_hbond_lifetime_fit(life)
    @test isfinite(fit.tau_c_int) && fit.tau_c_int >= 0.0
    @test isfinite(fit.tau_s_int) && fit.tau_s_int >= 0.0
    @test_throws ArgumentError seams_hbond_lifetime_push!(life, [11], Int[])
    close(life)
    @test_throws SeamsError seams_hbond_lifetime_curve(life)
    @test_throws SeamsError seams_hbond_lifetime_fit(life)

    @test_throws ArgumentError HbondLifetime(-1, 0.5)
    @test_throws ArgumentError HbondLifetime(1, 0.5; origin_stride=0)
    @test_throws SeamsError HbondLifetime(1, 0.0)
    for directed in (true, false)
        life = HbondLifetime(1, 0.5; directed)
        seams_hbond_lifetime_push!(life, [11], [21])
        seams_hbond_lifetime_push!(life, [21], [11])
        curve = seams_hbond_lifetime_curve(life)
        @test curve.intermittent == [1.0, Float64(!directed)]
        @test curve.continuous == [1.0, Float64(!directed)]
        close(life)
    end
end
