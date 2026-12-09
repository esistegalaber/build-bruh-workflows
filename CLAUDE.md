# CLAUDE.md

Shared CI stages for the Build Bruh project repos: reusable workflows and composite actions. What each stage does and
who uses it: `README.md` (the stage catalogue).

## Gotchas

- **Private, with Actions access for the owner's repos:** without that setting a project repo's call to a stage fails
  with "workflow was not found". A public repo can't call into this one.
- **Every stage only calls the project repo's own commands**, so the project stays buildable and checkable on its own.
- **A new or changed stage updates the catalogue** in `README.md`, including which repos use it.
