# P1.T5 Command-Line And CWD Acquisition Spike

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P1.T1
Parallel with: P1.T2, P1.T3, P1.T4

## Objective

Determine what launch context can be gathered publicly and reliably enough to support naming and runtime grouping.

## Scope

Research acquisition of:

1. `argv`
2. Raw command line
3. Current working directory

Record behavior for:

1. Self
2. Same-user processes
3. Other-user processes

## Expected Outputs

1. Specimen corpus of command-line and cwd samples
2. Fallback chain for missing launch context
3. Confidence flags for each acquisition path

## Constraints

1. Use public APIs only.
2. Start confidence tracking here instead of bolting it on later.
3. Do not assume other-user visibility that the system does not guarantee.

## Work Plan

1. Sample launch context across the fixture matrix and common desktop apps.
2. Record what is available, missing, or ambiguous.
3. Define the fallback chain: app metadata, executable basename, path-derived project name, then unknown.

## Validation Loop

1. Compare corpus quality across Java, Node, browsers, and CLI tools.
2. Mark confidence explicitly where launch context is partial.
3. If the acquisition path is too flaky for a category, capture that limitation in the corpus note.

## Artifact Requirement

The command-line specimen corpus is the required artifact.

## Done When

1. A corpus exists for the fixture matrix.
2. Confidence scoring and fallbacks are defined.
3. Runtime naming tasks have a grounded input contract.

## Handoff

Update `progress.txt`, then notify P4.T1, P4.T4, and P4.T5 owners.
