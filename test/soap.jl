# Copyright (c) d-SEAMS developers
@testset "SOAP power spectra" begin
    sys = seams_system_read(System(), Dseams.example_path("ice1h.lammpstrj"))
    if Dseams.dlsym(Dseams._seams_so(), :seams_soap_spectrum_route; throw_error=false) === nothing
        # Release 2.20.3, which the artifact job downloads, has no such function.
        # The call then throws an error that names it.
        @test Dseams.engine_version() == "2.20.3"
        @test_throws "seams_soap_spectrum_route" seams_soap(sys)
    else
        default = seams_soap(sys; n_max=3, l_max=2)
        @test size(default, 2) == seams_system_count(sys)
        @test maximum(default) > 0
        if size(default, 1) == 18
            for route in (:component, :angle)
                named = seams_soap(sys; n_max=3, l_max=2, route)
                @test maximum(abs, named - default) <= 1e-14 * maximum(default)
            end
        else
            # The rgdesc backend has a route of its own.
            @test_throws SeamsError seams_soap(sys; route=:angle)
        end
        @test_throws SeamsError seams_soap(sys; n_max=0)
    end
    @test_throws ArgumentError seams_soap(sys; route=:banana)
end
