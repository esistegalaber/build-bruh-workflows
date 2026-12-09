# Build Bruh workflows

The shared CI stages of the Build Bruh repos: reusable workflows (`on: workflow_call`, a stage is a job) and composite
actions (a stage is a group of steps in the calling repo's job). A project repo's CI is built from these stages plus
local steps only it needs; the stages only call the repo's own commands (`./mvnw`, `npm`, `go`, its scripts), so every
build, test and check still runs locally without this repo.

Background: [Build every repo's CI from one catalogue of shared, versioned stages](https://github.com/esistegalaber/build-bruh-planning/issues/18).

## Stage catalogue

None yet.

## Access

The repo is private. Its Actions access is opened to the owner's repositories (Settings → Actions → General →
Access), so the private project repos can call its workflows and actions.
