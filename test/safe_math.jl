# Copyright (c) d-SEAMS developers
# SPDX-License-Identifier: MIT
using Dseams
using Test

# The engine reads the product and summation modes at process start.
# Each child sees the same files and emits particle labels in input order.
code = """
using Dseams
ih = read_frame(Dseams.ice_ih_path(); type = -1)
water = read_frame(Dseams.example_path("exampleTraj.lammpstrj"); type = 2)
for (frame, graph) in ((ih, "cutoff"), (water, "cutoff"), (water, "mutual"))
    result = chill_plus(frame; graph = graph)
    println(join(result.labels, ","))
    println(join([get(result.counts, k, 0) for k in Dseams.ICE_NAMES], ","))
end
"""

function read_labels(product, reduction)
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -e $code`
    return read(addenv(cmd, "SEAMS_PRODUCT" => product, "SEAMS_SUM" => reduction), String)
end

@testset "CHILL+ products and reductions" begin
    reference = read_labels("fp64", "left")
    @test length(split(chomp(reference), '\n')) == 6
    @test read_labels("dot2", "neumaier") == reference
    @test read_labels("repro", "repro") == reference
end
