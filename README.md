# homer-loop

> **Homer is a Stop hook that won't let Claude say "close enough."**

Anthropic's [ralph-loop](https://github.com/anthropics/claude-plugins-public/tree/main/plugins/ralph-loop) keeps Claude
going until the job is done. homer-loop handles the other half: Claude finishing the visible part of a job, skipping the
rest, and handing you the reply anyway. This half-assed work and skipping easy steps because it's lazy got me so upset
that I finally made this hook/plugin to TRY to get Claude to not act like Homer Simpson :)

You have seen it: a comparison table with a `—` where a number should be, "not checked", "should work now", "want me
to look at the log?", a failed command that never comes up again. The data was usually one tool call away. homer-loop
catches that reply before it reaches you and sends Claude back to finish.

> **Using claude.ai or the Claude desktop chat?** Hooks don't run there, so there's a separate chat edition. Two
> settings, one upload, about 2 minutes: **[chat setup steps](#claudeai-and-claude-desktop-chat)**.

## What is homer-loop?

Two hooks and a skill:

- **Before you send a message**, a short reminder joins Claude's context: close every gap your tools can close.
- **When Claude tries to stop**, a script reads the final reply. If it finds gaps, it blocks the stop, lists them, and
  sends Claude back to close them.
- **The skill** spells out the checklist for when Claude is about to report results.

### Core concept

```
# You ask:            "Compare the two boxes."
# Claude answers:     | rtx | — |   "speeds not measured"
# Claude tries to stop
# homer-loop:         "D'oh! 1 gap: blank table cell | rtx | — |"
# Claude goes back:   reads the server log, finds 40.2 tok/s
# Claude answers:     | rtx | 40.2 tok/s |
# homer-loop:         clean, stop allowed
```

Anything that truly cannot be closed goes on its own line:

```
Unresolved: <what>. Why: <reason>. Needs: <what it takes>.
```

homer-loop checks those lines too. One with no reason or no "needs" is sent back. One whose reason is something
Claude could fix itself (a missing install, a config change, "it would take a minute") is sent back with "do it",
unless the line says it needs your OK and why. So when Claude leaves something undone, you always learn why and
what it would take, and the easy excuses don't get through.

### In action

![Claude Code: the homer-loop Stop hook catches "should work" and Claude checks before answering](docs/images/claude-code-bounce.png)

*A real bounce from a Claude Code session (hook text verbatim, re-rendered as an image). Claude wrote "should work"
without checking; the Stop hook sent it back, Claude checked the browser extension, rewrote the line with what it
found, and declared what it could not close.*

The chat edition in action is under [Claude.ai and Claude desktop chat](#claudeai-and-claude-desktop-chat).

## Quick start

For Claude Code (CLI, IDE, or the desktop app's Code tab). For chat, see [chat setup](#claudeai-and-claude-desktop-chat).

```
/plugin marketplace add an80sPWNstar/homer-loop
/plugin install homer-loop@homer-loop
```

Restart Claude Code. From then on every reply is checked. There is nothing to start and no prompt to write.

**Cost:** about 200 tokens per session always on (the reminder plus the skill and command descriptions, by Claude Code's own `claude plugin details` estimate), about 0.05 s of script time per reply, and one extra turn only when a reply gets sent back.

## What it catches

| Kind | Examples |
|---|---|
| Blank table cell | `—` `-` `?` `…` `n/a` `TBD` `pending` `unknown`, or a cell that starts with `skipped`, `not run`, `not tested`, `not installed`, `missing` |
| Unverified claim | "not checked", "not tested", "untested", "I didn't verify" |
| Hedge | "should work", "probably fixed", "seems to work", "in theory", "IIRC", "my estimate" |
| Skipped work | "I skipped the build", "left for later", "I'll check that later" |
| Left undone | "I left it", "left as is", "it's cosmetic", "didn't bother" |
| Handing the work back | "you can run the tests to confirm", "let me know if it works", "want me to check the log?" |
| Quitting early | "should I continue?", "want me to go ahead?" (not for outward or destructive steps: post, push, delete, reboot, stop) |
| Missing tool | "Node is not installed", "no jq installed": install it, or say why you can't |
| Ignored error | the turn's last tool call failed and the reply never mentions it |
| Vague excuse | an `Unresolved:` line that doesn't say why and what it needs |
| Fixable excuse | an `Unresolved:` line blaming something Claude could fix itself ("not installed", "would change your VM", "would take a minute") without asking for your OK |

Code blocks, inline code, quoted phrases and `>` quotes are skipped, so talking *about* "should work" does not trigger
it. A reply is sent back at most twice; then it goes through. There's a good chance it covers more. There's also a 100% 
chance that it doesn't cover everything. Please submit either issues or PR's so we can make this as thorough as possible!

## Commands

Plugin commands are namespaced. The short form works when no other plugin uses the same name; the full form always works:
`/homer-loop:homer-status`, `/homer-loop:homer-off`, `/homer-loop:homer-on` (Node edition: `/homer-loop-node:...`).

### /homer-status

Shows whether homer-loop is on for this project, how many replies it has checked, how many it caught, by kind, and the
last five catches.

### /homer-off

Turns homer-loop off for this project (writes `.claude/homer-loop.off`). Homer goes back to the couch.

### /homer-on

Turns it back on for this project.

To turn it off for one shell instead, start Claude Code with `HOMER_LOOP=off`.

## Getting the most out of it

### 1. Let it bounce

A bounce costs one extra turn, and only when it catches something. A clean reply costs about 0.05 s of script time.
Don't switch it off because a reply came back; that reply was about to waste your time.

### 2. Use `Unresolved:` honestly

```
Unresolved: run 3 finish time. Why: it is still running. Needs: about 40 more minutes; it ends by 13:05.
Unresolved: Node on the Mac VM. Why: installing it changes your VM. Needs: your OK to install it into ~/.local.
```

Those lines are how Claude says "this cannot be closed yet, here is why, and here is what it takes." Rewording a gap so the pattern misses it is
the thing homer-loop exists to stop; the skill tells Claude so.

### 3. Point it at your own rules

The patterns live in `shared/rules.json`. Add the phrases your sessions keep producing, run `perl tools/sync.pl`, and
the tests check that both editions picked them up.

## Philosophy


Homer told Lisa what he thinks the American way is: don't strike, just go in every day and do it really half-assed (*The PTA Disbands*).
These are the rules for doing the opposite.

### 1. The Donut's in the Log
*Mmm... data.* The number you left blank is sitting in a log file like a donut in the break room. Go get it.

### 2. Don't Pull a Homer
In *Homer Defined* he stops a meltdown by picking a button with eeny-meeny-miney-moe, and gets a medal for it.
"Should work" and "probably fixed" are eeny-meeny-miney-moe. Show how you know.

### 3. The Drinking Bird Is Not an Employee
In *King-Size Homer* a drinking-bird toy presses "Y" for him while he goes to the movies, and the plant nearly melts
down. Saying "done" without looking is the drinking bird.

### 4. Can't Someone Else Do It?
It won Homer the sanitation commissioner job in *Trash of the Titans*, then sank the town in garbage. "You can run the
tests to confirm" and "let me know if it works" are the same slogan. No: you run them.

### 5. Trying Is Not the First Step Toward Failure
Homer's advice in *Realty Bites*. Stopping to ask "should I keep going?" when the job is yours is the first step.

### 6. D'oh! Is Not an Excuse
Anything you truly can't close gets an `Unresolved:` line saying why and what it needs. "I could have, but didn't"
isn't a reason.

### 7. The Excuse Is Longer Than the Job
Homer will spend a whole afternoon scheming his way out of a ten-minute task. If explaining why you can't install
something takes longer than installing it, install it. If it changes something that isn't yours, ask, and say why.

## When to use homer-loop

**Good for:**
- Status reports, benchmarks, comparisons, audits: anything with numbers or a table
- Long sessions where small skipped checks pile up
- Work you will act on without re-checking yourself

**Not needed for:**
- Brainstorming, naming, drafting prose where nothing is measured
- Throwaway one-liners (turn it off per project with `/homer-off`)

## Real-world results

Measured on one user's real sessions, 2026-12-04 to 12-14:

- **208 replies across 20 sessions** were scanned. homer-loop flagged **44 (21%)**. Most hits were honest admissions
  such as "Not checked: whether your file trains", which it now pushes Claude to actually check.
- Of the 6 replies the user called out as lazy in the very next message, it catches **4**. One is the comparison table
  with `—` where the rtx speeds belonged; those speeds were in a server log the whole time. Another is a test table
  with "skipped: the VM has no Node" plus an `Unresolved:` line saying installing Node "would change your VM". Node
  installed in 30 seconds.
- The same "not installed" check found one more in older sessions: "Qt desktop app: not built, because Qt isn't
  installed here."
- Live in Claude Code (Haiku): a reply with a `—` cell bounced once, Claude looked into it and wrote an `Unresolved:`
  line, done in 5.1 s for about $0.002. The "would change your VM" excuse bounced once and came back as "Why: …
  Needs: your OK to install Node. Say yes and I'll install it", done in 7.6 s for about $0.008. A clean reply passed in
  1.4 s with no bounce.
- The hook script runs in about 10 ms on Linux and 50 ms on macOS.

## Platform support

The default edition runs on **core Perl** with no extra modules: nothing to install on macOS, Linux, or Windows with
Git for Windows.

| Platform | Default edition (Perl) | Node edition |
|---|---|---|
| macOS 15 | works out of the box (Perl 5.34 ships with macOS) | needs Node 18+ installed |
| Linux | works out of the box on standard installs (`perl` package) | needs Node 18+ installed |
| Windows with Git for Windows | works (Git for Windows bundles Perl) | needs Node 18+ installed |
| Windows **without** Git for Windows | **does not run** (see below) | works with Node 18+ |

Tested with both editions on macOS 15.7 (Perl 5.34, Node 26), Ubuntu (Perl 5.38, Node 18) and Windows 11 (Perl 5.42, Node 24).

### The Windows limit

On Windows, Claude Code runs hooks in **Git Bash**, or in **PowerShell** when Git for Windows is not installed.
PowerShell has no Perl, so there the default edition's hooks fail. The failure does not block anything: homer-loop
simply does nothing.

**Fix it either way:**

1. **Install Git for Windows** (https://git-scm.com/download/win). Claude Code then runs hooks in Git Bash, which
   includes Perl. Restart Claude Code. Nothing else to change.
2. **Or use the Node edition.** Install Node.js 18 or newer (https://nodejs.org), then:
   ```
   /plugin uninstall homer-loop@homer-loop
   /plugin install homer-loop-node@homer-loop
   ```
   Same rules, same commands, same behavior. Both editions read the same `rules.json` and pass the same tests.

Check whether Git for Windows is installed: `git --version` in PowerShell should print a version.

## Claude.ai and Claude desktop chat

Hooks do not run in chat. As Anthropic's help pages state: "Hooks and sub-agents run in Cowork and Claude Code, not in chat." The plugin alone does nothing there. The chat edition is a skill that runs the same scan by hand.

### Set it up

Chat needs two settings that Claude Code does not. Do both first, or the check never runs.

1. **Add the two homer-loop lines to your instructions.** Path: Settings > Your Claude > Instructions ("Account" > "Instructions for Claude" in the older Settings layout). They apply to every chat. To cover a single Project instead, paste them into that Project's "Set project instructions". Skills load only when Claude judges them relevant, and these lines make it run the check on every report.

   ```text
   Before any reply that reports results, status or "done": close every gap your tools can close. No blank or "—" table cells, no "not checked", "should work" or "probably", no "want me to check?" when you can check.
   Anything that truly cannot be closed goes on its own line: "Unresolved: <what>. Why: <reason>. Needs: <what it takes>." When the homer-loop skill is available, run its check-draft script on your draft before sending.
   ```

2. **Turn on code execution.** Settings > Capabilities > "Code execution and file creation" ("Create and edit files" on newer layouts). The check is a script, so it cannot run without this.

Then install the skill:

3. **Download the zip.** `homer-loop-chat.zip` from the [releases page](https://github.com/an80sPWNstar/homer-loop/releases), or build it with `perl tools/build-chat.pl` (writes `dist/homer-loop-chat.zip`).
4. **Upload it.** Plugins in the sidebar (or claude.ai/plugins) > Add > Upload plugin. If your sidebar still shows Customize: Customize > Skills > "+" > Create skill > Upload a skill.
   On a Team or Enterprise plan an Owner can upload it once for everyone: Organization settings > Plugins & skills > Add > Upload a skill. "Code execution and file creation" and "Skills" must both be on for the organization (Team has both on by default).
5. **Check it works.** In a new chat, ask:

   ```text
   Use the homer-loop skill and run its check-draft script on a draft reply ending "the label is cosmetic, I left it."
   ```

   Claude reports one gap, `left it`, like this:

![Claude desktop chat running the homer-loop check and catching "left it"](docs/images/chat-edition.png)

*The chat edition in Claude desktop chat: the check-draft script catches a "left it" and Claude refuses to call the job done.*

### What you lose without hooks

- Nothing forces Claude to run the check; it runs because the skill says to, so expect fewer catches than the Stop hook.
- It needs code execution turned on.
- Skills load only when Claude judges them relevant, which is why step 1 puts the two lines in your instructions.
- Anthropic's help pages do not say the chat sandbox has Node.js. In a test in Claude desktop chat (2026-12-15) it did: `check-draft.js` ran and caught a "left it" gap. If `node` is ever missing, Claude runs the checklist by hand instead.

For the full version with hooks, use Claude Code (the desktop app's Code tab counts) and the Quick start above.

## Turn it off

- One project: `/homer-off` (undo with `/homer-on`)
- One shell: `HOMER_LOOP=off claude`
- For good: `/plugin uninstall homer-loop@homer-loop`

## Development

```
perl tests/editions.t     # both editions against tests/cases.json (Node part skips if node is missing)
perl tests/sync.t         # plugin copies of shared files are current
perl tests/check-draft.t  # the chat checker and the chat zip (skips if node is missing)
perl tools/sync.pl        # copy shared/ into both plugins after editing it
perl tools/build-chat.pl  # build dist/homer-loop-chat.zip for claude.ai and desktop chat
```

`prove tests/` works too where `prove` is installed.

## Why "Homer"

ralph-loop is named for Ralph Wiggum's cheerful persistence. Homer Simpson is the patron saint of doing the visible
part of the job, skipping the rest, and still expecting the full day's pay. This plugin checks the rest.

Not affiliated with or endorsed by The Simpsons, 20th Television, or Anthropic.

## Learn more

- [ralph-loop](https://github.com/anthropics/claude-plugins-public/tree/main/plugins/ralph-loop): the persistence loop
  homer-loop is a sibling to
- [Claude Code hooks reference](https://code.claude.com/docs/en/hooks): how Stop hooks block and feed a reason back

## License

MIT
