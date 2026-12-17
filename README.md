# Build Bruh workflows

The shared CI stages of the Build Bruh repos: reusable workflows (`on: workflow_call`, a stage is a job) and composite
actions (a stage is a group of steps in the calling repo's job). A project repo's CI is built from these stages plus
local steps only it needs; the stages only call the repo's own commands (`./mvnw`, `npm`, `go`, its scripts), so every
build, test and check still runs locally without this repo.

Background: [Build every repo's CI from one catalogue of shared, versioned stages](https://github.com/esistegalaber/build-bruh-planning/issues/18).

## Stage catalogue

| Stage | Kind | File | Used by |
|---|---|---|---|
| [Maven build](#maven-build) | composite action | `.github/actions/maven-build` | API, MCP |
| [Dependency scan](#dependency-scan) | composite action | `.github/actions/dependency-scan` | API, UI, MCP, CLI |
| [Coverage gate](#coverage-gate) | composite action | `.github/actions/coverage-gate` | API, UI, MCP, CLI |
| [Sonar](#sonar) | composite action (Maven or the scan action) | `.github/actions/sonar` | API |
| [Security](#security) | reusable workflow | `.github/workflows/security.yml` | API, UI, MCP, CLI |
| [Image](#image) | reusable workflow | `.github/workflows/image.yml` | API, UI, MCP |
| [Image cleanup](#image-cleanup) | reusable workflow | `.github/workflows/image-cleanup.yml` | API, UI, MCP |
| [Register build](#register-build) | reusable workflow | `.github/workflows/register-build.yml` | none yet |
| [Workflow lint](#workflow-lint) | reusable workflow | `.github/workflows/workflow-lint.yml` | API, UI, MCP, CLI, this repo |

"Used by" is the plan; a repo is listed once it has moved. In the snippets, `<sha>` is the release's full commit SHA and
`vX.Y.Z` its version (see "Moving to a new version").

### Two kinds of stage

- **Reusable workflow** (`on: workflow_call`): a whole job with its own runner and workspace. The caller writes
  `uses: owner/repo/.github/workflows/x.yml@ref` on a *job*. Good for stages that stand alone (security, image).
  The job's permissions can't exceed what the calling job grants.
- **Composite action** (`runs: using: composite`): steps inside the caller's job. The caller writes
  `uses: owner/repo/.github/actions/x@ref` on a *step*. Good for steps that share the job's workspace with what
  comes before or after them (the build, then the scan and the coverage gate, then the repo's own steps). Secrets
  aren't visible to it; they come in as inputs.

### Maven build

JDK 25 with the Maven cache, `./mvnw -B verify`, and optionally the jar uploaded for the Image stage. On a tag run
(`github.ref` = `refs/tags/vX.Y.Z`, also when called through another workflow) the build gets `-Drevision=X.Y.Z`; on any
other ref the pom's version stays. No scan: that is the Dependency scan.

| Input | Meaning |
|---|---|
| `packages-token` | Token that reads GitHub Packages; empty when the repo needs none (default `''`) |
| `artifact` | Name to upload `target/*.jar` under, retention one day; empty uploads nothing |

```yaml
- uses: esistegalaber/build-bruh-workflows/.github/actions/maven-build@<sha> # vX.Y.Z
  with:
    packages-token: ${{ secrets.PACKAGES_TOKEN }}
    artifact: app-jar
```

### Dependency scan

Trivy `fs` on the dependencies, HIGH and CRITICAL findings that have a fix. A finding fails the run. Put it after the
build, so it sees what the build filled in (Maven: `~/.m2`).

| Input | Meaning |
|---|---|
| `scan-ref` | Path to scan (default `.`) |
| `skip-dirs` | Directories to leave out, comma-separated (default none) |

```yaml
- uses: esistegalaber/build-bruh-workflows/.github/actions/dependency-scan@<sha> # vX.Y.Z
  with:
    skip-dirs: target
```

### Coverage gate

diff-cover on the changed lines of the run's range (a push's before..after, `origin/main` on a new branch, a PR's
base..head). Fails under the threshold; the report goes to the run's summary. Needs the whole history (checkout with
`fetch-depth: 0`). Skipped on tags and hand-started runs.

| Input | Meaning |
|---|---|
| `report` | Coverage report (JaCoCo XML, Cobertura or LCOV), required |
| `src-roots` | Source roots, space-separated, required |
| `fail-under` | Minimum changed-line coverage in percent (default `80`) |

```yaml
- uses: esistegalaber/build-bruh-workflows/.github/actions/coverage-gate@<sha> # vX.Y.Z
  with:
    report: target/site/jacoco/jacoco.xml
    src-roots: src/main/java
```

### Sonar

The input `scanner` picks how the analysis runs; both read `SONAR_TOKEN` from the input and `GITHUB_TOKEN` from the run
(pull request decoration).

- **`maven` (default):** `./mvnw -B sonar:sonar` on the workspace the Maven build left behind (`target/`, the JaCoCo
  report), so it is a step after the Maven build in the same job. The caller's pom holds `sonar-maven-plugin` and the
  `sonar.*` properties; the stage pins no Sonar version.
- **`cli`:** SonarSource's scan action (pinned by commit SHA in the stage, bumped by Dependabot), for repos without Maven
  (Go, npm). The caller's `sonar-project.properties` holds the project key, organisation, sources and coverage paths, as
  the pom does for `maven`. It is a step after the tests wrote the coverage report; check out with `fetch-depth: 0`
  so Sonar sees the history.

An unknown `scanner` value fails the step.

**Skips:** the step does nothing, and doesn't fail, on a `refs/tags/v*` run (each tag would become a Sonar branch), with an
empty `sonar-token` (Dependabot and fork PRs get no secrets) and in a private repo (outside SonarCloud's free plan, so a
caller can merge the step before it goes public); the same for both scanners. Sonar's quality gate stays informational; the Coverage gate is the
enforced check.

| Input | Meaning |
|---|---|
| `sonar-token` | SonarCloud token, required; may be empty, then the step does nothing |
| `scanner` | `maven` or `cli` (default `maven`, so a caller without the input is unchanged) |
| `packages-token` | Token that reads GitHub Packages, for a pom that resolves from there, `maven` only (default `''`) |

```yaml
- uses: esistegalaber/build-bruh-workflows/.github/actions/sonar@<sha> # vX.Y.Z
  with:
    sonar-token: ${{ secrets.SONAR_TOKEN }}
```

A repo without Maven (its `sonar-project.properties` next to the workflows):

```yaml
- uses: esistegalaber/build-bruh-workflows/.github/actions/sonar@<sha> # vX.Y.Z
  with:
    scanner: cli
    sonar-token: ${{ secrets.SONAR_TOKEN }}
```

### Security

Semgrep on the production code, gitleaks on the commits the run covers (the checkout on tags and hand-started
runs). Each step runs even when an earlier one failed. Suppressions go into the calling repo's `.semgrepignore` and
`.gitleaksignore`.

| Input | Meaning |
|---|---|
| `semgrep-config` | Semgrep rule sets, space-separated, required (e.g. `p/default p/java`) |
| `semgrep-paths` | Paths to scan, space-separated, required (the production code only) |
| `semgrep-excludes` | Glob patterns to leave out, space-separated (default none) |

```yaml
security:
  permissions:
    contents: read
  uses: esistegalaber/build-bruh-workflows/.github/workflows/security.yml@<sha> # vX.Y.Z
  with:
    semgrep-config: p/default p/java
    semgrep-paths: src/main
```

### Image

Build once, promote: downloads the artifact an earlier job of the run built and tested, builds the image from the
repo's Dockerfile (which packs the artifact and compiles nothing), scans it with Trivy, checks that it doesn't run as
root and carries the licence label, and pushes it only with `publish: true`. No smoke test. The caller decides when
it runs and lists every check job in `needs`, so an image is built only after every check passed. Publishing needs
`packages: write`, which the calling job must grant.

**Published images are public**: they are pulled without a login. A package that is published for the first time is
private, so it needs a one-time switch to public (Package settings → Change visibility → Public); that covers all its
tags. With `publish: true`, the stage checks after the push that the first tag can be pulled without credentials
(`docker buildx imagetools inspect` with an empty Docker config). If it can't, the run fails with an error that names
the package and the fix. The push has happened, so the image isn't lost; the red run only flags the setting.

| Input | Meaning |
|---|---|
| `artifact` | Name of the workflow artifact that holds the tested build output, required |
| `artifact-path` | Where the Dockerfile expects it in the checkout (e.g. `target`, `dist`), required |
| `description` | OCI description label, required |
| `licence` | OCI licence label, checked on the built image (default `MIT`) |
| `publish` | Push to GHCR (default `false`) |

```yaml
image:
  needs: [ check ]
  permissions:
    contents: read
    packages: write
  uses: esistegalaber/build-bruh-workflows/.github/workflows/image.yml@<sha> # vX.Y.Z
  with:
    artifact: app-jar
    artifact-path: target
    description: "Build Bruh REST API: builds, build sets, servers and deployments"
    publish: true
```

### Image cleanup

Deletes untagged images and all but the newest `sha-<7>` images of `main`; release tags, `main` and `latest` stay.

| Input | Meaning |
|---|---|
| `package` | The GHCR package (the repo name), required |
| `keep` | How many `sha-<7>` images to keep (default `20`) |

```yaml
cleanup:
  permissions:
    packages: write
  uses: esistegalaber/build-bruh-workflows/.github/workflows/image-cleanup.yml@<sha> # vX.Y.Z
  with:
    package: build-bruh-api
```

### Register build

Registers the run's build in Build Bruh (`bruh build register`) as its own job, once the artifact is published. The
project is the calling repo's name, the branch `main` (also on a tag run: a tag isn't a branch) and the build number
the caller's `github.run_number`, so build `#42` in Build Bruh is run `#42` on the Actions page. Numbers have gaps
(a run that fails before registering uses its number); a re-run keeps its number, so if the first attempt registered, the
re-run is refused and only warns.

**It never fails its caller.** No token, a failed download or checksum, a refused request (`bruh` exit `1`), a bad
configuration (`2`) or an unreachable API (`3`) each end the job green with one `::warning::` naming the cause, and
`build-id` is empty. A broken prod API must not block the release that fixes it. `bruh` is pinned by version and
SHA-256 in the stage's `env` and downloaded anonymously from build-bruh-cli's releases; the token only lives in the step's
environment and is never printed.

| Input | Meaning |
|---|---|
| `artifact` | Where to get the artifact, one string: the image reference, the release URL or the package coordinates; no `artifact` key if empty (default `''`) |
| `data` | More build data, one `key=value` per line (a dot in the key nests); a key given here replaces the stage's (default `''`) |
| `url` | Root URL of the Build Bruh instance (default `https://api.build-bruh.org`) |

| Secret | Meaning |
|---|---|
| `BRUH_TOKEN` | The Team token; not required, without it the stage only warns |

| Output | Meaning |
|---|---|
| `build-id` | The id of the registered build; empty when nothing was registered |

The build's data:

| Key | Value | Written by |
|---|---|---|
| `git.sha` | the commit (`github.sha`) | the stage |
| `version` | `X.Y.Z` on a `vX.Y.Z` tag (`-rc.N` kept), else `sha-<7>` | the stage |
| `run` | the Actions run URL | the stage |
| `artifact` | the `artifact` input, if not empty | the caller |
| any other | the lines of the `data` input | the caller |

`ci.yml` proves the failure paths on every push (no token, an unreachable API). The success path needs a running API
and is confirmed by a real release run.

```yaml
register:
  needs: [ image ]
  uses: esistegalaber/build-bruh-workflows/.github/workflows/register-build.yml@<sha> # vX.Y.Z
  with:
    artifact: ghcr.io/esistegalaber/build-bruh-api:${{ github.ref_name }}
  secrets:
    BRUH_TOKEN: ${{ secrets.BRUH_TOKEN }}
```

### Workflow lint

actionlint (syntax, expressions, shellcheck on `run:` scripts) and zizmor (template injection, over-broad
permissions, credentials left in checkouts) on the caller's workflows and actions. A finding fails the run. No inputs.

```yaml
workflow-lint:
  permissions:
    contents: read
  uses: esistegalaber/build-bruh-workflows/.github/workflows/workflow-lint.yml@<sha> # vX.Y.Z
```

### A full project repo

A repo's CI is a `check.yml` (PRs and pushes to `main`, also `workflow_call`) and, where it publishes, a
`release.yml` (`vX.Y.Z` tags, hand-started runs on `main`) that calls `check.yml` and then the Image stage. Only
`release.yml` holds `packages: write`. The full reference, once moved: build-bruh-api's `check.yml` and
`release.yml`.

## Tool versions

Trivy, gitleaks, Semgrep, actionlint, zizmor, diff-cover and `bruh` (with its SHA-256) aren't bumped by Dependabot, so each is set where it is
used here, and no project repo sets one. `scripts/check-versions.sh` (no arguments, also run by `ci.yml`) fails,
naming the files, when a tool has more than one distinct version or when its pattern finds none. Bump a tool in every
place the script lists; a new tool or a renamed variable needs a new or changed pattern in the script.

## Moving to a new version

A project repo references a stage by a release's full commit SHA with the version as a comment:
`uses: esistegalaber/build-bruh-workflows/.github/workflows/image.yml@<sha> # vX.Y.Z`.

- **Dependabot:** the repo's `github-actions` updates open a PR that bumps the SHA and the comment. This repo is public,
  so Dependabot reads it like any action: no token, no Dependabot secret and no `git` registry in the calling repo.
  A caller that still has the `BUILD_BRUH_WORKFLOWS_TOKEN` secret and a `git` registry from the private days can drop
  both.
- **By hand (the fallback):** take the SHA of the release's tag (`gh api repos/esistegalaber/build-bruh-workflows/commits/vX.Y.Z --jq .sha`),
  replace the SHA and the `# vX.Y.Z` comment in every `uses:` line of this repo, read the release notes for changed
  inputs, and push a bump commit or a PR.

This repo's own Dependabot (`.github/dependabot.yml`, weekly) bumps the actions the stages use, in the workflows and
in `.github/actions/*`.

## Releasing

A tag `vX.Y.Z` on `main`, made as a GitHub release, once `ci.yml` is green on `main`:

```bash
gh release create vX.Y.Z --generate-notes -R esistegalaber/build-bruh-workflows
```

- **Notes:** name each stage that changed (edit the generated notes).
- **Version:** while 0.x, a change that breaks a stage's inputs (a renamed or removed input, a new required one)
  bumps the minor, anything else the patch. From 1.0 it is semver.

## Access

The repo is public, so any repository can call its workflows and actions; no Actions access setting and no token is
needed. It holds no secrets, only pinned tools.

## Licence

MIT, see `LICENSE`, from the release after `v0.3.0` on. Releases up to `v0.3.0` were published under Apache-2.0.
