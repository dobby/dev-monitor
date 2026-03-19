# P1.T4 CPU Sampling Spike

Owner: Bridge / Sampling
Status: NOT_STARTED
Depends on: P1.T1
Parallel with: P1.T2, P1.T3, P1.T5

## Objective

Research and select the public CPU sampling path for the PoC before UI and totals rely on it.

## Scope

This is a research spike, not final production polish. The task must:

1. Prototype candidate public CPU approaches in a small harness.
2. Measure syscall count, update latency, correctness of top processes, and churn behavior.
3. Produce an ADR that records the chosen formula and known inaccuracies.

## Expected Outputs

1. Benchmark harness or CLI spike
2. Measured comparison note
3. CPU ADR

## Constraints

1. Do not ship hidden guesswork as "exact" CPU.
2. Keep the implementation behind `MonitorBridge` so it can change later.
3. Choose the best supportable public path, not the cleverest one.

## Work Plan

1. Build a harness that samples process CPU deltas and host CPU denominators.
2. Measure the candidate approaches under normal load and fixture churn.
3. Write down the tradeoffs and pick one path for the PoC.

## Validation Loop

1. Compare the candidate outputs against known busy processes and Activity Monitor sanity checks.
2. Re-run under churn to see where noise or gaps appear.
3. If no option is good enough, document the uncertainty and choose the least misleading path.

## Artifact Requirement

The CPU ADR and the benchmark note are mandatory visible artifacts.

## Done When

1. A CPU path is selected for the PoC.
2. Its known inaccuracies are documented.
3. Later tasks can use CPU metrics without reopening the architecture question.

## Handoff

Update `progress.txt`, then notify P2.T2, P2.T4, and P6.T1 owners.
