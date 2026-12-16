# to run the documentation generation:
# julia --project=docs docs/make.jl
# Append (not prepend): docs/Manifest.toml must win for shared deps; the repo root is only
# needed to find the local package (ct-conventions SITE18).
push!(LOAD_PATH, joinpath(@__DIR__))
push!(LOAD_PATH, joinpath(@__DIR__, ".."))

# GR without a display
ENV["GKSwstype"] = "100"

using Documenter
using DocumenterVitepress
using Plots

# DocumenterVitepress prefers PNG to SVG: disable PNG so that the figures are saved as SVG
# (ct-conventions SITE12).
Base.showable(::MIME"image/png", ::Plots.Plot) = false

# The router of VitePress takes a link to a file of unknown extension for a page, and shows
# its 404 page on a click: declare the extension of the files served from `src/public/`.
ENV["VITE_EXTRA_EXTENSIONS"] = "toml"

# For reproducibility: VitePress drops a `.toml` linked from a page, so the files are served
# from `src/public/` (copied verbatim to the site root); the copy in `src/assets/` is there
# for the link checker of Documenter.
const PUBLIC = mkpath(joinpath(@__DIR__, "src", "public"))
mkpath(joinpath(PUBLIC, "assets"))
for f in ("Manifest.toml", "Project.toml")
    cp(joinpath(@__DIR__, f), joinpath(@__DIR__, "src", "assets", f); force=true)
    cp(joinpath(@__DIR__, f), joinpath(PUBLIC, "assets", f); force=true)
end
# Since `src/public/` exists, DocumenterVitepress does not copy the logo itself.
cp(joinpath(@__DIR__, "src", "assets", "logo.svg"), joinpath(PUBLIC, "logo.svg"); force=true)

# For binder
using Literate
OUTPUT_MD = joinpath(@__DIR__, "src")
OUTPUT_NB = joinpath(@__DIR__, "src", "notebooks")
OUTPUT_JL = joinpath(@__DIR__, "src", "scripts")
files = ["index.jl", "bistable.jl", "oscillator.jl"]
function markdown_postprocess(content)
    content = replace(content, "gh-pages?filepath=" => "gh-pages?urlpath=%2Fdoc%2Ftree%2F") # change jupyter notebook to jupyter lab
    return content
end
# On CI, Literate finds the addresses of the notebooks; elsewhere it writes `<unknown>`, which
# VitePress cannot parse: give them.
const LITERATE_CONFIG = if haskey(ENV, "CI")
    Dict{String,Any}()
else
    Dict{String,Any}(
        "nbviewer_root_url" => "https://nbviewer.org/github/agustinyabo/PWLdynamics.jl/blob/gh-pages/dev",
        "binder_root_url" => "https://mybinder.org/v2/gh/agustinyabo/PWLdynamics.jl/gh-pages?filepath=dev",
    )
end
for file in files
    INPUT = joinpath(@__DIR__, "src-literate", file)
    Literate.markdown(
        INPUT, OUTPUT_MD; postprocess=markdown_postprocess, config=LITERATE_CONFIG
    )
    Literate.notebook(INPUT, OUTPUT_NB; execute=true)
    Literate.script(INPUT, OUTPUT_JL)
end

# Files to copy
function copy_file(file, dir_source, dir_destination)
    cp(
        joinpath(@__DIR__, dir_source, file),
        joinpath(@__DIR__, dir_destination, file);
        force=true,
    )
    return nothing
end
files = ["bistable.png", "openloop.png"]
for file in files
    copy_file(file, "src-literate", "src")
    copy_file(file, "src-literate", joinpath("src", "notebooks"))
end

# VitePress only publishes what it knows: the notebooks opened by the badges are served from
# `src/public/`.
cp(OUTPUT_NB, joinpath(PUBLIC, "notebooks"); force=true)

repo_url = "github.com/agustinyabo/PWLdynamics.jl"

# Deploy decision, taken once (ct-conventions SITE13). PR previews are opt-in: CTActions sets
# DOCUMENTER_PUSH_PREVIEW to "true" on a pull request carrying the
# `documentation push preview` label.
push_preview = get(ENV, "DOCUMENTER_PUSH_PREVIEW", "false") == "true"
deploy_decision = Documenter.deploy_folder(
    Documenter.auto_detect_deploy_system();
    repo=repo_url,
    devbranch="main",
    devurl="dev",
    push_preview=push_preview,
)

makedocs(;
    warnonly=:cross_references,
    sitename="PWLdynamics",
    format=DocumenterVitepress.MarkdownVitepress(;
        repo=repo_url,
        devbranch="main",
        devurl="dev",
        sidebar_drawer=true,
        deploy_decision=deploy_decision,
    ),
    pages=[
        # index.md is the VitePress root: not listed here
        "Bistable toggle switch" => "bistable.md",
        "Damped genetic oscillator" => "oscillator.md",
    ],
)

bases_file = joinpath(@__DIR__, "build", "bases.txt")
if !deploy_decision.all_ok
    @info "Skipping deployment: the deployment criteria are not met, or no preview was requested."
elseif !isfile(bases_file)
    @info "Skipping deployment: no bases were built (prerelease with existing higher stable release)."
else
    DocumenterVitepress.deploydocs(;
        repo=repo_url * ".git", devbranch="main", push_preview=push_preview
    )
end
