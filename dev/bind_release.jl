# Copyright (c) d-SEAMS developers
# Bind dev/libseams_jll to the engine of a seams-core release.
#
#   julia dev/bind_release.jl X.Y.Z
#
# Downloads the tarball of each platform from the release page, checks it
# against the SHA256SUMS published beside it, unpacks it into the Julia depot
# and writes both of its hashes to dev/libseams_jll/Artifacts.toml. The
# version in dev/libseams_jll/Project.toml follows the root Project.toml.
using Base.BinaryPlatforms: Platform
using Downloads: download
using Pkg.Artifacts: bind_artifact!, create_artifact
using Pkg.PlatformEngines: download_verify_unpack

# The end of a tarball name, and the platform it runs on.
const TARBALLS = ("linux-x86_64" => Platform("x86_64", "linux"; libc = "glibc"),)

length(ARGS) == 1 || error("usage: julia dev/bind_release.jl X.Y.Z")
version = VersionNumber(only(ARGS))
release = "https://github.com/d-SEAMS/seams-core/releases/download/v$(version)"
artifacts_toml = joinpath(@__DIR__, "libseams_jll", "Artifacts.toml")

sums = Dict(file => String(sum) for (sum, file) in split.(eachline(download("$(release)/SHA256SUMS"))))
bound = map(TARBALLS) do (suffix, platform)
    file = "libseams-$(version)-$(suffix).tar.gz"
    url = "$(release)/$(file)"
    hash = create_artifact() do dir
        # create_artifact made dir, and the default leaves an existing one empty.
        download_verify_unpack(url, sums[file], dir; ignore_existence = true)
        isfile(joinpath(dir, "libseams-$(version)", "lib", "libseams_lang.so")) ||
            error("$(file) has no lib/libseams_lang.so")
    end
    (; platform, hash, download_info = [(url, sums[file])])
end

# Written once every tarball has passed, so a failure leaves the old file.
rm(artifacts_toml; force = true)
for (; platform, hash, download_info) in bound
    bind_artifact!(artifacts_toml, "libseams", hash; platform, download_info)
end
print(read(artifacts_toml, String))
