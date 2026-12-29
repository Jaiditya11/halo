'use strict';
// Are the drafts clean, and does the form really say what they say?
const path = require('path');
const { lint, describe } = require('./lint');
const { readJSON, readState } = require('./state');
const { norm, words, isFinalLabel, blockedURL, CONSENT_FIELD } = require('./rules');
const { readForm, buttonLabels, confirmationKeys } = require('./page');

const WORD_LIMIT = 130;
const SIGN_OFF = /^\s*(best|best regards|thanks|thank you|many thanks|regards|kind regards|warm regards|warmly|cheers|sincerely|all the best)\s*[,!.]?\s*$/im;

/** A resume upload, which some forms (or agents) list as if it were a text question. */
const RESUME_FIELD = /^(please )?(upload |attach |add )?(your |a )?(resume|résumé|cv)( cv| resume)?$/;

/** A question as written on a form, without its "required" decorations. */
const questionKey = (s) => norm(s).replace(/[*:?.]+/g, '').replace(/\(?(required|optional)\)?$/, '').trim();

function emailProblems(jobDir, config) {
  const email = readJSON(path.join(jobDir, 'email.json'));
  const problems = [];
  for (const key of ['to', 'sourceUrl', 'subject', 'body']) {
    if (typeof email[key] !== 'string' || !email[key].trim()) problems.push(`email.json: ${key} is missing`);
  }
  if (problems.length) return problems;
  if (!/^[^\s@<>,;"]+@[^\s@<>,;"]+\.[a-z]{2,}$/i.test(email.to)) problems.push('email.json: "to" is not one email address');
  if (blockedURL(email.sourceUrl)) problems.push(`email.json: sourceUrl: ${blockedURL(email.sourceUrl)}`);
  const hits = lint(`${email.subject}\n${email.body}`, config);
  if (hits.length) problems.push(`email: ${describe(hits)}`);
  const body = email.body.replace(/\r\n?/g, '\n').trimEnd();
  const signOff = config.signOff.replace(/\r\n?/g, '\n').trim();
  let main = body.split(SIGN_OFF)[0];
  if (signOff) {
    if (body.endsWith(signOff)) main = body.slice(0, -signOff.length);
    else problems.push('email: the body must end with the sign-off, word for word');
  }
  const count = main.split(/\s+/).filter(Boolean).length;
  if (count >= WORD_LIMIT) problems.push(`email: ${count} words before the sign-off; must be under ${WORD_LIMIT}`);
  return problems;
}

/** answers.json on its own: clean and within limits. Returns the answers too. */
function answerFile(jobDir, config) {
  const answers = readJSON(path.join(jobDir, 'answers.json'));
  if (!Array.isArray(answers) || answers.some((a) => typeof a?.question !== 'string' || typeof a?.answer !== 'string')) {
    throw new Error('answers.json must be a list of {question, answer} with text values');
  }
  const problems = [];
  for (const a of answers) {
    const hits = lint(a.answer, config);
    if (hits.length) problems.push(`answer to "${a.question}": ${describe(hits)}`);
    if (a.limit && a.answer.length > a.limit) problems.push(`answer to "${a.question}" is ${a.answer.length} characters, limit ${a.limit}`);
    if (a.required && !a.answer.trim()) problems.push(`required question "${a.question}" has no answer`);
  }
  return { answers, problems };
}

/** The writer's drafts, before any form is touched. */
function draftProblems(jobDir, config, channel) {
  if (channel === 'email') return emailProblems(jobDir, config);
  const { answers, problems } = answerFile(jobDir, config);
  const questions = readJSON(path.join(jobDir, 'questions.json'));
  if (!Array.isArray(questions)) return ['questions.json must be a list'];
  for (const q of questions) {
    if (typeof q?.question !== 'string') return ['questions.json: each item needs a question'];
    const answer = answers.find((a) => questionKey(a.question) === questionKey(q.question));
    if (answer && q.limit && answer.answer.length > q.limit) {
      problems.push(`answer to "${q.question}" is ${answer.answer.length} characters, limit ${q.limit}`);
    }
    // Files are uploaded and consent is the user's, so neither needs a written answer.
    const theirs = q.type === 'file' || RESUME_FIELD.test(questionKey(q.question)) || CONSENT_FIELD.test(words(q.question));
    if (q.required && !theirs && !answer?.answer.trim()) problems.push(`required question "${q.question}" has no answer`);
  }
  return problems;
}

/** answers.json and the live form: both clean, and saying the same thing. */
async function formProblems(page, jobDir, config) {
  const { answers, problems } = answerFile(jobDir, config);
  const now = await readForm(page);
  // Earlier pages of a multi-page form, as they were when the agent moved on.
  const earlier = readState(jobDir, 'fields.json') ?? [];
  const fields = [...now, ...earlier];
  const typed = ['text', 'textarea', 'contenteditable', 'email', 'tel', 'url', 'search', 'number'];
  for (const f of fields) {
    if (!typed.includes(f.type) || !f.value) continue;
    const hits = lint(f.value, config);
    if (hits.length) problems.push(`form field "${f.label}": ${describe(hits)}`);
    if (f.maxLength && f.value.length > f.maxLength) problems.push(`form field "${f.label}" is over its limit`);
  }

  // What each field currently says, under every name the question could go by.
  const shown = (list) => list.flatMap((f) => {
    if (f.type === 'checkbox' || f.type === 'radio') {
      return f.checked ? [f.label, 'yes'].map((value) => ({ keys: [f.group, f.label], value: norm(value) })) : [];
    }
    return [{ keys: [f.label, f.group], value: norm(f.value), file: f.type === 'file' }];
  });
  const live = shown(now), before = shown(earlier);
  for (const a of answers) {
    const want = norm(a.answer);
    if (!want) continue;
    const asks = (l) => l.keys.some((k) => k && questionKey(k) === questionKey(a.question));
    // The page on screen wins; an earlier page counts only for questions this one doesn't ask.
    const named = live.some(asks) ? live.filter(asks) : before.filter(asks);
    // An upload is right once something is attached, whatever the draft said.
    if (named.some((l) => l.file && l.value)) continue;
    const found = (named.length ? named : [...live, ...before]).some((l) => l.value === want);
    if (!found) problems.push(`the form does not show the answer to "${a.question}"${named.length ? ' (the field says something else)' : ''}`);
  }
  return problems;
}

/** Consent boxes still unticked: only the user may tick them, so they never block a form. */
async function consentLeft(page) {
  const boxes = (await readForm(page)).filter((f) => f.type === 'checkbox' && !f.checked);
  const text = (f) => f.label || f.group || '';
  return [...new Set(boxes.map(text).filter((t) => CONSENT_FIELD.test(words(t))))].map((t) => t.replace(/\s+/g, ' ').trim().slice(0, 120));
}

/** check-ready: everything report(ready) checked, again, against the tab as it is now. */
async function checkReady({ page, jobDir, config, channel, finalButton }) {
  if (channel === 'email') {
    const problems = emailProblems(jobDir, config);
    return { ok: !problems.length, finalButton: null, problems };
  }
  const problems = await formProblems(page, jobDir, config);
  const labels = await buttonLabels(page);
  const found = finalButton ? labels.find((l) => norm(l) === norm(finalButton)) : labels.find(isFinalLabel);
  if (!found || !isFinalLabel(found)) problems.push('the final button is not on the page');
  if ((await confirmationKeys(page)).length) problems.push('the page looks like a confirmation: it may already be submitted');
  return { ok: !problems.length, finalButton: found ?? null, problems, consent: await consentLeft(page) };
}

module.exports = { emailProblems, draftProblems, formProblems, checkReady };
