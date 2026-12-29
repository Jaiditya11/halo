'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('path');
const { world, ref, refused, state } = require('./helpers');
const { checkReady } = require('../lib/ready');
const { loadConfig } = require('../lib/lint');
const { TOOLS } = require('../lib/session');

let w;
test.before(async () => { w = await world(); });
test.after(async () => { await w.close(); });

const drafts = (jobDir, answers) => w.write(path.join(jobDir, 'answers.json'), answers);

test('secret fields are never typed into', async () => {
  for (const field of ['<input aria-label="x" type="password">', '<input aria-label="Code" autocomplete="one-time-code">',
    '<label>Date of birth <input></label>', '<input aria-label="n" name="aadhaar_no">', '<label>Bank account number <input></label>']) {
    const { session, snap, jobDir } = await w.open(field);
    drafts(jobDir, [{ question: 'x', answer: '123' }]);
    await refused(session.call('fill', { ref: ref(snap, /textbox/), text: '123' }), /fill themselves/);
  }
});

test('only drafted text, linted, is typed', async () => {
  const { session, snap, page, jobDir } = await w.open('<label>Name <input id="n"></label><label>Why us <textarea id="t"></textarea></label><label>Start <input type="date" id="d"></label>');
  const name = ref(snap, /textbox "Name"/), why = ref(snap, /textbox "Why us"/);
  drafts(jobDir, [{ question: 'Why us', answer: 'Search.\nRanking.' }, { question: 'Bad', answer: 'I was at Initech' }]);
  await refused(session.call('fill', { ref: name, text: 'Someone Else' }), /only text from answers\.json/);
  await refused(session.call('fill', { ref: name, text: 'I was at Initech' }), /breaks a rule/);
  await refused(session.call('fill', { ref: name, text: 'Sam\nExample' }), /line breaks/);
  await session.call('fill', { ref: name, text: 'Sam Example' });
  await session.call('fill', { ref: why, text: 'Search.\nRanking.' });
  await session.call('fill', { ref: ref(snap, /Start/), text: '2027-01-04' });
  assert.equal(await page.inputValue('#t'), 'Search.\nRanking.');
  assert.equal(await page.inputValue('#n'), 'Sam Example');
});

test('a span inside a label cannot redirect a fill into another field', async () => {
  const { session, snap } = await w.open('<label><span style="cursor:pointer">Hint</span><input type="password"></label>');
  await refused(session.call('fill', { ref: ref(snap, /Hint/), text: '' }), /Refused/);
});

test('each role has only its own tools and statuses', async () => {
  assert.ok(!TOOLS.checker.includes('fill') && !TOOLS.checker.includes('upload_resume'));
  assert.deepEqual(TOOLS.writer, ['report']);
  assert.ok(!TOOLS.verifier.some((t) => ['click', 'fill', 'open_page', 'report'].includes(t)));
  await refused(w.job('checker').session.call('fill', { ref: 'e1', text: 'x' }), /no tool/);
  await refused(w.job('verifier').session.call('click', { ref: 'e1' }), /no tool/);
  await refused(w.job('verifier').session.call('read_page'), /no open tab/);
  await refused(w.job('checker').session.call('report', { status: 'ready' }), /must be one of/);
  await refused(w.job('filler').session.call('report', { status: 'drafted' }), /must be one of/);
  await refused(w.job('filler').session.call('report', { status: 'needs-answers' }), /list of questions/);
  const { session, jobDir } = w.job('checker');
  await session.call('report', { status: 'open', postedOn: '2026-12-01', company: 'Acme', role_title: 'Engineer' });
  assert.deepEqual(state(jobDir, 'outcome.json'),
    { role: 'checker', status: 'open', postedOn: '2026-12-01', company: 'Acme', role_title: 'Engineer' });
});

test('the writer works without a browser; drafted needs complete, clean answers', async () => {
  const { session, jobDir } = w.job('writer', { getContext: async () => { throw new Error('no browser'); } });
  const report = () => session.call('report', { status: 'drafted' });
  await assert.rejects(report(), /answers\.json/);
  w.write(path.join(jobDir, 'questions.json'), [{ question: 'Why us? *', required: true, limit: 20 },
    { question: 'Resume', type: 'file', required: true }, { question: 'I agree to the terms', type: 'checkbox', required: true }]);
  drafts(jobDir, []);
  await refused(report(), /has no answer/);
  drafts(jobDir, [{ question: 'Why us?', answer: 'x'.repeat(30) }]);
  await refused(report(), /limit 20/);
  drafts(jobDir, [{ question: 'Why us?', answer: 'At [Company]' }]);
  await refused(report(), /placeholder/);
  drafts(jobDir, [{ question: 'Why us?', answer: 'Search.' }]);
  await report();
  assert.equal(state(jobDir, 'outcome.json').status, 'drafted');
});

