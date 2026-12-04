# Trigger evals

`trigger-evals.json` contains 20 realistic prompts: 10 that should load this skill, and 10 near-miss negatives that should not. It is formatted for the skill-creator's `run_loop.py`:

```bash
cd /path/to/skill-creator
python3 -m scripts.run_loop \
  --eval-set /path/to/swift-docc/evals/trigger-evals.json \
  --skill-path /path/to/swift-docc \
  --model <model-id> \
  --runs-per-query 3 \
  --max-iterations 5 \
  --results-dir ./trigger-results
```

## What the set covers

Most positives don't say "DocC", because people rarely do. They ask for doc comments, quote a DocC warning or plugin error, or describe a catalog, snippet, preview, or publishing task. They cover:

- writing `///` comments for a public API
- the sandbox error from `--output-path` without `--allow-writing-to-directory`
- a GitHub Pages workflow for a Swift package
- an ambiguous overload link in a Topics section
- a new `.docc` catalog with a landing page and an article
- a snippet slice that starts inside a hidden region
- reviewing doc comment formatting in a diff
- previewing docs in the browser
- an extension file that silently vanishes
- failing CI on broken links

The negatives are adjacent but out of scope: C# XML docs, rustdoc, a README, Codable and tests, MkDocs, a SwiftPM build-tool plugin, Doxygen, `swift package resolve`, plain Swift comments, and JSDoc.

## Status

The JSON parses and has 10 positives and 10 negatives. The trigger rate has **not** been measured yet. Run the loop above and record the results here.

When running through a harness other than `claude`, count a trigger only when the event stream shows a skill call naming `swift-docc` or a read of its `SKILL.md`. Don't count a final answer that just mentions the skill.
