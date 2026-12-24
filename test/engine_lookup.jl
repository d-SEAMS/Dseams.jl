# Copyright (c) d-SEAMS developers
# Which engine Dseams opens, and what it says when there is none. A process
# loads the engine once, so each case is its own Julia process. A child
# starts with no engine named: the settings of this process and the loader
# directories with an engine are taken out of its environment, and its active
# project is an empty one whose preference is written here. The packages come
# from the project under test, next on the load path.
using Libdl: dlopen, dlpath
using TOML

const JLL = Base.require(Dseams._JLL)
const JLL_HAS_BUILD = Base.invokelatest(JLL.is_available)
const LOADER_PATH = Sys.isapple() ? "DYLD_LIBRARY_PATH" : "LD_LIBRARY_PATH"
const SEPARATOR = Sys.iswindows() ? ";" : ":"
# The other loader directories stay: the engine may need a library in one.
const LOADER_DIRS = filter(split(get(ENV, LOADER_PATH, ""), SEPARATOR; keepempty = false)) do dir
    !(isdir(dir) && any(startswith("libseams"), readdir(dir)))
end

# The two libraries that this process has open.
const LANG_FILE = realpath(dlpath(Dseams._so()))
const CAPI_FILE = realpath(dlpath(Dseams._seams_so()))
const MISSING_FILE = joinpath(mktempdir(), "libseams_lang.so")

# The directories that the open engine needs on the loader path beside its own.
# The engine of libseams_jll takes its libraries from Julia: a generated JLL
# names their directories, and Julia's own has libgomp. A local engine names
# its libraries itself, and Julia's libstdc++ can be too old for it.
const ENGINE_DIRS = if !JLL_HAS_BUILD || LANG_FILE != realpath(JLL.libseams_lang_path)
    String[]
elseif isdefined(JLL, :LIBPATH)
    split(JLL.LIBPATH[], SEPARATOR; keepempty = false)
else
    [joinpath(Sys.BINDIR, Base.LIBDIR, "julia")]
end

# A package directory with libseams_jll as it is on a platform that it has no
# build for. The real one opens its libraries as it loads, and the loader
# would answer with those.
const NO_BUILD = mktempdir()
let package = joinpath(NO_BUILD, "libseams_jll")
    mkpath(joinpath(package, "src"))
    write(joinpath(package, "Project.toml"), "name = \"libseams_jll\"\nuuid = \"$(Dseams._JLL.uuid)\"\n")
    write(joinpath(package, "src", "libseams_jll.jl"),
          "__precompile__(false)\nmodule libseams_jll\nis_available() = false\nend\n")
end

const REPORT = """
using Dseams
println(Dseams.library_path())
println(Dseams.capi_library_path())
println(Dseams.engine_version())
println(seams_system_count(System()))
println(haskey(Base.loaded_modules, Dseams._JLL))
"""

