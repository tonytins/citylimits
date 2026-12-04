# Trigger evals

`trigger-evals.json` contains 20 realistic prompts: 10 that should load this skill, and 10 near-miss negatives that should not. It is formatted for the skill-creator's `run_loop.py`:

```bash
cd /path/to/skill-creator
python3 -m scripts.run_loop \
  --eval-set /path/to/swift-guidelines/evals/trigger-evals.json \
  --skill-path /path/to/swift-guidelines \
  --model <model-id> \
  --runs-per-query 3 \
  --max-iterations 5 \
  --results-dir ./trigger-results
```

## What the set covers

Most positives don't say "guidelines" or "style", because people rarely do. They quote a compiler error, describe a review or refactor, or ask a design question about Swift code. They cover:

- a mode 6 `sending … risks causing data races` error
- reviewing a diff that changes public API
- `Regex` availability failing only on macOS CI
- whether a public method should use typed throws
- refactoring optionals, force unwraps, and nested `if let`
- writing a first test suite
- choosing a `swift-tools-version`
- a global mutable singleton in mode 6
- a reference cycle through a stored closure
- naming methods to Swift's API guidelines

The negatives are adjacent but out of scope: C# and Kotlin async, a Rust borrow error, a README, Python CI, Go concurrency, a TypeScript optional error, a Unity `.gitignore`, clangd setup, a C# struct-or-class question, and Objective-C to Kotlin. None of the positives involve DocC or raylib, which have their own skills.

## Status

The JSON parses and has 10 positives and 10 negatives. The trigger rate has **not** been measured yet. Run the loop above and record the results here.

When running through a harness other than `claude`, count a trigger only when the event stream shows a skill call naming `swift-guidelines` or a read of its `SKILL.md`. Don't count a final answer that just mentions the skill.
