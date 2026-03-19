# P4.T4 Project-Root Inference

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P1.T5, P4.T1
Parallel with: P4.T2, P4.T3

## Objective

Infer stable project roots for runtime workloads without paying a filesystem-walk penalty in the hot loop.

## Scope

Infer project roots from:

1. Script path ancestry
2. `package.json`
3. `.git`
4. Gradle files

## Expected Outputs

1. Cached project-root inference component
2. Repo or project naming hooks for runtime extractors
3. Tests or corpus notes proving stable behavior

## Constraints

1. Never walk the filesystem in the hot sampling loop.
2. Cache results by executable path or working directory.
3. Make failure to infer a root explicit.

## Work Plan

1. Define the cache key and invalidation model.
2. Build bounded filesystem discovery for likely project roots.
3. Connect inferred project roots to runtime naming outputs.
4. Cover both success and fallback cases with tests or corpus examples.

## Validation Loop

1. Re-run inference over the fixture matrix and confirm results are stable across samples.
2. Measure the added overhead and keep it off the hot path.
3. Confirm missing project roots fail gracefully.

## Artifact Requirement

Project inference tests or a markdown note with representative corpus examples.

## Done When

1. Runtime processes can inherit stable project context.
2. Filesystem discovery is cached and bounded.
3. The hot loop remains clean.

## Handoff

Update `progress.txt`, then notify P4.T5 and later runtime-group UI work.
