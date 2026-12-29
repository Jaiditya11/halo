'use strict';
// Address checking and Gmail drafts. Guard code only; no agent can reach a mail site, and nothing here sends.
const path = require('path');
const { blockedURL, norm } = require('./rules');
const { emailProblems } = require('./ready');
const { resumeUpload } = require('./resume');
const { readJSON } = require('./state');

/** ok only if the address is literally printed in the page at `url`. */
async function checkEmail(url, address, fetcher = fetch) {
  if (!/^[^\s@<>,;"]+@[^\s@<>,;"]+\.[a-z]{2,}$/i.test(address ?? '')) return { ok: false, error: 'not an email address' };
  let next = url;
  for (let hop = 0; hop < 6; hop++) {
    const why = blockedURL(next);
    if (why) return { ok: false, error: why };
    const response = await fetcher(next, {
      redirect: 'manual', signal: AbortSignal.timeout(20000),
      headers: { 'user-agent': 'Mozilla/5.0 (Macintosh) Halo', accept: 'text/html,text/plain' },
    });
    if (response.status >= 300 && response.status < 400 && response.headers.get('location')) {
      next = new URL(response.headers.get('location'), next).href;
      continue;
    }
    if (!response.ok) return { ok: false, error: `the page returned HTTP ${response.status}` };
    const body = (await response.text()).slice(0, 3_000_000);
    const escaped = address.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const found = new RegExp(`(?<![A-Za-z0-9._%+-])${escaped}(?![A-Za-z0-9_+-]|\\.[A-Za-z0-9])`, 'i').test(body);
    return found ? { ok: true, url: next } : { ok: false, error: 'the address is not printed on that page' };
  }
  return { ok: false, error: 'too many redirects' };
}

/** What differs between the Gmail compose window and what was meant. */
async function composeProblems(page, { from, email, file }) {
  const seen = await page.evaluate(() => ({
    account: [document.title, ...[...document.querySelectorAll('a[aria-label*="@"], [name=from]')]
      .map((e) => `${e.getAttribute('aria-label') ?? ''} ${e.value ?? ''}`)].join(' '),
    to: [...document.querySelectorAll('[role=dialog] [email], form [email], [data-hovercard-id*="@"]')]
      .map((e) => e.getAttribute('email') || e.getAttribute('data-hovercard-id')),
    subject: document.querySelector('input[name=subjectbox]')?.value ?? '',
    body: document.querySelector('[aria-label="Message Body"]')?.innerText ?? '',
    text: document.body.innerText,
  }));
  const problems = [];
  if (!norm(seen.account).includes(norm(from))) problems.push('the From account is not the expected address');
  if (!seen.to.some((t) => norm(t) === norm(email.to))) problems.push('the recipient is not filled in');
  if (seen.to.some((t) => ![norm(email.to), norm(from)].includes(norm(t)))) problems.push('there is another recipient');
  if (norm(seen.subject) !== norm(email.subject)) problems.push('the subject differs');
  if (!norm(seen.body).startsWith(norm(email.body))) problems.push('the body differs');
  if (!seen.text.includes(file)) problems.push('the resume is not attached');
  return problems;
}

/** Open a Gmail compose window, fill it, attach the resume and check it. Never sends. */
async function emailDraft({ page, jobDir, workspace, from, config }) {
  const problems = emailProblems(jobDir, config);
  if (problems.length) return { ok: false, error: problems.join('; ') };
  const email = readJSON(path.join(jobDir, 'email.json'));
  const file = resumeUpload(workspace);
  const query = new URLSearchParams({ view: 'cm', fs: '1', to: email.to, su: email.subject, body: email.body, authuser: from });
  await page.goto(`https://mail.google.com/mail/?${query}`, { waitUntil: 'domcontentloaded', timeout: 45000 });
  const attach = page.locator('input[type=file][name=Filedata]').first();
  try { await attach.waitFor({ state: 'attached', timeout: 30000 }); } catch {
    return { ok: false, error: 'Gmail compose did not open. Sign in to Gmail in the Halo browser, then try again.' };
  }
  await attach.setInputFiles(file);
  await page.getByText(file.name).first().waitFor({ timeout: 30000 }).catch(() => {});
  const wrong = await composeProblems(page, { from, email, file: file.name });
  return wrong.length ? { ok: false, error: wrong.join('; ') } : { ok: true, to: email.to, subject: email.subject };
}

module.exports = { checkEmail, emailDraft };
