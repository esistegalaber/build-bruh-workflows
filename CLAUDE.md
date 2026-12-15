# CLAUDE.md

Shared CI stages for the Build Bruh project repos: reusable workflows and composite actions. What each stage does and
who uses it: `README.md` (the stage catalogue).

## Gotchas

- **Private, with Actions access for the owner's repos:** without that setting a project repo's call to a stage fails
  with "workflow was not found". A public repo can't call into this one.
- **Every stage only calls the project repo's own commands**, so the project stays buildable and checkable on its own.
- **A new or changed stage updates the catalogue** in `README.md`, including its inputs and which repos use it.
- **Tool versions Dependabot doesn't manage** (Trivy, gitleaks, Semgrep, actionlint, zizmor, diff-cover, `bruh`) are set where
  they are used. `scripts/check-versions.sh` (also in `ci.yml`) fails when one tool has two versions, or when its
  pattern finds none. A new tool or a renamed variable means a new or changed pattern there.
- **Callers' Dependabot needs a token to read this repo:** without the Dependabot secret `BUILD_BRUH_WORKFLOWS_TOKEN`
  (fine-grained, Contents read-only on this repo) and a `git` registry, a caller's `github_actions` run fails and
  bumps nothing; a repo's secret expires and is renewed in every calling repo (`README.md`, "Moving to a new version").
- **Register build never fails its caller:** every problem is a `::warning::` and an empty `build-id`, because a broken
  prod API must not block its own fix. `bruh` is pinned by version and SHA-256 in the stage's `env`; `ci.yml` proves
  the failure paths, only a real release run the success path.
- **Dependabot needs the `directories` glob:** `directory: /` doesn't reach `.github/actions/*`.
- **Releases:** a tag `vX.Y.Z` on `main`, notes naming each changed stage; while 0.x, a change that breaks a
  stage's inputs bumps the minor. Callers pin the release's commit SHA (`README.md`, "Releasing").
- **Lint:** actionlint and zizmor (`workflow-lint.yml`, run on this repo by `ci.yml`); `.github/zizmor.yml` says why
  each rule is off.
