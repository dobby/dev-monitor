# Task File Contract

Every task file in this directory is a standalone work order for one agent or agent cluster.

## Required Reading Order

1. Read `docs/spec/monitor-app-spec.md`.
2. Read `docs/implementation/README.md`.
3. Read the specific task file.
4. Check `docs/implementation/progress.txt` for dependency status and task ownership.

## Required Execution Loop

1. Claim the task in `progress.txt`.
2. Reconfirm the task’s dependencies are complete.
3. Implement only the owned scope.
4. Produce the required artifact.
5. Run the validation loop until all checks pass.
6. If blocked, write an ADR or issue note and mark the task `BLOCKED`.
7. Move the task to `READY_FOR_REVIEW` only when the artifact and validation checklist are complete.
8. Mark the task `DONE` only after the human checkpoint for the phase is satisfied.

## Minimum Task Deliverable

Every completed task must leave behind all of the following:

1. The code or document change itself.
2. At least one visible artifact listed in the task file.
3. A `progress.txt` update showing the status transition.
4. If the task changes assumptions, an ADR or issue note explaining why.

## Block Rule

Do not silently swap architecture when blocked. Write one of:

1. ADR note if the architecture needs a decision.
2. Issue note if the task is blocked by missing input, OS behavior, or an unresolved dependency.
