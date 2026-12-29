'use strict';
// MCP over stdio: newline-delimited JSON-RPC, one tool call at a time.
const readline = require('readline');
const { TOOLS, STATUSES } = require('./session');

const s = { type: 'string' };
const list = { type: 'array', items: { type: 'string' } };
const schema = (description, properties = {}, required = Object.keys(properties)) =>
  ({ description, inputSchema: { type: 'object', properties, required, additionalProperties: false } });

const SPECS = {
  open_page: schema('Open an http or https address in your tab.', { url: s }),
  read_page: schema('Read your tab as an accessibility tree. Elements have refs like e12.'),
  screenshot: schema('See your tab as an image.'),
  fill: schema('Type an answer into a text field. Only text from answers.json or the standard answers, word for word.', { ref: s, text: s }),
  select: schema('Choose an option in a drop-down list.', { ref: s, option: s }),
  set_checked: schema('Tick or untick a checkbox or radio button. Consent boxes are refused.', { ref: s, checked: { type: 'boolean' } }),
  upload_resume: schema('Put the resume into a file field.', { ref: s }),
  click: schema('Click an element. Final and consent buttons are refused.', { ref: s }),
  click_with_approval: schema('Ask the user to allow one click on a button that submits an intermediate step. label must be the button\'s real label.', { ref: s, label: s }),
  read_form: schema('List every form field with its current value.'),
  verdict: schema('Record your verdict.', {
    verdict: { type: 'string', enum: ['PASS', 'FIX', 'NEEDS_USER', 'REJECT'] },
    checklist: {},
    fixes: { type: 'array', items: { type: 'object', properties: { target: { type: 'string', enum: ['answer', 'form'] }, text: s }, required: ['target', 'text'] } },
    question: s, reason: s,
  }, ['verdict', 'checklist']),
  add_job: schema('Add a job posting you have opened and checked.', {
    company: s, role: s, url: s, location: s, pay: s, postedOn: { type: 'string', description: 'YYYY-MM-DD' }, fitNote: s,
    channel: { type: 'string', enum: ['form', 'email'] }, recipient: s, recipientSourceUrl: s,
  }, ['company', 'role', 'url', 'postedOn', 'fitNote', 'channel']),
  mark_stale: schema('Mark a known posting as closed or too old.', { url: s, reason: s }),
};

/** report's arguments depend on who is reporting. */
function reportSpec(role) {
  const extra = {
    checker: { postedOn: { type: 'string', description: 'YYYY-MM-DD' }, company: s, role_title: s },
    writer: {},
    filler: { finalButtonRef: { type: 'string', description: 'required with ready on a form' }, questions: list },
  }[role];
  return schema('Finish your step.', { status: { type: 'string', enum: STATUSES[role] }, ...extra, reason: s, issues: list }, ['status']);
}

function serve(session, input = process.stdin, output = process.stdout) {
  const tools = TOOLS[session.role].map((name) => ({ name, ...(name === 'report' ? reportSpec(session.role) : SPECS[name]) }));
  const send = (id, body) => output.write(`${JSON.stringify({ jsonrpc: '2.0', id, ...body })}\n`);
  async function handle(line) {
    let message;
    try { message = JSON.parse(line); } catch { return; }
    const { id, method, params } = message;
    if (id === undefined) return;
    if (method === 'initialize') {
      send(id, { result: { protocolVersion: params?.protocolVersion ?? '2025-06-18', capabilities: { tools: {} }, serverInfo: { name: 'halo', version: '1.0.0' } } });
    } else if (method === 'tools/list') {
      send(id, { result: { tools } });
    } else if (method === 'ping') {
      send(id, { result: {} });
    } else if (method === 'tools/call') {
      try {
        const out = await session.call(params?.name, params?.arguments ?? {});
        send(id, { result: typeof out === 'string' ? { content: [{ type: 'text', text: out }] } : out });
      } catch (e) {
        // Anything unexpected is a refusal too: the action did not get through the checks.
        const text = String(e.message ?? e).split('\nCall log:')[0].slice(0, 2000);
        send(id, { result: { isError: true, content: [{ type: 'text', text: text.startsWith('Refused') ? text : `Refused: ${text}` }] } });
      }
    } else {
      send(id, { error: { code: -32601, message: 'method not found' } });
    }
  }
  let queue = Promise.resolve();
  return new Promise((done) => {
    const lines = readline.createInterface({ input, crlfDelay: Infinity });
    lines.on('line', (line) => { queue = queue.then(() => handle(line)).catch((e) => process.stderr.write(`${e.stack}\n`)); });
    lines.on('close', () => queue.then(done));
  });
}

module.exports = { serve };