# The package directories in packages come before the project under test.
function run_child(code, settings::Pair...; preference = "", project = mktempdir(), packages = ())
    write(joinpath(project, "Project.toml"), "[extras]\nDseams = \"$(Base.PkgId(Dseams).uuid)\"\n")
    open(joinpath(project, "LocalPreferences.toml"), "w") do io
        TOML.print(io, Dict("Dseams" => Dict("libseams_lang" => preference)))
    end
    env = Dict{String,String}(ENV)
    foreach(name -> delete!(env, name), ("SEAMS_LANG_LIB", "SEAMS_LIB", LOADER_PATH))
    isempty(LOADER_DIRS) || (env[LOADER_PATH] = join(LOADER_DIRS, SEPARATOR))
    env["JULIA_LOAD_PATH"] = join(("@", packages..., dirname(Base.active_project()), "@stdlib"), SEPARATOR)
    foreach(((name, value),) -> env[name] = value, settings)
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(project) -e $(code)`
    out, err = IOBuffer(), IOBuffer()
    proc = run(pipeline(ignorestatus(setenv(cmd, env)); stdout = out, stderr = err))
    return (ok = success(proc), out = split(chomp(String(take!(out))), '\n'), err = String(take!(err)))
end

function check_report(child; lang, capi, jll_loaded)
    child.ok || @error "the child failed:\n$(child.err)"
    @test child.ok
    child.ok || return
    @test child.out == [lang, capi, Dseams.engine_version(), "0", string(jll_loaded)]
end

@testset "a named engine is the one that opens" begin
    child = run_child(REPORT, "SEAMS_LANG_LIB" => LANG_FILE, "SEAMS_LIB" => CAPI_FILE)
    check_report(child; lang = LANG_FILE, capi = CAPI_FILE, jll_loaded = false)

    child = run_child(REPORT, "SEAMS_LIB" => CAPI_FILE; preference = LANG_FILE)
    check_report(child; lang = LANG_FILE, capi = CAPI_FILE, jll_loaded = false)

    # The environment variable wins over the preference.
    child = run_child(REPORT, "SEAMS_LANG_LIB" => LANG_FILE, "SEAMS_LIB" => CAPI_FILE;
                      preference = MISSING_FILE)
    check_report(child; lang = LANG_FILE, capi = CAPI_FILE, jll_loaded = false)
end

@testset "set_library! writes and clears the preference" begin
    project = mktempdir()
    child = run_child("using Dseams; Dseams.set_library!($(repr(LANG_FILE)))"; project)
    @test child.ok
    written = TOML.parsefile(joinpath(project, "LocalPreferences.toml"))
    @test written["Dseams"]["libseams_lang"] == LANG_FILE
    child = run_child("using Dseams; Dseams.set_library!(nothing)"; project, preference = LANG_FILE)
    @test child.ok
    written = TOML.parsefile(joinpath(project, "LocalPreferences.toml"))
    @test !haskey(get(written, "Dseams", Dict()), "libseams_lang")
end

# A setting that names no library is an error, even where libseams_jll could
# have answered: another engine would give results the user did not ask for.
@testset "a wrong setting is an error, not another engine" begin
    child = run_child("using Dseams; Dseams.engine_version()", "SEAMS_LANG_LIB" => MISSING_FILE)
    @test !child.ok
    @test occursin("SEAMS_LANG_LIB", child.err)
    @test occursin(MISSING_FILE, child.err)
    @test occursin("unset it", child.err)

    child = run_child("using Dseams; Dseams.engine_version()"; preference = MISSING_FILE)
    @test !child.ok
    @test occursin("the libseams_lang preference", child.err)
    @test occursin(MISSING_FILE, child.err)
    @test occursin("Dseams.set_library!(nothing)", child.err)

    child = run_child("using Dseams; System()", "SEAMS_LIB" => MISSING_FILE)
    @test !child.ok
    @test occursin("SEAMS_LIB", child.err)
    @test occursin(MISSING_FILE, child.err)
end

# An empty variable is one that is not set.
@testset "libseams_jll answers when nothing is named" begin
    for settings in ((), ("SEAMS_LANG_LIB" => "", "SEAMS_LIB" => ""))
        if JLL_HAS_BUILD
            child = run_child(REPORT, settings...)
            child.ok || @error "the child failed:\n$(child.err)"
            @test child.ok
            child.ok || continue
            @test child.out[1] == JLL.libseams_lang_path
            @test child.out[2] == JLL.libseams_path
            # The engine is the one the package version names.
            @test VersionNumber(child.out[3]) == Base.thispatch(pkgversion(JLL))
            @test child.out[4:5] == ["0", "true"]
        else
            child = run_child("using Dseams; Dseams.engine_version()", settings...)
            @test !child.ok
            @test occursin("libseams_jll has no build", child.err)
        end
    end
end

@testset "the loader path answers where libseams_jll has no build" begin
    loader = join(unique([dirname(LANG_FILE); dirname(CAPI_FILE); ENGINE_DIRS; LOADER_DIRS]), SEPARATOR)
    child = run_child(REPORT, LOADER_PATH => loader; packages = (NO_BUILD,))
    check_report(child; lang = "libseams_lang", capi = "libseams", jll_loaded = true)
end

@testset "no engine names what was tried and what to do" begin
    child = run_child("using Dseams; Dseams.engine_version()"; packages = (NO_BUILD,))
    @test !child.ok
    for text in ("SEAMS_LANG_LIB", "libseams_lang preference", "libseams_jll has no build for $(Sys.MACHINE)",
                 "loader path", "seams-core", "Dseams.set_library!")
        @test occursin(text, child.err)
    end

    child = run_child("using Dseams; System()"; packages = (NO_BUILD,))
    @test !child.ok
    for text in ("SEAMS_LIB", "libseams_jll has no build for $(Sys.MACHINE)", "loader path", "seams-core")
        @test occursin(text, child.err)
    end

    # A local libseams_lang needs the libseams of the same build beside it.
    child = run_child("using Dseams; System()", "SEAMS_LANG_LIB" => LANG_FILE)
    @test !child.ok
    @test occursin("SEAMS_LIB", child.err)
    @test occursin("same build", child.err)
end

# dev/libseams_jll binds the engine of one release. The version of the
# package, the URL and the engine move together.
@testset "dev/libseams_jll binds the release of its version" begin
    dir = joinpath(pkgdir(Dseams), "dev", "libseams_jll")
    version = split(TOML.parsefile(joinpath(dir, "Project.toml"))["version"], '+')[1]
    @test version == TOML.parsefile(joinpath(pkgdir(Dseams), "Project.toml"))["version"]
    entries = TOML.parsefile(joinpath(dir, "Artifacts.toml"))["libseams"]
    @test !isempty(entries)
    for entry in entries, download in entry["download"]
        @test startswith(download["url"],
                         "https://github.com/d-SEAMS/seams-core/releases/download/v$(version)/libseams-$(version)-")
    end
end

if JLL_HAS_BUILD
    # An install prefix named in Overrides.toml replaces the artifact.
    @testset "Overrides.toml replaces the artifact" begin
        prefix = mktempdir()
        symlink(dirname(JLL.libseams_lang_path), joinpath(prefix, "lib"))
        depot = mktempdir()
        mkpath(joinpath(depot, "artifacts"))
        write(joinpath(depot, "artifacts", "Overrides.toml"),
              "[$(Dseams._JLL.uuid)]\nlibseams = $(repr(prefix))\n")
        depots = join((depot, DEPOT_PATH...), SEPARATOR)
        child = run_child(REPORT, "JULIA_DEPOT_PATH" => depots)
        child.ok || @error "the child failed:\n$(child.err)"
        @test child.ok
        @test child.out[1:2] == joinpath.(prefix, "lib", basename.((JLL.libseams_lang_path, JLL.libseams_path))) |> collect
    end
end
