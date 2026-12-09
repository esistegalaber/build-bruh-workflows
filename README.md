# Build Bruh workflows

The shared CI stages of the Build Bruh repos: reusable workflows (`on: workflow_call`, a stage is a job) and composite
actions (a stage is a group of steps in the calling repo's job). A project repo's CI is built from these stages plus
local steps only it needs; the stages only call the repo's own commands (`./mvnw`, `npm`, `go`, its scripts), so every
build, test and check still runs locally without this repo.

Background: [Build every repo's CI from one catalogue of shared, versioned stages](https://github.com/esistegalaber/build-bruh-planning/issues/18).

## Stage catalogue

**Draft:** a first skeleton to show the shape. Nothing calls it yet, and nothing is released.

| Stage | Kind | File | What it does | Inputs | Used by |
|---|---|---|---|---|---|
| Maven build | composite action | `.github/actions/maven-build` | JDK 25, `./mvnw -B verify`, Trivy `fs` on `~/.m2`, uploads the jar | `packages-token`, `version`, `artifact` | API, MCP, DSL (planned) |
| Coverage gate | composite action | `.github/actions/coverage-gate` | diff-cover on the changed lines of the run's range | `report`, `src-roots`, `fail-under` | API, UI (planned) |
| Security | reusable workflow | `.github/workflows/security.yml` | Semgrep on the production code, gitleaks on the run's commits | `semgrep-config`, `semgrep-paths`, `semgrep-excludes` | all (planned) |
| Image | reusable workflow | `.github/workflows/image.yml` | packs the tested artifact, Trivy, non-root and licence checks, the repo's smoke script, publishes to GHCR | `artifact`, `artifact-path`, `description`, `licence`, `smoke-script`, `publish` | API, UI, MCP (planned) |
| Image cleanup | reusable workflow | `.github/workflows/image-cleanup.yml` | prunes untagged and old `sha-<7>` images | `package`, `keep` | API, UI (planned) |
| Workflow lint | reusable workflow | `.github/workflows/workflow-lint.yml` | actionlint and zizmor on the caller's workflows and actions | none | all, and this repo (`ci.yml`) |

### Two kinds of stage

- **Reusable workflow** (`on: workflow_call`): a whole job with its own runner and workspace. The caller writes
  `uses: owner/repo/.github/workflows/x.yml@ref` on a *job*. Good for stages that stand alone (security, image).
  The job's permissions can't exceed what the calling job grants.
- **Composite action** (`runs: using: composite`): steps inside the caller's job. The caller writes
  `uses: owner/repo/.github/actions/x@ref` on a *step*. Good for steps that share the job's workspace with what
  comes before or after them (the build, then the coverage gate, then the repo's own steps). Secrets aren't
  visible to it; they come in as inputs.

### How a project repo uses them

`examples/build-bruh-api/` shows build-bruh-api on the catalogue (not run here):

- **`check.yml`**: PRs and pushes. A `build` job made of the Maven build and coverage gate actions plus the
  repo's own steps (the API docs), and the `security` and `workflow-lint` stages as jobs. It is also
  `workflow_call`able.
- **`release.yml`**: release tags and hand-started `main` runs. Calls `check.yml` first, then the Image stage with
  `needs: check`: the image packs the jar that check built and tested, only after every check passed. Only this
  workflow holds `packages: write`.
- **`Dockerfile`**: build once, promote. It packs `target/*.jar` and compiles nothing, so one Dockerfile serves CI
  and `./mvnw package && docker build .` locally.

### Still open in the draft

- **Pinning:** the examples use `@main`; the real callers pin a release's full commit SHA with the version as a
  comment.
- **Trivy's version is set twice** (the Image stage and the Maven build action). A reusable workflow can't read a
  file from this repo without checking it out at its own ref, so "one place" needs a way to do that, or Trivy
  `fs` moves into one stage.
- **The smoke test moves into each repo** (`ci/smoke.sh <image>`) so it runs locally too; today it is inline YAML.
- **Node and Go builds** stay local to the UI and the CLI until a second repo shares them.

## Access

The repo is private. Its Actions access is opened to the owner's repositories (Settings → Actions → General →
Access), so the private project repos can call its workflows and actions.
