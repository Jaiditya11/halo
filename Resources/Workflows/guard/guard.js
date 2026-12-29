#!/usr/bin/env node
'use strict';
// Halo's browser guard: `guard.js mcp --role checker|writer|filler|verifier|scan`, or one of the CLI commands below.
const path = require('path');
const { Session } = require('./lib/session');
const { serve } = require('./lib/mcp');
const browser = require('./lib/browser');
const lintRules = require('./lib/lint');
const state = require('./lib/state');
const { checkReady } = require('./lib/ready');
const { checkEmail, emailDraft } = require('./lib/email');

const [command, ...rest] = process.argv.slice(2);
const flag = (name) => {
  const i = rest.indexOf(`--${name}`);
  return i >= 0 ? rest[i + 1] : undefined;
};
const need = (name) => {
  const value = flag(name);
  if (!value) throw new Error(`--${name} is required`);
  return value;
};

/** Connected once, and only when a tool or command needs a page. */
let connected;
const context = async () => (connected ??= (await browser.connect(process.env.HALO_CDP)).contexts()[0]);

async function stdin() {
  process.stdin.setEncoding('utf8');
  let text = '';
  for await (const chunk of process.stdin) text += chunk;
  return text;
}

async function existingTab(jobDir) {
  const page = await browser.findTab(await context(), jobDir);
  if (!page) throw new Error('the tab for this job is no longer open');
  return page;
}

const commands = {
  async lint() {
    const config = lintRules.loadConfig(need('workspace'));
    const hits = lintRules.lint(await stdin(), config);
    return { ok: hits.length === 0, hits };
  },
  'check-email': () => checkEmail(need('url'), need('address')),
  async 'check-ready'() {
    const jobDir = need('job-dir');
    if (state.submissionSeen(jobDir)) return { ok: false, finalButton: null, problems: [state.SUBMITTED] };
    const config = lintRules.loadConfig(need('workspace'));
    const channel = process.env.HALO_CHANNEL === 'email' ? 'email' : 'form';
    const page = channel === 'form' ? await existingTab(jobDir) : null;
    return checkReady({ page, jobDir, config, channel, finalButton: state.readState(jobDir, 'outcome.json')?.finalButton });
  },
  async 'show-tab'() {
    await (await existingTab(need('job-dir'))).bringToFront();
    return { ok: true };
  },
  async 'email-draft'() {
    const jobDir = need('job-dir'), workspace = need('workspace'), from = need('from');
    const config = lintRules.loadConfig(workspace);
    const email = state.readJSON(path.join(jobDir, 'email.json'));
    const address = await checkEmail(email.sourceUrl, email.to);
    if (!address.ok) return address;
    const page = await (await context()).newPage();
    const result = await emailDraft({ page, jobDir, workspace, from, config });
    await browser.saveTab(page, jobDir);
    return result;
  },
};

async function main() {
  if (command === 'mcp') {
    await serve(new Session({
      role: need('role'),
      jobDir: process.env.HALO_JOB_DIR,
      workspace: process.env.HALO_WORKSPACE,
      channel: process.env.HALO_CHANNEL || 'form',
      getContext: context,
    }));
    return;
  }
  if (!Object.hasOwn(commands, command)) throw new Error(`unknown command ${command ?? ''}`);
  const result = await commands[command]();
  await new Promise((done) => process.stdout.write(`${JSON.stringify(result)}\n`, done));
}

// Exiting drops the CDP connection and leaves Chrome and its tabs as they are.
main().then(() => process.exit(0), (e) => {
  if (command === 'mcp') { process.stderr.write(`${e.message}\n`); process.exit(1); }
  process.stdout.write(`${JSON.stringify({ ok: false, error: String(e.message).split('\n')[0] })}\n`, () => process.exit(0));
});
