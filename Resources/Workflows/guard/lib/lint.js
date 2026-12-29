'use strict';
// Never-mention rules, from <workspace>/lint.json.
const path = require('path');
const { readJSON } = require('./state');

const N = '(\\d+|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)';
const PRESETS = {
  teamSize: [
    new RegExp(`\\bteam of (only |just )?(${N}|a few)\\b`, 'i'),
    new RegExp(`\\b${N}[\\s-]+(developers?|engineers?|devs?)\\b`, 'i'),
    new RegExp(`\\b${N}[\\s-](person|man|member)\\b`, 'i'),
    /\b(small|tiny|lean) (engineering |dev |development )?team\b/i,
  ],
  leavingJob: [
    /\b(laid off|lay-?offs?|let go|former employer|was fired|got fired|terminated|redundanc(y|ies)|made redundant)\b/i,
    /\b(leaving|left|quit|quitting) (my |the )?(current |last |previous )?(job|company|role|employer)\b/i,
  ],
  prCounts: [/\b\d[\d,]*\+?\s*(PRs|pull requests|commits)\b/i],
};
const PLACEHOLDER = /\[[^\][\n]*[A-Za-z][^\][\n]*\]|\{\{[^}\n]*\}\}/;

const clean = (s) => String(s ?? '').normalize('NFKC').replace(/[\u00ad\u200b-\u200f\u2060\ufeff]/g, '')
  .replace(/[’‘]/g, "'").replace(/\r\n?/g, '\n');
const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const whole = (s) => new RegExp(`(?<![A-Za-z0-9])${escape(clean(s).trim()).replace(/\s+/g, '\\s+')}(?![A-Za-z0-9])`, 'i');

function loadConfig(workspace) {
  const config = readJSON(path.join(workspace, 'lint.json'));
  const out = { signOff: config.signOff ?? '' };
  if (typeof out.signOff !== 'string') throw new Error('lint.json: signOff must be text');
  for (const key of ['presets', 'phrases', 'bannedWords']) {
    out[key] = config[key] ?? [];
    if (!Array.isArray(out[key]) || out[key].some((v) => typeof v !== 'string')) throw new Error(`lint.json: ${key} must be a list of text`);
  }
  const unknown = out.presets.filter((p) => !PRESETS[p]);
  if (unknown.length) throw new Error(`lint.json: unknown preset ${unknown.join(', ')}`);
  return out;
}

/** Rules that `text` breaks: [{rule, match}]. */
function lint(text, config) {
  const t = clean(text);
  // The user's own sign-off may name what they otherwise never mention, but only word for word.
  const signOff = clean(config.signOff).trim();
  const unsigned = signOff ? t.split(signOff).join('\n') : t;
  const hits = [];
  const test = (rule, re, where = t) => { const m = where.match(re); if (m) hits.push({ rule, match: m[0] }); };
  for (const p of config.presets) for (const re of PRESETS[p]) test(p, re);
  for (const p of config.phrases) if (p.trim()) test('phrase', whole(p), unsigned);
  for (const w of config.bannedWords) if (w.trim()) test('bannedWord', whole(w));
  test('placeholder', PLACEHOLDER);
  return hits;
}

const describe = (hits) => hits.map((h) => `${h.rule}: "${h.match}"`).join('; ');

module.exports = { loadConfig, lint, describe };
