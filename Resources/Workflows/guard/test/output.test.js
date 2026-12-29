'use strict';
// The resume file, address checks, the Gmail draft (against a fake compose page) and the process itself.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { spawn, execFile } = require('child_process');
const readline = require('readline');
const { world } = require('./helpers');
const { resumeUpload } = require('../lib/resume');
const { checkEmail, emailDraft } = require('../lib/email');
const { loadConfig } = require('../lib/lint');

const GUARD = path.join(__dirname, '..', 'guard.js');
let w;
test.before(async () => {
  w = await world();
  w.write(path.join(w.workspace, 'resume/file/My CV (final).pdf'), '%PDF-1.4 mine');
});
test.after(async () => { await w.close(); });

test('resume: the imported file goes out unchanged, under its own name', () => {
  const file = resumeUpload(w.workspace);
  assert.equal(file.name, 'My CV (final).pdf');
  assert.equal(file.mimeType, 'application/pdf');
  assert.equal(file.buffer.toString(), '%PDF-1.4 mine');
  assert.throws(() => resumeUpload(path.join(w.root, 'empty')), /import it in Profile/);
});

test('check-email: the address must be printed, and finder sites are refused', async () => {
  const page = (body, status = 200, location) => async () => new Response(body, { status, headers: location ? { location } : {} });
  assert.equal((await checkEmail('https://acme.test/', 'jobs@acme.test', page('<a>jobs@acme.test</a>.'))).ok, true);
  assert.equal((await checkEmail('https://acme.test/', 'jobs@acme.test', page('myjobs@acme.test jobs@acme.test.au'))).ok, false);
  assert.match((await checkEmail('https://hunter.io/x', 'jobs@acme.test', page(''))).error, /blocked/);
  assert.match((await checkEmail('https://acme.test/', 'jobs@acme.test', page('', 302, 'https://rocketreach.co/x'))).error, /blocked/);
});

/** A stand-in for Gmail's compose window. Real Gmail has not been tried. */
const compose = `<title>Compose - me@example.org - Mail</title><div role="dialog">
<span id="to"></span><input name="subjectbox"><div aria-label="Message Body" style="white-space:pre-wrap"></div>
<input type="file" name="Filedata"><div id="files"></div><button onclick="window.sent=true">Send</button></div>
<script>const q = new URLSearchParams(location.search);
to.innerHTML = ''; const chip = to.appendChild(document.createElement('span'));
chip.setAttribute('email', q.get('to')); chip.textContent = q.get('to');
document.querySelector('[name=subjectbox]').value = q.get('su');
document.querySelector('[aria-label="Message Body"]').textContent = q.get('body');
document.querySelector('[type=file]').onchange = (e) => { files.textContent = e.target.files[0].name; };</script>`;

test('email draft: filled, attached, checked, never sent', async () => {
  w.pages.set('https://mail.google.com/mail/', compose);
  const { jobDir } = w.job('writer');
  w.write(path.join(jobDir, 'email.json'), { to: 'jobs@acme.test', sourceUrl: 'https://acme.test/', subject: 'Hello', body: 'Hi.\n\nSam' });
  const page = await w.context.newPage();
  const args = { page, jobDir, workspace: w.workspace, config: loadConfig(w.workspace) };
  assert.deepEqual(await emailDraft({ ...args, from: 'me@example.org' }), { ok: true, to: 'jobs@acme.test', subject: 'Hello' });
  assert.equal(await page.evaluate(() => window.sent), undefined);
  assert.match((await emailDraft({ ...args, from: 'other@example.org' })).error, /From account/);
});

test('as a process: MCP over CDP keeps one tab across roles, and the CLI answers in JSON', async () => {
  w.pages.set('https://jobs.test/e2e', '<title>E2E</title><button>Submit</button>');
  const jobDir = path.join(w.workspace, 'applications', 'e2e');
  const env = { ...process.env, HALO_CDP: `http://127.0.0.1:${w.port}`, HALO_JOB_DIR: jobDir, HALO_WORKSPACE: w.workspace };

  async function talk(role, calls) {
    const child = spawn(process.execPath, [GUARD, 'mcp', '--role', role], { env });
    const lines = readline.createInterface({ input: child.stdout })[Symbol.asyncIterator]();
    const results = [];
    let id = 0;
    for (const [method, params] of [['initialize', {}], ['tools/list', {}], ...calls]) {
      child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: ++id, method, params })}\n`);
      results.push(JSON.parse((await lines.next()).value).result);
    }
    child.stdin.end();
    await new Promise((done) => child.on('exit', done));
    return results;
  }
  const tool = (name, args = {}) => ['tools/call', { name, arguments: args }];

  const [, listed, opened, snap] = await talk('checker', [tool('open_page', { url: 'https://jobs.test/e2e' }), tool('read_page')]);
  assert.deepEqual(listed.tools.map((t) => t.name), ['open_page', 'read_page', 'screenshot', 'click', 'click_with_approval', 'report']);
  assert.match(opened.content[0].text, /Opened/);
  const button = snap.content[0].text.match(/button "Submit" \[ref=(e\d+)\]/)[1];
  const pages = w.context.pages().length;

  const [, , read, click] = await talk('filler', [tool('read_page'), tool('click', { ref: button })]);
  assert.match(read.content[0].text, /jobs\.test\/e2e/);
  assert.equal(click.isError, true);
  assert.equal(w.context.pages().length, pages, 'the filler reused the tab and nothing was closed');

  const cli = (args, input) => new Promise((done) => {
    const child = execFile(process.execPath, [GUARD, ...args], { env }, (error, stdout) => done({ error, out: JSON.parse(stdout) }));
    child.stdin.end(input ?? '');
  });
  assert.deepEqual((await cli(['lint', '--workspace', w.workspace], 'I was laid off')).out.hits[0].rule, 'leavingJob');
  assert.deepEqual((await cli(['show-tab', '--job-dir', jobDir])).out, { ok: true });
  const missing = await cli(['lint', '--workspace', '/nonexistent']);
  assert.equal(missing.error, null);
  assert.equal(missing.out.ok, false);
});
