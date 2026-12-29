'use strict';
// The one tab a job owns in Halo's Chrome. Tabs are never closed here.
const { chromium } = require('playwright-core');
const { readState, writeState } = require('./state');

async function connect(cdp) {
  if (!cdp) throw new Error('HALO_CDP is not set');
  if (!['127.0.0.1', 'localhost'].includes(new URL(cdp).hostname)) throw new Error('HALO_CDP must be on this machine');
  return chromium.connectOverCDP(cdp);
}

async function targetId(page) {
  const session = await page.context().newCDPSession(page);
  try { return (await session.send('Target.getTargetInfo')).targetInfo.targetId; } finally { await session.detach().catch(() => {}); }
}

/** The page recorded in tab.json, if it is still open. */
async function findTab(context, jobDir) {
  const saved = readState(jobDir, 'tab.json');
  if (!saved) return null;
  for (const page of context.pages()) {
    if (await targetId(page).catch(() => null) === saved.targetId) return page;
  }
  return null;
}

async function saveTab(page, jobDir) {
  writeState(jobDir, 'tab.json', { targetId: await targetId(page), url: page.url(), title: await page.title().catch(() => '') });
}

module.exports = { connect, findTab, saveTab };