test('email drafts: sign-off and word limit', async () => {
  w.write(path.join(w.workspace, 'lint.json'), { presets: [], phrases: ['Initech'], bannedWords: [], signOff: 'Best,\nSam, Initech' });
  const { session, jobDir } = w.job('writer', { channel: 'email' });
  const email = (body) => w.write(path.join(jobDir, 'email.json'), { to: 'jobs@acme.test', sourceUrl: 'https://acme.test/', subject: 'Hello', body });
  const report = () => session.call('report', { status: 'drafted' });
  email('Hi there.');
  await refused(report(), /end with the sign-off/);
  email(`${'word '.repeat(130)}\n\nBest,\nSam, Initech`);
  await refused(report(), /130 words/);
  email(`${'word '.repeat(129)}\n\nBest,\nSam, Initech`);
  await report();
  w.write(path.join(w.workspace, 'lint.json'), { presets: ['teamSize', 'leavingJob', 'prCounts'], phrases: ['Initech'], bannedWords: ['synergy'] });
});

const form = `<form onsubmit="return false">
<label>Full name <input id="n"></label>
<label>Why us <textarea></textarea></label>
<label>Notice <select><option>Choose</option><option>30 days</option></select></label>
<label>Resume <input type="file" id="f"></label>
<button type="button" onclick="f.click()">Attach resume</button>
<button type="submit">Submit application</button></form>`;

test('filler: fill, select, upload, then ready only when the form matches', async () => {
  w.write(path.join(w.workspace, 'resume/file/Sam CV.pdf'), '%PDF-1.4');
  const { session, snap, page, jobDir } = await w.open(form);
  const submit = ref(snap, /button "Submit application"/);
  drafts(jobDir, [{ question: 'Full name', answer: 'Sam Example' }, { question: 'Why us', answer: 'Search.' }, { question: 'Notice', answer: '30 days' }]);
  const ready = (finalButtonRef) => session.call('report', { status: 'ready', finalButtonRef });
  await refused(ready(submit), /does not show the answer/);
  await refused(ready(undefined), /finalButtonRef/);
  await refused(ready(ref(snap, /button "Attach resume"/)), /not a visible final button/);
  await session.call('fill', { ref: ref(snap, /textbox "Full name"/), text: 'Sam Example' });
  await session.call('fill', { ref: ref(snap, /textbox "Why us"/), text: 'Search.' });
  await session.call('select', { ref: ref(snap, /combobox/), option: '30 days' });
  await session.call('upload_resume', { ref: ref(snap, /button "Attach resume"/) });
  assert.equal(await page.evaluate(() => f.files[0].name), 'Sam CV.pdf');
  await page.evaluate(() => { f.value = ''; });
  await session.call('upload_resume', { ref: ref(await session.call('read_page'), /button "(Choose File|Resume)"/) });
  assert.equal(await page.evaluate(() => f.files.length), 1);
  await refused(session.call('click', { ref: submit }), /final button/);

  await page.fill('#n', 'Sam at Initech');
  await refused(ready(submit), /phrase/);
  await page.fill('#n', 'Sam Example');
  await ready(submit);
  assert.equal(state(jobDir, 'outcome.json').finalButton, 'Submit application');

  const check = () => checkReady({ page, jobDir, config: loadConfig(w.workspace), channel: 'form', finalButton: 'Submit application' });
  assert.deepEqual(await check(), { ok: true, finalButton: 'Submit application', problems: [], consent: [] });
  await page.fill('#n', 'Parsed Wrong');
  assert.match((await check()).problems.join(), /Full name/);

  // The verifier reads the same tab and records fixes with a target.
  const verifier = w.job('verifier', { jobDir }).session;
  assert.match(await verifier.call('read_form'), /Parsed Wrong/);
  assert.equal((await verifier.call('screenshot')).content[0].type, 'image');
  await refused(verifier.call('verdict', { verdict: 'FIX', checklist: [], fixes: ['redo'] }), /target/);
  await verifier.call('verdict', { verdict: 'FIX', checklist: ['name'], fixes: [{ target: 'form', text: 'name differs' }] });
  assert.equal(state(jobDir, 'verdict.json').fixes[0].target, 'form');
});

test('a form over two pages: earlier answers count, unless this page contradicts them', async () => {
  const { session, snap, page, jobDir } = await w.open(`<form onsubmit="return false"><div id="one"><label>Full name <input id="n"></label>
    <button type="button" onclick="one.remove(); two.hidden = false">Next</button></div>
    <div id="two" hidden><label>Why us <textarea id="y"></textarea></label><button>Submit application</button></div></form>`);
  drafts(jobDir, [{ question: 'Full name', answer: 'Sam Example' }, { question: 'Why us', answer: 'Search.' }]);
  await session.call('fill', { ref: ref(snap, /textbox "Full name"/), text: 'Sam Example' });
  await session.call('click', { ref: ref(snap, /button "Next"/) });
  const second = await session.call('read_page');
  const ready = () => session.call('report', { status: 'ready', finalButtonRef: ref(second, /button "Submit application"/) });
  await refused(ready(), /"Why us"/);
  await session.call('fill', { ref: ref(second, /textbox "Why us"/), text: 'Search.' });
  await ready();
  assert.match(await w.job('verifier', { jobDir }).session.call('read_form'), /"earlierPage": true/);
  await page.evaluate(() => two.insertAdjacentHTML('beforeend', '<label>Full name <input value="Someone Else"></label>'));
  await refused(ready(), /"Full name"/);
});

