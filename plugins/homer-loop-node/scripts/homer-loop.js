'use strict';
// Shared logic for the homer-loop hooks and commands (Node edition; same rules.json as the Perl edition).
const fs = require('fs');
const os = require('os');
const path = require('path');

const ROOT = path.join(__dirname, '..'); // the plugin folder

function loadRules(file = path.join(ROOT, 'rules.json')) {
  const r = JSON.parse(fs.readFileSync(file, 'utf8'));
  r._blanks = new Set(r.table_blanks);
  r._phrases = r.phrases.map(([kind, re]) => [kind, new RegExp(re, 'i')]);
  for (const k of ['ask_to_continue', 'outward', 'error_ack', 'cell_gap', 'unresolved_why', 'unresolved_needs', 'unresolved_fixable', 'unresolved_permission']) r['_' + k] = new RegExp(r[k], 'i');
  r._unresolved = new RegExp(r.unresolved, 'i');
  return r;
}

function scrub(r, text) {
  return text
    .replace(/```[\s\S]*?```/g, '')                          // fenced code
    .replace(/`[^`\n]*`/g, '')                               // inline code
    .replace(/"[^"\n]*"|“[^”\n]*”/g, '')      // quoted phrases are mentions, not claims
    .split('\n')
    .filter(l => !/^\s*>/.test(l) && !r._unresolved.test(l))
    .join('\n');
}

function findGaps(r, text, turn) {
  const hits = [];
  const excuses = text.split('\n').filter(l => r._unresolved.test(l)).map(l => l.toLowerCase());
  for (const u of text.split('\n').filter(l => r._unresolved.test(l))) {
    const body = u.replace(r._unresolved, '');
    const show = u.replace(/^\s+/, '').slice(0, 120);
    if (r._unresolved_fixable.test(body) && !r._unresolved_permission.test(body)) {
      hits.push("fixable excuse: you can do this yourself; do it, or say it needs the user's OK and why, in: " + show);
    } else if (!r._unresolved_why.test(body) || !r._unresolved_needs.test(body)) {
      hits.push('vague unresolved: say why it was not done and what it needs, in: ' + show);
    }
  }
  for (const line of scrub(r, text).split('\n')) {
    const t = line.trim();
    if (!t) continue;
    if (t.startsWith('|') && !/^\|[\s:|-]+\|?$/.test(t)) {
      const cells = t.replace(/^\||\|$/g, '').split('|').map(c => c.toLowerCase().replace(/\*/g, '').trim());
      const label = cells[0] || '';
      const excused = label !== '' && excuses.some(u => u.includes(label));
      if (!excused && cells.some(c => r._blanks.has(c) || r._cell_gap.test(c))) hits.push('blank table cell: ' + t.slice(0, 120));
      continue;
    }
    let found = false;
    for (const [kind, re] of r._phrases) {
      const m = t.match(re);
      if (m) { hits.push(`${kind}: "${m[0]}" in: ${t.slice(0, 120)}`); found = true; break; }
    }
    if (!found) {
      const m = t.match(r._ask_to_continue);
      if (m && !r._outward.test(t)) hits.push(`quit early: "${m[0]}" in: ${t.slice(0, 120)}`);
    }
  }
  if (turn && turn.last_error && !r._error_ack.test(text)) {
    hits.push('ignored error: the last tool call this turn failed and the reply does not mention it');
  }
  return hits;
}

function readEntries(file) {
  let lines;
  try { lines = fs.readFileSync(file, 'utf8').split('\n'); } catch { return []; }
  const out = [];
  for (const l of lines) { if (!l.trim()) continue; try { out.push(JSON.parse(l)); } catch {} }
  return out;
}

const type = x => (x && x.type) || '';

function isRealPrompt(e) {
  if (e.isMeta) return false;
  const c = e.message && e.message.content;
  if (typeof c === 'string') return true;
  if (!Array.isArray(c) || c.some(x => type(x) === 'tool_result')) return false;
  return c.some(x => type(x) === 'text');
}

// Fallback when the Stop input has no last_assistant_message: assistant text after the last tool call.
function finalReplyText(file) {
  const texts = [];
  const entries = readEntries(file);
  for (let i = entries.length - 1; i >= 0; i--) {
    const e = entries[i];
    const c = e.message && e.message.content;
    if (type(e) === 'user') break;
    if (type(e) !== 'assistant' || !Array.isArray(c)) continue;
    if (c.some(x => type(x) === 'tool_use')) break;
    texts.unshift(...c.filter(x => type(x) === 'text').map(x => x.text));
  }
  return texts.join('\n');
}

// Whether the last tool result since the user's last real prompt was an error.
function turnStats(file) {
  let lastError = null;
  const entries = readEntries(file);
  for (let i = entries.length - 1; i >= 0; i--) {
    const e = entries[i];
    if (type(e) !== 'user') continue;
    const c = e.message && e.message.content;
    if (Array.isArray(c) && c.some(x => type(x) === 'tool_result')) {
      const res = c.filter(x => type(x) === 'tool_result');
      if (lastError === null) lastError = !!res[res.length - 1].is_error;
      continue;
    }
    if (isRealPrompt(e)) break;
  }
  return { last_error: !!lastError };
}

const offFile = cwd => path.join(cwd || '.', '.claude', 'homer-loop.off');

function disabled(cwd) {
  if (String(process.env.HOMER_LOOP || '').toLowerCase() === 'off') return 'HOMER_LOOP=off';
  if (fs.existsSync(offFile(cwd))) return 'project switch';
  return '';
}

// Bounce counters live under the user's own config dir, not the shared temp
// dir: a predictable name in /tmp lets another local user pre-create or swap
// the file (symlink attack) or read how often sessions bounce.
function bounceFile(sid) {
  const base = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');
  const dir = path.join(base, 'homer-loop');
  try { fs.mkdirSync(dir, { recursive: true }); } catch {}
  return path.join(dir, `bounces-${String(sid || 'x').replace(/[^\w-]/g, '')}.count`);
}

function statsFile() {
  const base = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');
  return path.join(base, 'homer-loop', 'stats.json');
}

function readStats() {
  try { return JSON.parse(fs.readFileSync(statsFile(), 'utf8')); }
  catch { return { checked: 0, caught: 0, kinds: {}, recent: [] }; }
}

// One entry per reply checked (not per bounce): totals, counts by kind, and the last 5 catches.
function recordStats(input, hits) {
  try {
    const f = statsFile();
    fs.mkdirSync(path.dirname(f), { recursive: true });
    const s = readStats();
    s.checked++;
    if (hits.length) {
      s.caught++;
      for (const k of new Set(hits.map(h => h.split(':')[0]))) s.kinds[k] = (s.kinds[k] || 0) + 1;
      s.recent.unshift({ at: Math.floor(Date.now() / 1000), cwd: input.cwd || '', gaps: hits.slice(0, 3) });
      s.recent = s.recent.slice(0, 5);
    }
    fs.writeFileSync(f + '.tmp', JSON.stringify(s, null, 2));
    fs.renameSync(f + '.tmp', f);
  } catch {}
}

function readStdinJson() {
  try { return JSON.parse(fs.readFileSync(0, 'utf8') || '{}'); } catch { return {}; }
}

module.exports = {
  loadRules, scrub, findGaps, finalReplyText, turnStats, disabled, offFile,
  bounceFile, statsFile, readStats, recordStats, readStdinJson,
};
