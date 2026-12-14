'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const { findGaps, finalReplyText } = require('../scripts/stop-check.js');

const SCRIPT = path.join(__dirname, '..', 'scripts', 'stop-check.js');

function transcript(entries) {
  const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'homer-')), 't.jsonl');
  fs.writeFileSync(f, entries.map(e => JSON.stringify(e)).join('\n') + '\n');
  return f;
}
const user = text => ({ type: 'user', message: { role: 'user', content: text } });
const say = text => ({ type: 'assistant', message: { role: 'assistant', content: [{ type: 'text', text }] } });
const tool = () => ({ type: 'assistant', message: { role: 'assistant', content: [{ type: 'tool_use', id: 't1', name: 'Bash', input: {} }] } });
const result = () => ({ type: 'user', message: { role: 'user', content: [{ type: 'tool_result', tool_use_id: 't1', content: 'ok' }] } });

function runHook(input, env = {}) {
  const out = execFileSync(process.execPath, [SCRIPT], { input: JSON.stringify(input), env: { ...process.env, ...env } }).toString();
  return out ? JSON.parse(out) : null;
}

test('blank table cells are caught', () => {
  const hits = findGaps('| Box | Speed |\n|---|---|\n| rtx | — |\n| tesla | 28.7 |');
  assert.strictEqual(hits.length, 1);
  assert.match(hits[0], /blank table cell/);
});

test('a blank cell named in an Unresolved line is excused', () => {
  assert.deepStrictEqual(findGaps('| Box | Speed |\n|---|---|\n| rtx | — |\nUnresolved: rtx speed; the box is offline until tomorrow.'), []);
  assert.strictEqual(findGaps('| Box | Speed |\n|---|---|\n| rtx | — |\nUnresolved: something else entirely.').length, 1);
});

test('table separator rows and filled tables pass', () => {
  assert.deepStrictEqual(findGaps('| a | b |\n|:--|--:|\n| 1 | 2 |'), []);
});

test('hedge phrases are caught', () => {
  for (const s of ['That should work now.', 'I did not check the log.', 'We haven\'t run it.', 'Speeds: not measured yet.', 'It probably works.', 'Presumably fine.']) {
    assert.ok(findGaps(s).length >= 1, s);
  }
});

test('ordinary prose passes', () => {
  for (const s of ['Tesla is not running Flash.', 'Ran it: 34/34 pass.', 'The run should finish by 13:05.', 'Build: 688/688, 0 errors.', 'They haven\'t run it on their cards.', 'It flags "should work" and "probably".']) {
    assert.deepStrictEqual(findGaps(s), [], s);
  }
});

test('code, quotes and Unresolved lines are exempt', () => {
  const text = '```\nshould work\n```\n> I did not check\n`not checked`\nUnresolved: run 3 not run yet; finishes 13:05.';
  assert.deepStrictEqual(findGaps(text), []);
});

test('only the final reply after the last tool call is read', () => {
  const f = transcript([user('go'), say('should work'), tool(), result(), say('Ran it: 5/5 pass.')]);
  assert.strictEqual(finalReplyText(f), 'Ran it: 5/5 pass.');
});

test('hook blocks a gappy reply and lets a clean one through', () => {
  const bad = transcript([user('go'), say('| x | — |')]);
  const out = runHook({ session_id: 'test-a', transcript_path: bad, stop_hook_active: false });
  assert.strictEqual(out.decision, 'block');
  const good = transcript([user('go'), say('All measured: 40.2 tok/s.')]);
  assert.strictEqual(runHook({ session_id: 'test-b', transcript_path: good, stop_hook_active: false }), null);
});

test('hook gives up after two bounces in one reply', () => {
  const bad = transcript([user('go'), say('not checked')]);
  const s = 'test-c';
  assert.ok(runHook({ session_id: s, transcript_path: bad, stop_hook_active: false }));
  assert.ok(runHook({ session_id: s, transcript_path: bad, stop_hook_active: true }));
  assert.strictEqual(runHook({ session_id: s, transcript_path: bad, stop_hook_active: true }), null);
});

test('HOMER_LOOP=off disables the hook', () => {
  const bad = transcript([user('go'), say('not checked')]);
  assert.strictEqual(runHook({ session_id: 'test-d', transcript_path: bad }, { HOMER_LOOP: 'off' }), null);
});