test('custom drop-downs are read by the choice they show', async () => {
  const { session, snap, page, jobDir } = await w.open(`<form onsubmit="return false">
    <label for="c">Notice</label><div><div><div id="shown">Select...</div><div><input id="c" role="combobox" aria-autocomplete="list"></div></div></div>
    <span id="l">Country</span><button type="button" role="combobox" aria-labelledby="l">India</button>
    <button>Submit application</button></form>`);
  drafts(jobDir, [{ question: 'Notice', answer: '30 days' }, { question: 'Country', answer: 'India' }]);
  const ready = () => session.call('report', { status: 'ready', finalButtonRef: ref(snap, /button "Submit application"/) });
  await refused(ready(), /"Notice"/);
  await page.evaluate(() => { document.getElementById('shown').textContent = '30 days'; });
  await ready();
});

test('a broken rules file refuses rather than passes', async () => {
  const { session, snap, jobDir } = await w.open('<label>Name <input></label>');
  drafts(jobDir, [{ question: 'Name', answer: 'Sam Example' }]);
  w.write(path.join(w.workspace, 'lint.json'), '{ nope');
  await assert.rejects(session.call('fill', { ref: ref(snap, /textbox/), text: 'Sam Example' }), /lint\.json/);
  w.write(path.join(w.workspace, 'lint.json'), { presets: [], phrases: [], bannedWords: [] });
});

test('scan appends checked jobs', async () => {
  const { session, jobDir } = w.job('scan');
  const job = { company: 'Acme', role: 'Engineer', url: 'https://acme.test/1', postedOn: '2026-12-20', fitNote: 'search', channel: 'form' };
  await session.call('add_job', job);
  await refused(session.call('add_job', { ...job, url: 'https://linkedin.com/x' }), /blocked/);
  await refused(session.call('add_job', { ...job, channel: 'email' }), /recipient/);
  await session.call('mark_stale', { url: job.url, reason: 'closed' });
  const lines = require('fs').readFileSync(`${jobDir}/.halo/scan.jsonl`, 'utf8').trim().split('\n').map(JSON.parse);
  assert.deepEqual(lines.map((l) => l.type), ['add', 'stale']);
});

test('an unticked consent box does not stop ready, and is named for the user', async () => {
  const { session, snap, page, jobDir } = await w.open('<form><label>Why us <textarea></textarea></label><label><input type="checkbox" required> I agree to the privacy policy *</label><label><input type="checkbox"> Send me news</label><button>Submit application</button></form>');
  drafts(jobDir, [{ question: 'Why us', answer: 'Search.' }]);
  await session.call('fill', { ref: ref(snap, /textbox/), text: 'Search.' });
  await session.call('report', { status: 'ready', finalButtonRef: ref(snap, /button "Submit application"/) });
  const result = await checkReady({ page, jobDir, config: loadConfig(w.workspace), channel: 'form', finalButton: 'Submit application' });
  assert.equal(result.ok, true);
  assert.deepEqual(result.consent, ['I agree to the privacy policy *']);
});

test('after checking, a multi-step form is back at its first step for the filler', async () => {
  const { session, snap, page } = await w.open('<div id="a"><label>First name <input></label><button type="button" onclick="a.hidden=true;b.hidden=false">Next</button></div><div id="b" hidden><label>Project <input></label></div>', { role: 'checker' });
  await session.call('click', { ref: ref(snap, /button "Next"/) });
  assert.equal(await page.isVisible('#b'), true);
  await session.call('report', { status: 'open' });
  assert.equal(await page.isVisible('#a'), true);
  assert.equal(await page.isVisible('#b'), false);
});

test('a resume upload listed as a question needs an attached file, not matching text', async () => {
  const { session, snap, page, jobDir } = await w.open('<form><label>Resume * <input type="file" id="f"></label><label>Why us <input></label><button>Submit application</button></form>');
  const questions = [{ question: 'Resume *', required: true, type: 'text' }, { question: 'Why us', required: true }];
  w.write(path.join(jobDir, 'questions.json'), questions);
  drafts(jobDir, [{ question: 'Why us', answer: 'Search.' }]);
  await w.job('writer', { jobDir }).session.call('report', { status: 'drafted' });

  drafts(jobDir, [{ question: 'Resume *', answer: 'Attached resume' }, { question: 'Why us', answer: 'Search.' }]);
  await session.call('fill', { ref: ref(snap, /textbox "Why us"/), text: 'Search.' });
  const ready = () => session.call('report', { status: 'ready', finalButtonRef: ref(snap, /button "Submit application"/) });
  await refused(ready(), /Resume/);
  await page.setInputFiles('#f', { name: 'Sam.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4') });
  await ready();
});
