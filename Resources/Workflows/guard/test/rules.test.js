'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const rules = require('../lib/rules');
const { lint } = require('../lib/lint');

test('final and safe labels', () => {
  for (const l of ['Submit', 'SUBMIT APPLICATION', 'Apply now', 'Send', 'Finish', 'Confirm and continue', 'Sub\u200bmit', 'submitButton', 'Create account']) {
    assert.ok(rules.isFinalLabel(l), l);
  }
  for (const l of ['Next', 'Continue', 'Save and continue', 'Add another', 'Back', 'Applied Scientist']) assert.ok(!rules.isFinalLabel(l), l);
  for (const l of ['Next', 'Continue →', 'Save & continue', 'Add another role']) assert.ok(rules.isSafeSubmitLabel(l), l);
  for (const l of ['OK', 'Go', 'Done', 'Yes']) assert.ok(!rules.isSafeSubmitLabel(l), l);
});

test('blocked URLs', () => {
  for (const u of ['javascript:alert(1)', 'mailto:a@b.co', 'file:///etc/passwd', 'data:text/html,x', 'https://mail.google.com/x',
    'https://www.linkedin.com/jobs/1', 'https://LNKD.in./x', 'https://app.apollo.io', 'https://hunter.io', 'http://127.0.0.1:9222/json',
    'http://2130706433/', 'http://localhost/', 'http://[::1]/', 'https://user:pw@jobs.test/']) assert.ok(rules.blockedURL(u), u);
  for (const u of ['https://jobs.test/apply', 'http://careers.example.org/x', 'https://notlinkedin.com.example.org/']) assert.equal(rules.blockedURL(u), null, u);
});

test('secret fields', () => {
  for (const f of [{ type: 'password' }, { autocomplete: 'one-time-code' }, { autocomplete: 'bday' }, { name: 'dateOfBirth' },
    { id: 'pan_number' }, { labels: ['Aadhaar number'] }, { labels: ['Bank account'] }, { placeholder: 'Enter the CAPTCHA' }, { name: 'g-recaptcha-response' }]) {
    assert.ok(rules.secretField(f), JSON.stringify(f));
  }
  for (const f of [{ name: 'full_name' }, { labels: ['PIN code'] }, { labels: ['Which company are you at?'] }]) assert.equal(rules.secretField(f), null, JSON.stringify(f));
});

test('confirmation wording, but not boilerplate', () => {
  assert.ok(rules.confirmations('Thank you for applying!').length);
  assert.ok(rules.confirmations('Your application has been received.').length);
  assert.equal(rules.confirmations('Once your application has been received we will reply.').length, 0);
});

test('never-mention lint and the exact sign-off exemption', () => {
  const config = { presets: ['teamSize', 'leavingJob', 'prCounts'], phrases: ['Initech'], bannedWords: ['synergy'], signOff: 'Best,\nSam, Initech' };
  const rulesHit = (text) => lint(text, config).map((h) => h.rule);
  assert.deepEqual(rulesHit('We are a team of two developers'), ['teamSize', 'teamSize']);
  assert.deepEqual(rulesHit('I was laid off'), ['leavingJob']);
  assert.deepEqual(rulesHit('I merged 400+ PRs'), ['prCounts']);
  assert.deepEqual(rulesHit('Great synergy at [Company]'), ['bannedWord', 'placeholder']);
  assert.deepEqual(rulesHit('Hello.\r\n\r\nBest,\r\nSam, Initech'), []);
  assert.deepEqual(rulesHit('I work at Initech.\n\nBest,\nSam, Initech'), ['phrase']);
  assert.deepEqual(rulesHit('Best,\nSam at Initech'), ['phrase']);
  assert.deepEqual(rulesHit('Search ranking used by 5000 people'), []);
});
