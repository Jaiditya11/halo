'use strict';
// Reading a whole tab, frames included.
const dom = require('./dom');
const { blockedURL, confirmations } = require('./rules');

const frames = (page) => page.frames().filter((f) => !f.isDetached() && !(f.url().startsWith('http') && blockedURL(f.url())));

async function eachFrame(page, fn) {
  const out = [];
  for (const frame of frames(page)) {
    try { out.push(await frame.evaluate(fn)); } catch (e) { if (!frame.isDetached()) throw e; }
  }
  return out;
}

const readForm = async (page) => (await eachFrame(page, dom.readForm)).flat();
const buttonLabels = async (page) => (await eachFrame(page, dom.buttonLabels)).flat();

/** Confirmation wording on the page now, keyed by address so a new page counts as new. */
async function confirmationKeys(page) {
  const text = (await eachFrame(page, dom.pageText)).join('\n');
  const url = page.url().split('#')[0];
  const keys = confirmations(text).map((i) => `${url}|${i}`);
  if (/\/(confirmation|thank[-_]?you|thanks|application[-_](submitted|received|success)|submitted)(\/|\?|$)/i.test(url)) keys.push(`${url}|url`);
  return keys;
}

/** The tab as the agent sees it. Refs in this text are what fill and click take. */
async function snapshot(page) {
  const text = await page.ariaSnapshot({ mode: 'ai' });
  const body = text.length > 60000 ? `${text.slice(0, 60000)}\n(truncated)` : text;
  return `URL: ${page.url()}\nTitle: ${await page.title()}\n${body}`;
}

module.exports = { readForm, buttonLabels, confirmationKeys, snapshot };
