# Trigger evals

`trigger-evals.json` contains 20 realistic prompts: 10 that should load this skill, and 10 near-miss negatives that should not. It is formatted for the skill-creator's `run_loop.py`:

```bash
cd /path/to/skill-creator
python3 -m scripts.run_loop \
  --eval-set /path/to/raylib-swift/evals/trigger-evals.json \
  --skill-path /path/to/raylib-swift \
  --model <model-id> \
  --runs-per-query 3 \
  --max-iterations 5 \
  --results-dir ./trigger-results
```

## What the set covers

None of the positives name raylib-swift, because people rarely do. They name raylib and Swift, quote a compiler error, or show code that only makes sense with raylib-swift. They cover:

- the "has been renamed to 'DrawTextRawValue'" error after an update
- main-actor errors from loading textures off the main thread
- porting a raylib C example that loads resources
- reviewing a `main.swift` with `deinit` unloading and a HUD drawn inside a camera
- dropped characters from `GetCharPressed` and Escape closing the window
- "unable to type-check this expression" from mixed `Int` and `Float`
- an upside-down, blurry render texture
- a new `Package.swift` for macOS and Linux
- `TextFormat("%i")` given a 64-bit `Int`
- shader locations, `SetShaderValue`, and material maps

The negatives are adjacent but out of scope: raylib in C, Raylib-cs in C#, SwiftUI drawing, SpriteKit, Swift concurrency with no raylib, hand-written SDL bindings in Swift, Metal, pyray, Godot pixel art, and a plain Swift command-line tool.

## Status

The JSON parses and has 10 positives and 10 negatives. The trigger rate has **not** been measured yet. Run the loop above and record the results here.

When running through a harness other than `claude`, count a trigger only when the event stream shows a skill call naming `raylib-swift` or a read of its `SKILL.md`. Don't count a final answer that just mentions the skill.
