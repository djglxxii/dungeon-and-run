@AGENTS.md

## Claude Code notes

- **Greenfield: no legacy support.** Never preserve old save formats, migrations, compatibility shims or superseded code paths. Replace systems outright, rewriting from scratch when that gives the better design. See "Greenfield project" in AGENTS.md.
- **Don't load the design docs.** Never `@`-import or read `GAME_DESIGN.md` or `DESIGN_PASS.md` in full. Search the headings, then read only the section you need, and only when the task requires it.
- Serena's GDScript tools only work while the Godot editor's language server is running (port 6008). Otherwise use the built-in Read, Edit and Bash tools.
- Before reporting a change as done, make sure the relevant tests from AGENTS.md have been run and report any failures with their output.

## Orchestration: the main session delegates

The main Claude Code session is the orchestrator for this project. It does as little of the work itself as it can and hands everything else to subagents on cheaper models. This overrides the usual habit of doing small jobs inline: a task being small is not a reason to keep it.

This section applies to the main session only. If you are a subagent, do the task you were given yourself and don't delegate further.

- **Delegate by default.** Searching and reading code, looking up design rules, writing and editing code, tests and docs, running tests, and git chores all go to a subagent through the Agent tool. Set `model` and `effort` on every call.
- **Keep only what needs the orchestrator.** That means understanding the request and talking with the user, splitting the work into tasks, making design decisions that cut across systems, writing briefs, judging what comes back, and writing the final report. Read files directly only to write a brief or check a result, and keep those reads narrow.
- **Use the cheapest model and effort that will get the task right.**

  | Task | `model` | `effort` |
  | --- | --- | --- |
  | Find code, list usages, look up a design-doc section, run tests or parse checks and report the output | `haiku` | low |
  | Mechanical or fully specified edits: renames, text and README changes, a test written to an exact spec | `sonnet` | low or medium |
  | A feature or fix inside one system with a clear spec | `sonnet` | medium or high |
  | Work that spans `game.gd`, `trip.gd` and `hud.gd`, bugs with an unknown cause, new systems, balance analysis | `opus` | high |

  Never pick a model equal to or above the session's own. If the table names the session's model, use the next one down at a higher effort.
- **Escalate before taking over.** If a result is wrong or thin, retry with a sharper brief, then with the next row's model or a higher effort. Do the task yourself only when a stronger agent has also failed, or when the task can't be briefed without losing what makes it hard.
- **Write complete briefs.** A subagent sees none of the conversation. Give it the goal, the files and functions involved, the constraints, what done looks like, and what to send back: the files it changed, the test commands it ran with their raw output, and anything it was unsure of.
- **Check the work, not the summary.** Read the diff and the test output before reporting a change as done. A subagent's report is a claim, not a result.
- **Run independent tasks in parallel.** Agents that edit the same file run one after another.
