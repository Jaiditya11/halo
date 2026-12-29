'use strict';
// The tools an agent can call. Every decision is made from the real element, never from the agent's words.
const fs = require('fs');
const path = require('path');
const dom = require('./dom');
const rules = require('./rules');
const lintRules = require('./lint');
const state = require('./state');
const browserTab = require('./browser');
const { snapshot, readForm, confirmationKeys } = require('./page');
const { emailProblems, draftProblems, formProblems } = require('./ready');
const { resumeUpload } = require('./resume');

const BROWSE = ['open_page', 'read_page', 'screenshot'];
const TOOLS = {
  checker: [...BROWSE, 'click', 'click_with_approval', 'report'],
  writer: ['report'],
  filler: [...BROWSE, 'fill', 'select', 'set_checked', 'upload_resume', 'click', 'click_with_approval', 'report'],
  verifier: ['read_page', 'screenshot', 'read_form', 'verdict'],
  scan: ['add_job', 'mark_stale'],
};
const STATUSES = {
  checker: ['open', 'closed', 'skip', 'needs-user'],
  writer: ['drafted', 'needs-user'],
  filler: ['ready', 'needs-answers', 'needs-user'],
};
/** The roles that can change a page, and so must watch for a submission. */
const ACTING = ['checker', 'filler'];

class Refusal extends Error {}
const refuse = (why) => { throw new Refusal(`Refused: ${why}`); };
const same = (s) => s.replace(/\s+/g, ' ').trim();

class Session {
  /** `getContext` returns the BrowserContext of Halo's Chrome; the writer and scan never call it. */
  constructor({ role, jobDir, workspace, channel = 'form', getContext }) {
    if (!Object.hasOwn(TOOLS, role)) throw new Error(`unknown role ${role}`);
    if (!jobDir) throw new Error('HALO_JOB_DIR is not set');
    Object.assign(this, { role, jobDir, workspace, channel, getContext });
    this.acting = ACTING.includes(role);
    this.page = null;
    this.baseline = null;
    this.dialogs = [];
    this.opened = null; // the last address opened, and whether anything was clicked since
    this.clicked = false;
    this.challenged = false; // the tab is showing a "verify you are human" page
    this.humanCheck = false; // one was met at any point
  }

  async call(name, args = {}) {
    if (!TOOLS[this.role].includes(name)) refuse(`there is no tool "${name}" for this agent`);
    return this[name](args);
  }

  // Tab

  async tab({ create = false } = {}) {
    if (!this.page || this.page.isClosed()) {
      const context = await this.getContext();
      let page = await browserTab.findTab(context, this.jobDir);
      if (!page) {
        if (!create) refuse(this.role === 'verifier' ? 'this job has no open tab' : 'no tab yet; call open_page first');
        page = await context.newPage();
      }
      this.attach(page);
      await browserTab.saveTab(page, this.jobDir);
    }
    return this.page;
  }

  attach(page) {
    this.page = page;
    this.baseline = null;
    page.setDefaultTimeout(5000);
    page.on('response', (response) => {
      try {
        if (!response.request().isNavigationRequest() || response.frame() !== page.mainFrame()) return;
        this.challenged = response.headers()['cf-mitigated'] === 'challenge';
      } catch { /* the frame is gone */ }
    });
    // Dialogs can only be dismissed.
    if (this.acting) page.on('dialog', (d) => { this.dialogs.push(d.message()); d.dismiss().catch(() => {}); });
  }

  /** The tab, checked before anything is read from it or done to it. */
  async current() {
    const page = await this.tab();
    await this.leaveBlocked(page);
    await this.leaveHumanCheck(page);
    if (this.acting) await this.watchForSubmission(page);
    return page;
  }

  /** These checks turn away a browser driven by software, even when the user ticks the box. So leave, never solve. */
  async leaveHumanCheck(page) {
    for (let i = 0; this.challenged && i < 10; i++) await page.waitForTimeout(500); // some pass by themselves
    if (!this.challenged) return;
    this.humanCheck = true;
    this.opened = null;
    this.challenged = false;
    if (this.acting) await page.goto('about:blank').catch(() => {});
    refuse('this site only lets people in, with a human check. Do not open it again.');
  }

  async leaveBlocked(page, response) {
    const urls = [page.url()];
    for (let r = response?.request(); r; r = r.redirectedFrom()) urls.push(r.url());
    const why = urls.filter((u) => u !== 'about:blank' && !u.startsWith('chrome-error:')).map(rules.blockedURL).find(Boolean);
    if (!why) return;
    if (this.acting) await page.goto('about:blank').catch(() => {});
    refuse(why);
  }

