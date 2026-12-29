'use strict';
// A headless Chrome with a temp profile and fake https pages; no server, and never the user's Chrome.
const fs = require('fs');
const os = require('os');
const net = require('net');
const path = require('path');
const assert = require('node:assert/strict');
const { chromium } = require('playwright-core');
const { Session } = require('../lib/session');

const freePort = () => new Promise((done) => {
  const server = net.createServer().listen(0, '127.0.0.1', () => {
    const { port } = server.address();
    server.close(() => done(port));
  });
});

async function world() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'halo-guard-'));
  const port = await freePort();
  const context = await chromium.launchPersistentContext(path.join(root, 'profile'), {
    channel: 'chrome', headless: true, args: [`--remote-debugging-port=${port}`],
  });
  const pages = new Map();
  await context.route('**/*', (route) => {
    const url = route.request().url().split('?')[0];
    if (url.startsWith('https://people-only.test/')) return route.fulfill({ status: 403, headers: { 'cf-mitigated': 'challenge' }, contentType: 'text/html', body: '<title>Just a moment...</title>' });
    route.fulfill({ contentType: 'text/html; charset=utf-8', body: pages.get(url) ?? '<p>nothing here</p>' });
  });
  const workspace = path.join(root, 'workspace');
  let jobs = 0;
  const write = (file, value) => {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, typeof value === 'string' ? value : JSON.stringify(value));
  };
  write(path.join(workspace, 'lint.json'), { presets: ['teamSize', 'leavingJob', 'prCounts'], phrases: ['Initech'], bannedWords: ['synergy'], signOff: '' });
  write(path.join(workspace, 'standard-answers.json'), [{ field: 'name', answer: 'Sam Example' }, { field: 'email', answer: 'sam@example.org' }]);

  return {
    root, port, context, pages, workspace, write,
    /** A new job folder and a session for one role. */
    job(role = 'filler', options = {}) {
      const jobDir = options.jobDir ?? path.join(workspace, 'applications', `job-${++jobs}`);
      fs.mkdirSync(jobDir, { recursive: true });
      const session = new Session({ role, jobDir, workspace, getContext: async () => context, ...options });
      return { session, jobDir };
    },
    /** Open `body` as a job page in a fresh session. */
    async open(body, { role = 'filler', ...options } = {}) {
      const url = `https://jobs.test/${pages.size}`;
      pages.set(url, `<!doctype html><meta charset="utf-8"><title>Job</title><body>${body}</body>`);
      const made = this.job(role, options);
      await made.session.call('open_page', { url });
      return { ...made, url, page: made.session.page, snap: await made.session.call('read_page') };
    },
    async close() {
      await context.close();
      fs.rmSync(root, { recursive: true, force: true });
    },
  };
}

/** The ref on the first snapshot line matching `pattern`. */
function ref(snap, pattern) {
  const line = snap.split('\n').find((l) => pattern.test(l) && l.includes('[ref='));
  assert.ok(line, `no line matching ${pattern} in:\n${snap}`);
  return line.match(/\[ref=((f\d+)?e\d+)\]/)[1];
}

const refused = (promise, pattern = /./) => assert.rejects(promise, (e) => {
  assert.match(e.message, /Refused/);
  assert.match(e.message, pattern);
  return true;
});

const state = (jobDir, name) => JSON.parse(fs.readFileSync(path.join(jobDir, '.halo', name), 'utf8'));

module.exports = { world, ref, refused, state };
