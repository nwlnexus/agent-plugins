---
name: diagnose
description: Disciplined diagnosis of a hard bug, flaky failure or performance regression. Use when asked to debug, diagnose or find the cause of something broken, failing, throwing, slow or intermittent, or when a first fix attempt did not work. Builds a check that goes red on this exact bug before any theory, then minimises, ranks falsifiable hypotheses, probes one variable at a time, fixes with a regression test and cleans up.
---

# Diagnose

Hard bugs are found by a **red** check, not by reading code. Once you have one command that fails on this bug and
passes when it is gone, bisection, hypotheses and probes all just consume it. Without one, every theory is a guess.

Work the phases in order. Skip one only with a stated reason, written where the owner will see it.

## Redact first

You will show commands, output and captured artefacts. Put `<REDACTED>` in place of every secret, token, cookie
and auth header. Keep credentials in environment variables so they never appear in a command line. Quote only the
lines that carry the signal.

## Phase 1: a red check

Spend most of the effort here. Ways to build one, roughly in this order:

1. A failing test at whatever seam reaches the bug (unit, integration, end to end).
2. An HTTP call (`curl`, a short script) against a running service.
3. A CLI run with a fixture input, diffed against known-good output.
4. A headless browser script that drives the UI and asserts on the DOM, console or network.
5. A captured request, payload or event log replayed through the code path on its own.
6. A throwaway harness: the smallest slice of the system that runs the failing path in one call.
7. A property or fuzz loop for "sometimes wrong" output.
8. A bisection script for "worked at X, broken at Y" (`git bisect run`, or the same over versions or datasets).
9. A differential run: the same input through old and new, or two configs, with the outputs diffed.
10. A guided manual step, only when a person must act: give them an exact script to run and paste back.

Then tighten it: faster (skip unrelated setup, narrow the scope), sharper (assert the reported symptom, not "did not
crash"), deterministic (pin time, seed randomness, isolate files and network).

**Intermittent bugs:** aim for a higher reproduction rate, not a clean repro. Loop the trigger, run in parallel,
add load, narrow timing windows. A failure at 50% is debuggable; at 1% it is not yet.

**Done when** you can name one command that you have already run, with its redacted output shown, and it is:

- **red-capable**: it runs the real failing path and asserts the user's exact symptom;
- **deterministic**: the same verdict every run, or a pinned high rate for an intermittent bug;
- **fast**: seconds, not minutes;
- **unattended**: you can run it without a person, except through the guided script above.

No red check, no Phase 2. If you cannot build one, stop and say so: list what you tried and ask for access to an
environment that reproduces it, a redacted artefact (log dump, HAR file, core dump, recording with timestamps), or
permission to add temporary instrumentation.

## Phase 2: reproduce and minimise

Run the check and watch it go red. Confirm it shows the failure the user reported, not a nearby one: the wrong bug
gets the wrong fix. Capture the exact symptom (message, output, timing) for the later phases.

Then shrink the scenario: remove one input, caller, config value, data row or step at a time, rerunning after each
cut. **Done when** every remaining element is load-bearing: removing any one turns the check green.

## Phase 3: hypotheses

Write **3 to 5 ranked hypotheses** before testing any of them; a single hypothesis anchors on the first plausible
idea. Each one states its prediction:

> If <X> is the cause, then <changing Y> makes the failure go away (or <changing Z> makes it worse).

A hypothesis with no prediction is discarded or sharpened. Show the ranked list to the owner before testing, since
they often know what changed recently or what is already ruled out. Do not wait for an answer if they are away;
proceed with your ranking.

## Phase 4: probe

Each probe tests one prediction and changes **one variable at a time**. Prefer a debugger or REPL breakpoint, then
targeted logs at the boundaries that separate hypotheses. Tag every temporary log line with a unique prefix such as
`[DEBUG-a4f2]` so cleanup is one search.

For a performance regression, measure first: a baseline timing, profile or query plan, then bisect against it.

## Phase 5: fix with a regression test

Write the regression test before the fix, at a seam that reproduces the real failing pattern as it happens at the
call site. If the only available seam is too shallow to reproduce it (one caller where the bug needs several, a
unit test that cannot recreate the chain), a test there gives false confidence: record the missing seam as a
finding instead.

1. Turn the minimised scenario into a failing test and watch it fail.
2. Apply the fix and watch it pass.
3. Rerun the Phase 1 check against the original, unminimised scenario.

## Phase 6: clean up

Required before you report the bug as fixed:

- [ ] The Phase 1 check is green on the original scenario.
- [ ] The regression test passes, or the missing seam is recorded.
- [ ] No tagged debug lines remain (search for the prefix).
- [ ] Throwaway harnesses and scripts are deleted or kept in a clearly marked debug location.
- [ ] The commit or PR names the hypothesis that turned out right and the evidence that confirmed it.

In a long task, every phase result goes in the progress file's Evidence log, and the claim-verifier checks the
claim before it is reported.
