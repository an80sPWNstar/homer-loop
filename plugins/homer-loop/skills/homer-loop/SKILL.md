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