  // Submission watch

  async keys(page) {
    for (let attempt = 0; ; attempt++) {
      try { return await confirmationKeys(page); } catch (e) {
        if (attempt >= 3) throw new Error(`could not check the page: ${e.message.split('\n')[0]}`);
        await page.waitForTimeout(300);
      }
    }
  }

  async watchForSubmission(page, extra = []) {
    const now = await this.keys(page);
    const fresh = this.baseline ? now.filter((k) => !this.baseline.has(k)) : [];
    this.baseline = new Set([...(this.baseline ?? []), ...now]);
    const said = [...this.dialogs.splice(0), ...extra];
    if (!fresh.length && !said.some((t) => rules.confirmations(t).length)) return;
    state.recordSubmission(this.jobDir, this.role, page.url());
    refuse(`${state.SUBMITTED}. Stop now; do nothing else on this job.`);
  }

  /** After a possible submission nothing more is done, and every later step hears the same. */
  checkNotSubmitted() {
    if (!state.submissionSeen(this.jobDir)) return;
    state.recordSubmission(this.jobDir, this.role, this.page?.url());
    refuse(`${state.SUBMITTED}. No further actions on this job.`);
  }

  /** Run one action on the page, then look at what it did. */
  async act(fn) {
    this.checkNotSubmitted();
    const page = await this.current();
    const popups = [];
    const onPopup = (p) => popups.push(p);
    page.on('popup', onPopup);
    try {
      const result = await fn(page);
      await page.waitForTimeout(600);
      await page.waitForLoadState('domcontentloaded').catch(() => {});
      const popupText = [];
      for (const p of popups) {
        await p.waitForLoadState('domcontentloaded').catch(() => {});
        popupText.push(await p.evaluate(dom.pageText).catch(() => ''));
      }
      await this.watchForSubmission(page, popupText);
      await this.leaveBlocked(page);
      await this.leaveHumanCheck(page);
      await browserTab.saveTab(page, this.jobDir);
      const opened = popups.map((p) => p.url()).filter((u) => !rules.blockedURL(u));
      return opened.length ? `${result}\nA new tab opened, which you cannot use. To continue there, open_page: ${opened.join(' ')}` : result;
    } finally {
      page.off('popup', onPopup);
    }
  }

  async element(page, ref) {
    if (typeof ref !== 'string' || !/^(f\d+)?e\d+$/.test(ref)) refuse('not a ref from read_page');
    const handle = await page.locator(`aria-ref=${ref}`).elementHandle({ timeout: 2000 }).catch(() => null);
    if (!handle) refuse(`ref ${ref} is not on the page; call read_page again`);
    const frame = await handle.ownerFrame();
    if (!frame || (frame.url().startsWith('http') && rules.blockedURL(frame.url()))) refuse('this element is in a blocked frame');
    return handle;
  }

  /** The control a ref stands for, with its real attributes. */
  async field(page, ref) {
    const element = await this.element(page, ref);
    const handle = (await element.evaluateHandle(dom.controlOf)).asElement();
    return { handle, facts: await handle.evaluate(dom.fieldFacts) };
  }

  // Browser tools

