# CLAUDE.md

Shared CI stages for the Build Bruh project repos: reusable workflows and composite actions. What each stage does and
who uses it: `README.md` (the stage catalogue).

## Gotchas

- **Public:** any repo can call the stages, and callers need no Actions access setting or Dependabot token. Keep secrets out of it.
- **Every stage only calls the project repo's own commands**, so the project stays buildable and checkable on its own.
- **A new or changed stage updates the catalogue** in `README.md`, including its inputs and which repos use it.
- **Tool versions Dependabot doesn't manage** (Trivy, gitleaks, Semgrep, actionlint, zizmor, diff-cover, `bruh`) are set where
  they are used. `scripts/check-versions.sh` (also in `ci.yml`) fails when one tool has two versions, or when its
  pattern finds none. A new tool or a renamed variable means a new or changed pattern there.
- **Register build never fails its caller:** every problem is a `::warning::` and an empty `build-id`, because a broken
  prod API must not block its own fix. `bruh` is pinned by version and SHA-256 in the stage's `env`; `ci.yml` proves
  the failure paths, only a real release run the success path.
- **One Sonar stage, two scanners:** input `scanner` is `maven` (default, `./mvnw -B sonar:sonar`) or `cli` (SonarSource's
  scan action, pinned by SHA, with the caller's `sonar-project.properties`); the skip rules are shared, an unknown value fails.
- **Image fails a publish that can't be pulled anonymously:** the images are public (Cloud Run and the acceptance tests pull
  without a login). A new package is private at first and must be made public once (Package settings → Change
  visibility → Public); until then the stage's pull check fails the run, after the push.
- **Dependabot needs the `directories` glob:** `directory: /` doesn't reach `.github/actions/*`.
- **Releases:** a tag `vX.Y.Z` on `main`, notes naming each changed stage; while 0.x, a change that breaks a
  stage's inputs bumps the minor. Callers pin the release's commit SHA (`README.md`, "Releasing").
- **Lint:** actionlint and zizmor (`workflow-lint.yml`, run on this repo by `ci.yml`); `.github/zizmor.yml` says why
  each rule is off.
