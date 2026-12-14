#!/usr/bin/env node
// homer-loop Stop hook: catches a final reply that hands back gaps
// (blank table cells, "not checked", "should work", ...) and sends
// Claude back to close them before the turn ends.
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');

const MAX_BOUNCES = 2; // per reply; Claude Code itself also caps Stop blocks

const TABLE_BLANKS = new Set(['—', '–', '-', '--', '?', '??', 'n/a', 'tbd', 'unknown', 'not measured', 'not checked']);

const PHRASES = [
  /\bnot (?:yet )?(?:checked|verified|tested|measured|confirmed|run)\b/i,
  /\b(?:un(?:verified|tested|checked|measured))\b/i,
  /\b(?:I|we)(?:'ve)? (?:didn'?t|did not|haven'?t|have not|never) (?:check|test|verify|measure|run|confirm|look)\b/i,
  /\bshould (?:now )?(?:work|pass|be fine|be ok(?:ay)?|fix it|compile|build)\b/i,
  /\bprobably (?:works|fine|ok(?:ay)?|correct|passes|fixed)\b/i,
  /\b(?:I(?:'m| am) assuming|I assume|presumably|I'?d guess|my guess|ballpark)\b/i,
  /\b(?:rough|my) estimate\b|\bI estimate\b/i,
  /\b(?:I )?skipp(?:ed|ing) (?:it|that|this|the (?:check|test|step|build))\b/i,
  /\bleft (?:it )?for later\b|\bTODO later\b/i,
];

function readStdin() {
  try { return JSON.parse(fs.readFileSync(0, 'utf8') || '{}'); } catch { return {}; }
}

function disabled(input) {
  if (String(process.env.HOMER_LOOP || '').toLowerCase() === 'off') return true;
  const cwd = input.cwd || process.cwd();
  return fs.existsSync(path.join(cwd, '.claude', 'homer-loop.off'));
}

// Text of the final reply: assistant text blocks after the last tool call
// or tool result. That is what the user reads as the answer.
function finalReplyText(transcriptPath) {
  let lines;
  try { lines = fs.readFileSync(transcriptPath, 'utf8').split('\n'); } catch { return ''; }
  const texts = [];
  for (let i = lines.length - 1; i >= 0; i--) {
    if (!lines[i].trim()) continue;
    let e;
    try { e = JSON.parse(lines[i]); } catch { continue; }
    const content = e.message && e.message.content;
    if (e.type === 'user') {
      if (typeof content === 'string') break;
      if (Array.isArray(content)) break; // tool_result or a real prompt: both end the final reply
      continue;
    }
    if (e.type !== 'assistant' || !Array.isArray(content)) continue;
    if (content.some(c => c.type === 'tool_use')) break;
    for (let j = content.length - 1; j >= 0; j--) {
      if (content[j].type === 'text') texts.unshift(content[j].text);
    }
  }
  return texts.join('\n');
}

function scrub(text) {
  return text
    .replace(/```[\s\S]*?```/g, '')            // fenced code
    .replace(/`[^`\n]*`/g, '')                  // inline code
    .replace(/"[^"\n]*"|\u201c[^\u201d\n]*\u201d/g, '') // quoted phrases are mentions, not claims
    .split('\n')
    .filter(l => !/^\s*>/.test(l))              // quotes of other people's words
    .filter(l => !/^\s*[-*]?\s*\**unresolved\**\s*:/i.test(l)) // declared, explained gaps
    .join('\n');
}

function unresolvedLines(text) {
  return text.split('\n').filter(l => /^\s*[-*]?\s*\**unresolved\**\s*:/i.test(l)).map(l => l.toLowerCase());
}

function findGaps(text) {
  const hits = [];
  const excuses = unresolvedLines(text);
  for (const line of scrub(text).split('\n')) {
    const t = line.trim();
    if (t.startsWith('|') && !/^\|[\s:|-]+\|?$/.test(t)) {
      const cells = t.replace(/^\||\|$/g, '').split('|').map(c => c.replace(/\*/g, '').trim().toLowerCase());
      const label = cells[0];
      const excused = label && excuses.some(u => u.includes(label));
      if (!excused && cells.some(c => TABLE_BLANKS.has(c))) hits.push(`blank table cell: ${t.slice(0, 120)}`);
      continue;
    }
    for (const re of PHRASES) {
      const m = t.match(re);
      if (m) { hits.push(`"${m[0]}" in: ${t.slice(0, 120)}`); break; }
    }
  }
  return hits;
}

function bounceFile(session) {
  return path.join(os.tmpdir(), `homer-loop-${String(session || 'x').replace(/[^\w-]/g, '')}.json`);
}

function main() {
  const input = readStdin();
  if (disabled(input) || !input.transcript_path) return;
  const file = bounceFile(input.session_id);
  let bounces = 0;
  if (input.stop_hook_active) {
    try { bounces = JSON.parse(fs.readFileSync(file, 'utf8')).bounces || 0; } catch {}
  }
  const hits = findGaps(finalReplyText(input.transcript_path));
  if (hits.length === 0 || bounces >= MAX_BOUNCES) {
    try { fs.unlinkSync(file); } catch {}
    return;
  }
  fs.writeFileSync(file, JSON.stringify({ bounces: bounces + 1 }));
  const list = hits.slice(0, 8).map(h => `- ${h}`).join('\n');
  const reason =
    `D'oh! homer-loop: your reply hands back ${hits.length} gap(s):\n${list}\n\n` +
    'For each one: if your tools can close it (read the log, run the test, rebuild, measure), do that now and rewrite the reply with the real result. ' +
    'If it truly cannot be closed, put it on its own line starting with "Unresolved:" and give the reason and what it would take. ' +
    'Do not just reword the gap to get past this check.';
  process.stdout.write(JSON.stringify({
    decision: 'block',
    reason,
    systemMessage: `D'oh! homer-loop caught ${hits.length} gap(s); sending Claude back (${bounces + 1}/${MAX_BOUNCES}).`,
  }));
}

module.exports = { findGaps, finalReplyText, scrub };
if (require.main === module) main();
