# P4.T2 Java Naming Extractor

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P4.T1
Parallel with: P4.T3, P4.T4

## Objective

Turn raw JVM launches into developer-meaningful names with explicit confidence.

## Scope

Support a naming pipeline that can detect:

1. `-jar` launches
2. Main-class launches
3. Gradle daemon patterns
4. Spring Boot launch styles
5. Project or folder fallback

## Expected Outputs

1. Java naming extractor
2. Display name, subtitle, and confidence outputs
3. Specimen tests for each supported fixture type

## Constraints

1. Prefer truthful weak names over fancy wrong names.
2. Keep extractor stages composable and separately testable.
3. Do not walk the filesystem in the hot path.

## Work Plan

1. Parse JVM launch context from the command-line corpus.
2. Implement extractor stages in descending confidence order.
3. Add fixture-backed tests for jar, classpath, Gradle, and Spring Boot cases.
4. Document the fallback behavior when launch context is incomplete.

## Validation Loop

1. Run the extractor over all Java fixtures.
2. Confirm `java` no longer appears as the primary name for supported fixtures.
3. Downgrade confidence on ambiguous launches instead of inventing identity.

## Artifact Requirement

Java specimen tests and a small corpus note for ambiguous cases.

## Done When

1. Java fixtures display meaningful names.
2. Confidence values reflect the quality of the inference.
3. The extractor is stable enough for runtime-group UI work.

## Handoff

Update `progress.txt`, then notify P4.T5 owners.
