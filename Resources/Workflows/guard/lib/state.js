'use strict';
// Files the guard reads and writes. Guard-written state lives in <jobdir>/.halo/.
const fs = require('fs');
const path = require('path');

const SUBMITTED = 'possible submission detected';

function readJSON(file, fallback) {
  let text;
  try { text = fs.readFileSync(file, 'utf8'); } catch (e) {
    if (e.code === 'ENOENT' && fallback !== undefined) return fallback;
    throw new Error(`cannot read ${path.basename(file)}: ${e.code}`);
  }
  try { return JSON.parse(text); } catch { throw new Error(`${path.basename(file)} is not valid JSON`); }
}

function writeFile(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, data);
  fs.renameSync(tmp, file);
}

const statePath = (jobDir, name) => path.join(jobDir, '.halo', name);
const readState = (jobDir, name) => readJSON(statePath(jobDir, name), null);
const writeState = (jobDir, name, value) => writeFile(statePath(jobDir, name), JSON.stringify(value, null, 2));

// A marker of its own: the runner deletes outcome.json between steps, and this must outlive that.
const submissionSeen = (jobDir) => fs.existsSync(statePath(jobDir, 'submitted.json'));
function recordSubmission(jobDir, role, url) {
  writeState(jobDir, 'submitted.json', { url });
  writeState(jobDir, 'outcome.json', { status: 'needs-user', reason: SUBMITTED, role, url });
}

module.exports = { SUBMITTED, readJSON, writeFile, statePath, readState, writeState, submissionSeen, recordSubmission };