  async open_page({ url }) {
    const why = rules.blockedURL(url);
    if (why) refuse(why);
    this.checkNotSubmitted();
    const page = await this.tab({ create: true });
    if (page.url() !== 'about:blank') await this.current();
    // A fresh load may empty the form, so earlier pages no longer count.
    if (this.role === 'filler') state.writeState(this.jobDir, 'fields.json', []);
    const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 30000 });
    await page.waitForLoadState('load', { timeout: 5000 }).catch(() => {});
    await this.leaveBlocked(page, response);
    await this.leaveHumanCheck(page);
    // Opening an address submits nothing, so whatever this page says is where we start.
    this.dialogs.length = 0;
    this.baseline = new Set(await this.keys(page));
    this.opened = url;
    this.clicked = false;
    await browserTab.saveTab(page, this.jobDir);
    return `Opened ${page.url()} (HTTP ${response?.status() ?? '?'}). Call read_page.`;
  }

  async read_page() {
    return snapshot(await this.current());
  }

  async screenshot() {
    const page = await this.current();
    const data = await page.screenshot({ type: 'jpeg', quality: 60, timeout: 15000 });
    return { content: [{ type: 'image', data: data.toString('base64'), mimeType: 'image/jpeg' }] };
  }

  /** True when the user or the writer wrote exactly this. */
  drafted(text) {
    const read = (file) => {
      const list = state.readJSON(file, []);
      if (!Array.isArray(list)) throw new Error(`${path.basename(file)} must be a list`);
      return list.map((item) => item?.answer).filter((a) => typeof a === 'string');
    };
    return [...read(path.join(this.jobDir, 'answers.json')), ...read(path.join(this.workspace, 'standard-answers.json'))]
      .some((a) => same(a) === same(text));
  }

  async fill({ ref, text }) {
    if (typeof text !== 'string') refuse('text must be a string');
    return this.act(async (page) => {
      const { handle, facts } = await this.field(page, ref);
      const textTypes = ['text', 'email', 'tel', 'url', 'number', 'search', 'date', 'month', ''];
      const multiline = facts.tag === 'TEXTAREA' || (facts.editable && facts.tag !== 'INPUT');
      const secret = rules.secretField(facts);
      if (secret) refuse(`this is a field the user must fill themselves (${secret})`);
      if (!multiline && !(facts.tag === 'INPUT' && textTypes.includes(facts.type))) refuse('this is not a text field');
      if (!multiline && /[\r\n\u2028\u2029]/.test(text)) refuse('line breaks are only allowed in multi-line fields');
      const hits = lintRules.lint(text, lintRules.loadConfig(this.workspace));
      if (hits.length) refuse(`the text breaks a rule (${lintRules.describe(hits)})`);
      const date = facts.tag === 'INPUT' && ['date', 'month'].includes(facts.type);
      if (text && !date && !this.drafted(text)) {
        refuse('only text from answers.json or the standard answers can be typed, word for word. If an answer is missing, report needs-answers.');
      }
      await handle.fill(text.replace(/\r\n?/g, '\n'));
      return 'Filled.';
    });
  }

  async select({ ref, option }) {
    if (typeof option !== 'string' || !option) refuse('option must be the text of an option');
    return this.act(async (page) => {
      const { handle, facts } = await this.field(page, ref);
      if (facts.tag !== 'SELECT') refuse('this is not a drop-down list; click it and then click the option');
      const secret = rules.secretField(facts);
      if (secret) refuse(`this is a field the user must fill themselves (${secret})`);
      if ([...facts.labels, facts.name, option].some((t) => rules.CONSENT_FIELD.test(rules.words(t)))) {
        refuse('this records consent; the user must choose it');
      }
      const value = await handle.evaluate((el, want) => {
        const n = (s) => s.replace(/\s+/g, ' ').trim().toLowerCase();
        const o = [...el.options].find((x) => n(x.label) === n(want)) || [...el.options].find((x) => x.value === want);
        return o ? o.value : null;
      }, option);
      if (value === null) refuse(`no option "${option}"`);
      await handle.selectOption({ value });
      return 'Selected.';
    });
  }

  async set_checked({ ref, checked }) {
    if (typeof checked !== 'boolean') refuse('checked must be true or false');
    return this.act(async (page) => {
      const { handle } = await this.field(page, ref);
      const facts = await handle.evaluate(dom.inspect, handle);
      if (!facts.toggle) refuse('this is not a checkbox or radio button');
      if (facts.submits) refuse('this control submits the form');
      this.checkConsent(facts);
      this.checkLinks(facts);
      if (facts.actionNames.some(rules.isFinalLabel)) refuse(`"${facts.label}" is a final button; only the user clicks it`);
      try { await handle.setChecked(checked, { timeout: 2000 }); } catch (e) {
        // Styled boxes hide the real input; clicking the input itself is still exact.
        const done = await handle.evaluate((el, want) => {
          if (el.tagName !== 'INPUT' || !['checkbox', 'radio'].includes(el.type) || el.disabled) return false;
          if (el.checked !== want) el.click();
          return el.checked === want;
        }, checked);
        if (!done) throw e;
      }
      return checked ? 'Checked.' : 'Unchecked.';
    });
  }

  async upload_resume({ ref }) {
    return this.act(async (page) => {
      const file = resumeUpload(this.workspace);
      const element = await this.element(page, ref);
      const control = (await element.evaluateHandle(dom.controlOf)).asElement();
      if (await control.evaluate((el) => el.tagName === 'INPUT' && el.type === 'file')) {
        await control.setInputFiles(file);
      } else {
        // A button that opens the file picker gets the same checks as any click.
        const target = await this.clickable(element, null);
        const [chooser] = await Promise.all([
          page.waitForEvent('filechooser', { timeout: 4000 }).catch(() => null),
          target.click(),
        ]);
        if (!chooser) refuse('that did not open a file picker; use the ref of the upload control');
        await chooser.setFiles(file);
      }
      return `Uploaded ${file.name}.`;
    });
  }

  checkConsent(facts) {
    const boxed = facts.consentTexts.find((t) => rules.CONSENT_FIELD.test(rules.words(t)));
    const linkOnly = facts.links.length && !facts.button && !facts.toggle;
    const worded = !linkOnly && facts.actionNames.find((t) => t.length < 200 && rules.CONSENT_BUTTON.test(rules.norm(t)));
    if (boxed || worded) refuse(`"${(boxed || worded).slice(0, 80)}" records consent; only the user can do that`);
  }

  checkLinks(facts) {
    for (const { raw, href } of facts.links) {
      const scheme = raw.match(/^(javascript|mailto|file|data|vbscript|blob):/i);
      if (scheme) refuse(`${scheme[1].toLowerCase()}: links are not allowed`);
      const why = href && rules.blockedURL(href);
      if (why) refuse(why);
    }
  }

  /** The element that will receive the click, after every check. `approved` is click_with_approval's label. */
  async clickable(element, approved) {
    await element.scrollIntoViewIfNeeded({ timeout: 2000 }).catch(() => refuse('the element is not visible'));
    const hit = (await element.evaluateHandle(dom.hitTarget)).asElement();
    if (!hit) refuse('something is covering this element, or it has no size; call read_page again');
    const facts = await hit.evaluate(dom.inspect, element);
    if (facts.frame) refuse('click an element inside the frame, not the frame');
    if (facts.file) refuse('use upload_resume for file fields');
    const names = facts.actionNames.length || facts.toggle ? facts.actionNames : facts.hints;
    const final = names.find(rules.isFinalLabel);
    if (final) {
      const link = facts.links.find((l) => !rules.blockedURL(l.href) && !/^(javascript|#)/i.test(l.raw));
      if (link && !facts.button) refuse(`"${final.slice(0, 80)}" is a link. To follow it, use open_page: ${link.href}`);
      refuse(`"${final.slice(0, 80)}" is a final button. Only the user clicks it.`);
    }
    this.checkLinks(facts);
    this.checkConsent(facts);
    if (approved !== null) {
      const real = [facts.shown, facts.spoken, facts.label].filter(Boolean).map(rules.norm);
      if (!real.includes(rules.norm(approved))) refuse(`the label does not match; this element says "${facts.label}"`);
    } else if (facts.submits) {
      const own = [facts.shown, facts.spoken].filter(Boolean);
      if (!own.length && !facts.label) refuse('this unlabelled button submits the form; the user must click it');
      if (!(own.length ? own : [facts.label]).every(rules.isSafeSubmitLabel)) {
        refuse(`this button submits a form. If it is not the final step, use click_with_approval with label "${facts.label}".`);
      }
    }
    return hit;
  }

  /** A click may leave this page of the form, so note what it says now for the final check. */
  async remember(page) {
    if (this.role !== 'filler') return;
    const key = (f) => JSON.stringify([f.group, f.label, f.type]);
    const now = await readForm(page);
    const keys = new Set(now.map(key));
    const kept = (state.readState(this.jobDir, 'fields.json') ?? []).filter((f) => !keys.has(key(f)));
    state.writeState(this.jobDir, 'fields.json', [...kept, ...now]);
  }

  async click({ ref }) {
    return this.act(async (page) => {
      const target = await this.clickable(await this.element(page, ref), null);
      await this.remember(page);
      this.clicked = true;
      await target.click();
      return 'Clicked. Call read_page to see the result.';
    });
  }

  async click_with_approval({ ref, label }) {
    if (typeof label !== 'string' || !label.trim()) refuse('label is required');
    if (rules.isFinalLabel(label)) refuse(`"${label}" is a final button; no approval can allow it`);
    return this.act(async (page) => {
      const target = await this.clickable(await this.element(page, ref), label);
      await this.remember(page);
      this.clicked = true;
      await target.click();
      return 'Clicked. Call read_page to see the result.';
    });
  }

  // Finishing

  async report(args) {
    const { status, finalButtonRef } = args;
    if (!STATUSES[this.role].includes(status)) refuse(`status must be one of ${STATUSES[this.role].join(', ')}`);
    this.checkNotSubmitted();
    const outcome = { role: this.role };
    // The checker also names the job, for links added by address alone.
    const named = this.role === 'checker' ? ['company', 'role_title'] : [];
    for (const key of ['status', 'postedOn', 'finalButtonRef', 'reason', 'issues', 'questions', ...named]) {
      if (args[key] !== undefined) outcome[key] = args[key];
    }
    if (status === 'needs-answers' && !(Array.isArray(args.questions) && args.questions.length)) {
      refuse('needs-answers needs the list of questions');
    }
    if (status === 'drafted') {
      this.mustBeClean(draftProblems(this.jobDir, lintRules.loadConfig(this.workspace), this.channel));
    }
    if (status === 'ready') {
      const config = lintRules.loadConfig(this.workspace);
      if (this.channel === 'email') {
        this.mustBeClean(emailProblems(this.jobDir, config));
      } else {
        const page = await this.current();
        if (!finalButtonRef) refuse('ready needs finalButtonRef, the ref of the button left for the user');
        const element = await this.element(page, finalButtonRef);
        const facts = await element.evaluate(dom.inspect, element);
        const final = facts.button && [facts.label, facts.shown, ...facts.actionNames].find((l) => l && rules.isFinalLabel(l));
        if (!final || !(await element.isVisible())) refuse(`"${facts.label}" is not a visible final button`);
        outcome.finalButton = final;
        this.mustBeClean(await formProblems(page, this.jobDir, config));
        await browserTab.saveTab(page, this.jobDir);
      }
    }
    // The checker may have stepped through a multi-page form; the filler must start at its first page.
    if (this.role === 'checker' && status === 'open' && this.clicked) await this.open_page({ url: this.opened });
    // Where the job really is, when the checker had to look past the listing. Naming the job says this page is it.
    const found = status === 'open' || (status === 'needs-user' && args.role_title);
    if (this.role === 'checker' && found && this.opened) outcome.url = this.opened;
    if (this.humanCheck) outcome.humanCheck = true;
    state.writeState(this.jobDir, 'outcome.json', outcome);
    return `Recorded: ${status}. You are done.`;
  }

  mustBeClean(problems) {
    if (problems.length) refuse(`not done yet:\n- ${problems.join('\n- ')}`);
  }

  // Verifier tools

  async read_form() {
    const now = await readForm(await this.current());
    const earlier = (state.readState(this.jobDir, 'fields.json') ?? [])
      .filter((f) => !now.some((n) => n.label === f.label && n.group === f.group && n.type === f.type));
    return JSON.stringify([...now, ...earlier.map((f) => ({ ...f, earlierPage: true }))], null, 1);
  }

  async verdict({ verdict, checklist, fixes, question, reason }) {
    if (!['PASS', 'FIX', 'NEEDS_USER', 'REJECT'].includes(verdict)) refuse('verdict must be PASS, FIX, NEEDS_USER or REJECT');
    if (checklist === undefined) refuse('checklist is required');
    if (fixes !== undefined && !(Array.isArray(fixes)
      && fixes.every((f) => ['answer', 'form'].includes(f?.target) && typeof f.text === 'string' && f.text))) {
      refuse('each fix must be {target: "answer" or "form", text}');
    }
    if (verdict === 'FIX' && !fixes?.length) refuse('FIX needs at least one fix');
    state.writeState(this.jobDir, 'verdict.json', { verdict, checklist, fixes, question, reason });
    return `Recorded: ${verdict}. You are done.`;
  }

  // Scan tools

  append(entry) {
    const file = state.statePath(this.jobDir, 'scan.jsonl');
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.appendFileSync(file, `${JSON.stringify(entry)}\n`);
  }

  async add_job(args) {
    const job = { type: 'add' };
    for (const key of ['company', 'role', 'url', 'location', 'pay', 'postedOn', 'fitNote', 'channel', 'recipient', 'recipientSourceUrl']) {
      if (args[key] === undefined || args[key] === '') continue;
      if (typeof args[key] !== 'string') refuse(`${key} must be text`);
      job[key] = args[key];
    }
    for (const key of ['company', 'role', 'url', 'postedOn', 'fitNote', 'channel']) if (!job[key]) refuse(`${key} is required`);
    if (rules.blockedURL(job.url)) refuse(rules.blockedURL(job.url));
    if (!/^\d{4}-\d{2}-\d{2}$/.test(job.postedOn) || Number.isNaN(Date.parse(job.postedOn))) refuse('postedOn must be YYYY-MM-DD');
    if (!['form', 'email'].includes(job.channel)) refuse('channel must be form or email');
    if (job.channel === 'email' && !(job.recipient && job.recipientSourceUrl)) refuse('email jobs need recipient and recipientSourceUrl');
    if (job.recipientSourceUrl && rules.blockedURL(job.recipientSourceUrl)) refuse(rules.blockedURL(job.recipientSourceUrl));
    this.append(job);
    return 'Added.';
  }

  async mark_stale({ url, reason }) {
    if (typeof url !== 'string' || typeof reason !== 'string' || !url || !reason) refuse('url and reason are required');
    this.append({ type: 'stale', url, reason });
    return 'Marked.';
  }
}

module.exports = { Session, Refusal, TOOLS, STATUSES };
