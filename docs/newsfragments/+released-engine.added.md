`dev/develop_jll.jl` sets up the released engine: `dev/libseams_jll`
downloads the x86_64 Linux tarball of the matching seams-core release and
checks its hashes, so a checkout runs without a local seams-core build.
