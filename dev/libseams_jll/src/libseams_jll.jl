# Copyright (c) d-SEAMS developers
"""
    libseams_jll

The engine of a seams-core release as a Julia artifact, with the accessors
that Dseams reads from the generated `libseams_jll`. A checkout of Dseams.jl
develops this package while the generated one is not in the General
registry; the two share their name and UUID.

`Artifacts.toml` binds the tarballs of the release page, and
`dev/bind_release.jl` writes it. On a platform with no tarball,
[`is_available`](@ref) is `false` and the paths are empty.
"""
module libseams_jll

using Artifacts
# The engine links libgomp, which Julia ships and this package opens.
using CompilerSupportLibraries_jll
using Libdl

const _ARTIFACTS_TOML = joinpath(dirname(@__DIR__), "Artifacts.toml")
include_dependency(_ARTIFACTS_TOML)
const _HAS_BUILD = artifact_hash("libseams", _ARTIFACTS_TOML) !== nothing

"""`true` when the release has an engine for this platform."""
is_available() = _HAS_BUILD

"""
    find_artifact_dir()

Install prefix of the engine. A release tarball holds one directory, which
is that prefix. An `Overrides.toml` names the prefix itself.
"""
function find_artifact_dir end

# artifact"" is an error at expansion on a platform with no entry.
@static if _HAS_BUILD
    function find_artifact_dir()
        root = artifact"libseams"
        isdir(joinpath(root, "lib")) ? root : joinpath(root, only(readdir(root)))
    end
else
    find_artifact_dir() = ""
end

artifact_dir::String = ""
libseams_lang_path::String = ""
libseams_path::String = ""

function __init__()
    is_available() || return
    global artifact_dir = find_artifact_dir()
    global libseams_lang_path = joinpath(artifact_dir, "lib", "libseams_lang.$(Libdl.dlext)")
    global libseams_path = joinpath(artifact_dir, "lib", "libseams.$(Libdl.dlext)")
    return
end

end
