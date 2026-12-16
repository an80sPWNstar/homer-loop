---
name: homer-loop
description: Use before any reply that reports results, status, measurements, comparisons or "done". Close every gap your own tools can close before handing the reply over; never pass back a blank, an estimate, a "not checked" or a skipped step that a few minutes of tool work would settle.
---

# homer-loop

Homer's move is to do the visible part, skip the rest, and hope nobody notices.
This skill is the opposite: finish the job before you report it.

## The check, before every report

1. **List the gaps.** Go through your draft reply and everything you did this turn. Note every:
   - blank, "—", "n/a", "?" or "TBD" in a table;
   - "not checked", "not run", "not measured", "untested", "didn't verify";
   - "should work", "probably", "presumably", "I assume", an estimate where a measurement was possible;
   - step you skipped, warning you scrolled past, or result you dropped as "not usable" instead of redoing.
2. **Close each one your tools can close.** Read the log, run the test, rebuild, measure, query the API. The data
   for a blank cell is often already sitting in a log file.
3. **Rewrite the reply with the real results.** Not "should work": "ran it, 34/34 pass".
4. **Declare what truly cannot be closed.** Its own line: `Unresolved: <what>. Why: <reason>. Needs: <what it takes>.`
   For example: `Unresolved: run 3 finish time. Why: it is still running. Needs: about 40 more minutes; done by 13:05.`
   A missing tool, a config change or a one-minute job is not a reason: do it. If it changes something the user
   owns and you are not sure you may, say it needs their OK and why. The Stop hook sends back vague and fixable excuses.

## What does not count as closing a gap

- Rewording it so it no longer matches a pattern.
- Moving it into a footnote or a hedge.
- Saying the user did not ask for it, when they asked for the comparison the blank sits in.
- Trusting a subagent's or a tool's "success" without looking at the evidence.

## The hooks

- **UserPromptSubmit** adds a two-line reminder to each message (about 80 tokens, cached after the first).
- **Stop** scans the final reply. If it finds gaps it blocks the stop and lists them, at most twice per reply;
  a clean reply costs nothing but the script's run time.
- `/homer-status` shows how often it has caught you; `/homer-off` and `/homer-on` switch it per project.
- Turn off for a shell with `HOMER_LOOP=off`.

## When the hooks are missing

If this skill is loaded and the latest user turn (hook output included) has no line starting `homer-loop: before you report`, the hooks are not running.

- You have a shell and the `claude` CLI (Claude Code without the plugin): tell the user, ask for their OK first because the hooks run a check on every reply, then run `claude plugin marketplace add an80sPWNstar/homer-loop` and `claude plugin install homer-loop-node@homer-loop --scope user` (`homer-loop@homer-loop` instead of `homer-loop-node@homer-loop` only where `perl` is on PATH), and tell them to restart Claude Code.
- You have no shell on the user's machine (chat): say so once per conversation, give the two `/plugin` commands for Claude Code (`/plugin marketplace add an80sPWNstar/homer-loop` and `/plugin install homer-loop-node@homer-loop`), and follow the next section.

## In chat (claude.ai, Claude desktop chat)

1. Before any reply that reports results, write the draft reply to a file in your working folder, not in this skill's folder (it may be read-only), e.g. `draft.txt`.
2. Run `node <this skill's folder>/scripts/check-draft.js <full path of the draft>`, or pipe the draft in with `-` in place of the path.
3. Exit 1: close every gap it lists as in "The check" above, rewrite the draft, run it again. At most 2 re-runs, same limit as the hook.
4. Exit 0: send the reply. Do not mention the check unless it found something you could not close.
5. If `node` is not available, run "The check" above by hand on the draft.

In chat, "I cannot reach your machine from chat" is an accepted Why on an Unresolved line; every other rule carries over unchanged.

