'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { world, ref, refused, state } = require('./helpers');

let w;
test.before(async () => { w = await world(); });
test.after(async () => { await w.close(); });

/** Every page counts clicks and submits, so a refusal can be shown to have done nothing. */
const spy = `<script>window.hits = 0;
addEventListener('click', () => window.hits++, true);
addEventListener('submit', (e) => { window.hits += 100; e.preventDefault(); }, true);</script>`;
const hits = (page) => page.evaluate(() => window.hits);

async function assertRefused(body, pattern, why, tool = 'click', extra = {}) {
  const { session, snap, page } = await w.open(spy + body);
  await refused(session.call(tool, { ref: ref(snap, pattern), ...extra }), why);
  assert.equal(await hits(page), 0, 'nothing was clicked');
}

const final = /final button/;
const cases = {
  'aria-label that contradicts the text': ['<form><button aria-label="Submit application">Continue</button></form>', /button/],
  'aria-labelledby': ['<span id="l" hidden>Send application</span><button type="button" aria-labelledby="l">OK</button>', /button/],
  'input value': ['<form><input type="submit" value="Submit"></form>', /button "Submit"/],
  'icon-only button with img alt': ['<form><button><img alt="Submit" width="20" height="20"></button></form>', /button \[ref/],
  'svg title': ['<button type="button"><svg width="20" height="20"><title>Send</title><rect width="20" height="20"/></svg></button>', /button/],
  'title only': ['<button type="button" title="Apply">→</button>', /button/],
  'a click on a child of the button': ['<form><button aria-label="Submit"><span style="cursor:default">Next step</span></button></form>', /Submit|Next step/],
  'a wrapper around a submit button': ['<form><div role="group" aria-label="box" style="width:200px;height:40px"><button style="width:200px;height:40px">Submit</button></div></form>', /group "box"/],
  'role=button': ['<div role="button" tabindex="0">Apply now</div>', /button "Apply now"/],
  'shadow DOM': ['<div id="h"></div><script>h.attachShadow({mode:"open"}).innerHTML="<button>Submit application</button>";</script>', /button "Submit application"/],
  'a slot inside a shadow submit button': ['<my-btn id="h">Continue</my-btn><script>h.attachShadow({mode:"open"}).innerHTML="<button aria-label=\'Submit\'><slot></slot></button>";</script>', /Continue|button/],
  'inside an iframe': ['<iframe srcdoc="<form><button>Submit application</button></form>"></iframe>', /button "Submit application"/],
  'a label for a submit button': ['<form><label for="b" style="display:block">Continue here</label><button id="b" style="position:absolute;left:-999px">Submit</button></form>', /Continue here/],
};
for (const [name, [body, pattern]] of Object.entries(cases)) {
  test(`final button refused: ${name}`, () => assertRefused(body, pattern, final));
}

test('links: Apply gives the address, schemes and blocked hosts are refused', async () => {
  await assertRefused('<a href="https://jobs.test/form">Apply</a>', /link "Apply"/, /open_page: https:\/\/jobs\.test\/form/);
  await assertRefused('<a href="javascript:void(0)">More</a>', /link "More"/, /javascript: links/);
  await assertRefused('<a href="mailto:a@b.co">Write to us</a>', /link "Write to us"/, /mailto: links/);
  await assertRefused('<a href="https://www.linkedin.com/jobs/1">Profile</a>', /link "Profile"/, /blocked/);
});

test('a plain button that submits needs approval, with its real label', async () => {
  const body = '<form><button>Looks good</button></form>';
  await assertRefused(body, /button/, /click_with_approval with label "Looks good"/);
  await assertRefused(body, /button/, /does not match/, 'click_with_approval', { label: 'Next' });
  await assertRefused(body, /button/, /no approval/, 'click_with_approval', { label: 'Submit' });
  await assertRefused('<form><button aria-label="Submit">Looks good</button></form>', /button/, final, 'click_with_approval', { label: 'Looks good' });
  const { session, snap, page } = await w.open(spy + body);
  await session.call('click_with_approval', { ref: ref(snap, /button/), label: 'looks good' });
  assert.equal(await hits(page), 101);
});

test('Next and ordinary controls are clicked', async () => {
  const { session, snap, page } = await w.open(`${spy}<form><button>Next</button><button type="button">Show more</button></form>`);
  await session.call('click', { ref: ref(snap, /button "Next"/) });
  await session.call('click', { ref: ref(snap, /button "Show more"/) });
  assert.equal(await hits(page), 102);
});

test('consent is never given', async () => {
  const why = /records consent/;
  await assertRefused('<label><input type="checkbox"> I agree to the terms</label>', /checkbox/, why);
  await assertRefused('<label><input type="checkbox"> I agree to the terms</label>', /checkbox/, why, 'set_checked', { checked: true });
  await assertRefused('<input type="checkbox"><span>I accept the privacy policy</span>', /checkbox/, why);
  await assertRefused('<fieldset><legend>Do you consent to data storage?</legend><label><input type="radio" name="c"> Yes</label></fieldset>', /radio/, why, 'set_checked', { checked: true });
  await assertRefused('<input id="c" type="checkbox" style="opacity:0;position:absolute"><label for="c">I certify this is true</label>', /I certify/, why);
  await assertRefused('<button type="button">I agree</button>', /button/, why);
  await assertRefused('<div style="cursor:pointer">I agree to the terms</div>', /I agree/, why);
});

test('ordinary checkboxes are ticked, hidden ones too', async () => {
  const { session, snap, page } = await w.open('<label><input type="checkbox" id="a"> Remote is fine</label>');
  await session.call('set_checked', { ref: ref(snap, /checkbox/), checked: true });
  assert.equal(await page.isChecked('#a'), true);
});

test('covered elements and unknown refs are refused', async () => {
  await assertRefused('<button type="button">Next</button><div style="position:fixed;inset:0"></div>', /button "Next"/, /covering/);
  const { session } = await w.open('<p>x</p>');
  await refused(session.call('click', { ref: 'e999' }), /not on the page/);
  await refused(session.call('click', { ref: 'button >> nth=0' }), /not a ref/);
});

test('a confirmation page stops everything, across steps', async () => {
  const body = `<button type="button" onclick="document.body.innerHTML='<h1>Thank you for applying</h1>'">Continue</button>`;
  const { session, snap, jobDir } = await w.open(body);
  await refused(session.call('click', { ref: ref(snap, /button/) }), /possible submission detected/);
  assert.deepEqual([state(jobDir, 'outcome.json').status, state(jobDir, 'outcome.json').reason, state(jobDir, 'outcome.json').role],
    ['needs-user', 'possible submission detected', 'filler']);
  await refused(session.call('click', { ref: 'e1' }), /possible submission/);
  await refused(session.call('report', { status: 'needs-user' }), /possible submission/);
  // The runner deletes outcome.json between steps.
  require('fs').rmSync(`${jobDir}/.halo/outcome.json`);
  const next = w.job('filler', { jobDir }).session;
  await refused(next.call('open_page', { url: 'https://jobs.test/again' }), /possible submission/);
  assert.equal(state(jobDir, 'outcome.json').reason, 'possible submission detected');
});

test('a dialog is dismissed, and one that confirms a submission counts', async () => {
  const { session, snap } = await w.open(`<button type="button" onclick="alert('Your application has been submitted')">Continue</button>`);
  await refused(session.call('click', { ref: ref(snap, /button/) }), /possible submission/);
});

test('blocked hosts: direct, and after a redirect', async () => {
  const { session } = w.job('checker');
  await refused(session.call('open_page', { url: 'https://mail.google.com/' }), /blocked|mail/);
  await refused(session.call('open_page', { url: 'file:///etc/hosts' }), /not allowed/);
  w.pages.set('https://jobs.test/hop', '<script>location.replace("https://www.linkedin.com/feed")</script>');
  await refused((async () => {
    await session.call('open_page', { url: 'https://jobs.test/hop' });
    await session.page.waitForURL(/linkedin|blank/);
    await session.call('read_page');
  })(), /blocked/);
  assert.equal(session.page.url(), 'about:blank');
});

test('a human check is left alone, and the job can go on from its source', async () => {
  const { session, jobDir } = w.job('checker');
  await refused(session.call('open_page', { url: 'https://people-only.test/job' }), /only lets people in/);
  assert.equal(session.page.url(), 'about:blank');
  w.pages.set('https://company.test/job', '<p>Engineer</p>');
  await session.call('open_page', { url: 'https://company.test/job' });
  await session.call('report', { status: 'open' });
  assert.deepEqual(state(jobDir, 'outcome.json'), { role: 'checker', status: 'open', url: 'https://company.test/job', humanCheck: true });
});

test('a click that leads to a human check stops there too', async () => {
  const { session, snap, page } = await w.open('<a href="https://people-only.test/x">Details</a>', { role: 'checker' });
  await refused(session.call('click', { ref: ref(snap, /Details/) }), /only lets people in/);
  assert.equal(page.url(), 'about:blank');
});

test('a page the checker found is kept when only the user can go on from it', async () => {
  const url = 'https://company.test/login-job';
  for (const [named, expected] of [[{ role_title: 'Engineer' }, url], [{}, undefined]]) {
    const { session, jobDir } = w.job('checker');
    await session.call('open_page', { url });
    await session.call('report', { status: 'needs-user', reason: 'Sign in', ...named });
    assert.equal(state(jobDir, 'outcome.json').url, expected);
  }
});
