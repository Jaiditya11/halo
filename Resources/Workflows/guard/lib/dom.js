'use strict';
// Functions that run inside the page. Each is serialised by Playwright, so each must be self-contained.

/** The element that would really receive a click in the middle of `el`, or null if something covers it. */
function hitTarget(el) {
  const up = (n) => n.assignedSlot || n.parentElement || (n.getRootNode && n.getRootNode().host) || null;
  const r = el.getClientRects()[0];
  if (!r || !r.width || !r.height) return null;
  const x = r.left + r.width / 2, y = r.top + r.height / 2;
  let hit = el.ownerDocument.elementFromPoint(x, y);
  while (hit && hit.shadowRoot) {
    const inner = hit.shadowRoot.elementFromPoint(x, y);
    if (!inner || inner === hit) break;
    hit = inner;
  }
  for (let n = hit; n; n = up(n)) {
    if (n === el || (n.tagName === 'LABEL' && n.control === el)) return hit;
  }
  // Text slotted into a web component's button reports the component itself.
  for (const child of hit?.childNodes ?? []) {
    if (child.nodeType !== 3 || !child.textContent.trim()) continue;
    for (let n = child.assignedSlot; n; n = up(n)) if (n === el) return el;
  }
  return null;
}

/** Real facts about an element and everything a click on it would activate. */
function inspect(start, ref) {
  const up = (n) => n.assignedSlot || n.parentElement || (n.getRootNode && n.getRootNode().host) || null;
  const clean = (s) => String(s || '').replace(/\s+/g, ' ').trim();
  const attr = (n, a) => clean(n.getAttribute(a));
  // textContent, which also reads hidden wording, minus code.
  const raw = (n) => (!n ? '' : n.nodeType === 3 ? n.nodeValue
    : ['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE'].includes(n.nodeName) ? '' : [...n.childNodes].map(raw).join(''));
  const byIds = (n, a) => clean(attr(n, a).split(' ').filter(Boolean).map((id) => {
    const root = n.getRootNode();
    return (root.getElementById ? root.getElementById(id) : n.ownerDocument.getElementById(id))?.textContent || '';
  }).join(' '));
  const type = (n) => (n.tagName === 'INPUT' || n.tagName === 'BUTTON' ? String(n.type).toLowerCase() : '');
  const isButtonInput = (n) => n.tagName === 'INPUT' && ['button', 'submit', 'reset', 'image'].includes(type(n));
  const toggle = (n) => (n.tagName === 'INPUT' && ['checkbox', 'radio'].includes(type(n)))
    || ['checkbox', 'radio', 'switch', 'menuitemcheckbox', 'menuitemradio'].includes(attr(n, 'role'));
  const isField = (n) => (n.tagName === 'INPUT' && !isButtonInput(n)) || ['TEXTAREA', 'SELECT'].includes(n.tagName)
    || n.isContentEditable || toggle(n);
  const strong = (n) => ['BUTTON', 'A', 'LABEL', 'SUMMARY', 'INPUT', 'SELECT', 'TEXTAREA'].includes(n.tagName)
    || ['button', 'link', 'checkbox', 'radio', 'switch', 'menuitem', 'option', 'tab', 'combobox'].includes(attr(n, 'role'));
  const interesting = (n) => {
    if (n === start || n === ref) return true;
    if (['HTML', 'BODY', 'FORM', 'MAIN', 'FIELDSET', 'DIALOG'].includes(n.tagName)) return false;
    return strong(n) || n.hasAttribute('onclick') || (n.hasAttribute('tabindex') && n.tabIndex >= 0)
      || n.ownerDocument.defaultView.getComputedStyle(n).cursor === 'pointer';
  };
  const labelText = (n) => [...(n.labels || [])].map((l) => clean(l.innerText || l.textContent));
  const groupText = (n) => {
    const out = [attr(n, 'aria-label'), byIds(n, 'aria-labelledby'), byIds(n, 'aria-describedby'), ...labelText(n)];
    const wrap = n.closest('label');
    if (wrap) out.push(clean(raw(wrap)));
    for (let p = up(n); p; p = up(p)) {
      if (p.tagName === 'FIELDSET') out.push(clean(raw(p.querySelector('legend'))));
      if (['group', 'radiogroup'].includes(attr(p, 'role'))) out.push(attr(p, 'aria-label'), byIds(p, 'aria-labelledby'));
    }
    // A box with its wording beside it and no label: read the nearest text around it.
    for (let p = up(n), i = 0; p && i < 3; p = up(p), i++) {
      const t = clean(p.innerText);
      if (t) { if (t.length <= 400) out.push(t); break; }
    }
    out.push(attr(n, 'title'));
    if (toggle(n)) out.push(clean(raw(n)), attr(n, 'name'), attr(n, 'id'));
    return out.filter(Boolean);
  };
  const names = (n) => {
    const out = [attr(n, 'aria-label'), byIds(n, 'aria-labelledby'), attr(n, 'title'), attr(n, 'alt')];
    if (isButtonInput(n)) out.push(clean(n.value));
    if (n.tagName === 'BUTTON') out.push(...labelText(n));
    const big = n !== start && n !== ref && !strong(n);
    for (const t of [clean(n.innerText), clean(raw(n))]) if (!big || t.length <= 120) out.push(t);
    for (const d of n.querySelectorAll('img[alt], [aria-label], [title], svg title, input[type=submit], input[type=image]')) {
      out.push(clean(d.getAttribute('aria-label')), clean(d.getAttribute('title')), clean(d.getAttribute('alt')),
        d.tagName.toLowerCase() === 'title' ? clean(d.textContent) : '');
    }
    if (n.shadowRoot) out.push(clean([...n.shadowRoot.children].filter((c) => c.tagName !== 'STYLE').map(raw).join(' ')));
    for (const p of ['::before', '::after']) {
      const c = n.ownerDocument.defaultView.getComputedStyle(n, p).content;
      if (c && c.startsWith('"')) out.push(clean(c.slice(1, -1)));
    }
    return out.filter(Boolean);
  };

  const nodes = [];
  const add = (n) => { if (n && !nodes.includes(n)) nodes.push(n); };
  for (const from of [start, ref]) {
    for (let n = from; n; n = up(n)) if (interesting(n)) add(n);
  }
  for (const n of [...nodes]) if (n.tagName === 'LABEL' && n.control) add(n.control);
  // A label around or for a field names a question, not an action.
  const namesAField = (n) => {
    const label = n.closest('label');
    return Boolean(label?.control && isField(label.control));
  };

  const facts = {
    actionNames: [], hints: [], consentTexts: [], links: [],
    submits: false, button: false, toggle: false, file: false, frame: false,
  };
  let inForm = false;
  for (let n = start; n; n = up(n)) if (n.tagName === 'FORM') inForm = true;
  for (const n of nodes) {
    if (['IFRAME', 'FRAME', 'OBJECT', 'EMBED'].includes(n.tagName)) facts.frame = true;
    if (n.tagName === 'INPUT' && type(n) === 'file') facts.file = true;
    if (toggle(n) || n.tagName === 'SELECT' || attr(n, 'role') === 'option') {
      facts.consentTexts.push(...groupText(n));
      if (toggle(n)) facts.toggle = true;
    }
    if (n.tagName === 'A' || n.tagName === 'AREA') {
      const raw = n.getAttribute('href') ?? n.getAttribute('xlink:href');
      if (raw !== null) facts.links.push({ raw: raw.replace(/[\u0000-\u0020]/g, ''), href: String(n.href?.baseVal ?? n.href) });
    }
    if (n.tagName === 'BUTTON' || isButtonInput(n) || attr(n, 'role') === 'button') facts.button = true;
    if (((n.tagName === 'BUTTON' && type(n) === 'submit') || (n.tagName === 'INPUT' && ['submit', 'image'].includes(type(n))))
      && (n.form || inForm)) facts.submits = true;
    if (/submit\s*\(/i.test(n.getAttribute('onclick') || '')) facts.submits = true;
    if (!isField(n) && !namesAField(n)) {
      facts.actionNames.push(...names(n));
      facts.hints.push(...['id', 'name', 'data-testid', 'data-qa', 'formaction'].map((a) => attr(n, a)).filter(Boolean));
    }
  }
  facts.actionNames = [...new Set(facts.actionNames)];
  // The one label a person would call this: what a screen reader is told, else what is on screen.
  const main = nodes.find((n) => n.tagName === 'BUTTON' || isButtonInput(n) || attr(n, 'role') === 'button') || start;
  facts.shown = isButtonInput(main) ? clean(main.value || main.alt) : clean(main.innerText);
  facts.spoken = byIds(main, 'aria-labelledby') || attr(main, 'aria-label');
  facts.label = facts.spoken || facts.shown || attr(main, 'alt') || attr(main, 'title') || facts.actionNames[0] || '';
  return facts;
}

/** A field's real attributes and labels, for fill, select and set_checked. */
function fieldFacts(el) {
  const clean = (s) => String(s || '').replace(/\s+/g, ' ').trim();
  const root = el.getRootNode();
  const labelled = clean(el.getAttribute('aria-labelledby')).split(' ').filter(Boolean)
    .map((id) => (root.getElementById ? root.getElementById(id) : null)?.textContent || '').join(' ');
  const legend = el.closest('fieldset')?.querySelector('legend')?.textContent;
  let near = '';
  const own = [...(el.labels || [])].map((l) => clean(l.innerText || l.textContent)).filter(Boolean);
  if (!own.length && !el.getAttribute('aria-label') && !labelled) {
    for (let p = el.parentElement, i = 0; p && i < 2 && !near; p = p.parentElement, i++) near = clean(p.innerText).slice(0, 200);
  }
  return {
    tag: el.tagName, type: String(el.type || el.getAttribute('type') || '').toLowerCase(),
    editable: el.isContentEditable, role: el.getAttribute('role') || '',
    name: el.getAttribute('name') || '', id: el.id || '', autocomplete: el.getAttribute('autocomplete') || '',
    placeholder: el.getAttribute('placeholder') || '',
    labels: [...own, clean(el.getAttribute('aria-label')), clean(labelled), clean(el.getAttribute('title')), clean(legend), near]
      .filter(Boolean),
  };
}

/** A label stands for its control. */
function controlOf(el) {
  return el.tagName === 'LABEL' && el.control ? el.control : el;
}

/** Visible text of a document including open shadow roots. */
function pageText() {
  const out = [];
  const walk = (root) => {
    for (const e of root.querySelectorAll('*')) {
      if (!e.shadowRoot) continue;
      for (const c of e.shadowRoot.children) if (c.tagName !== 'STYLE' && c.tagName !== 'SCRIPT') out.push(c.innerText || '');
      walk(e.shadowRoot);
    }
  };
  if (document.body) { out.push(document.body.innerText); walk(document); }
  return out.join('\n');
}

/** Every form control with its current value, through shadow roots. */
function readForm() {
  const clean = (s) => String(s || '').replace(/\s+/g, ' ').trim();
  const fields = [];
  const CONTROLS = 'input:not([type=hidden]), textarea, select, [role=combobox]';
  const isList = (el) => el.getAttribute('role') === 'combobox' || el.getAttribute('aria-haspopup') === 'listbox'
    || el.getAttribute('aria-autocomplete') === 'list';
  // Custom drop-downs print the choice beside an empty input: take the nearest text that belongs to this control alone.
  const shownChoice = (el) => {
    for (let box = el.parentElement, up = 0; box && up < 4; box = box.parentElement, up++) {
      if (box.querySelectorAll(CONTROLS).length > 1 || box.querySelector('label, legend, [role=listbox]')) return '';
      const text = clean(box.innerText);
      if (text) return text;
    }
    return '';
  };
  const walk = (root) => {
    for (const el of root.querySelectorAll('*')) {
      if (el.shadowRoot) walk(el.shadowRoot);
      const native = ['INPUT', 'TEXTAREA', 'SELECT'].includes(el.tagName);
      const editable = el.isContentEditable && !el.parentElement?.isContentEditable;
      const list = !native && !editable && isList(el) && !el.querySelector('input, textarea, select');
      if (!native && !editable && !list) continue;
      const type = list ? 'combobox' : editable && !native ? 'contenteditable' : String(el.type || '').toLowerCase();
      if (['hidden', 'submit', 'button', 'reset', 'image'].includes(type)) continue;
      const label = clean([...(el.labels || [])].map((l) => l.innerText).join(' ')) || clean(el.getAttribute('aria-label'))
        || clean((el.getAttribute('aria-labelledby') || '').split(/\s+/).filter(Boolean)
          .map((id) => el.getRootNode().getElementById?.(id)).filter((l) => l && l !== el).map((l) => l.innerText).join(' '))
        || clean(el.getAttribute('placeholder')) || clean(el.getAttribute('name')) || el.id;
      const group = clean(el.closest('fieldset')?.querySelector('legend')?.textContent
        || el.closest('[role=group], [role=radiogroup]')?.getAttribute('aria-label'));
      const f = { label, type, required: el.required || el.getAttribute('aria-required') === 'true' };
      if (group) f.group = group;
      if (type === 'checkbox' || type === 'radio') f.checked = el.checked;
      else if (type === 'password') f.value = el.value ? '(filled)' : '';
      else if (type === 'file') f.value = [...el.files].map((x) => x.name).join(', ');
      else if (el.tagName === 'SELECT') f.value = [...el.selectedOptions].map((o) => clean(o.label)).join(', ');
      else if (list) f.value = clean(el.innerText);
      else f.value = native ? el.value || (isList(el) ? shownChoice(el) : '') : el.innerText;
      if (el.maxLength > 0) f.maxLength = el.maxLength;
      fields.push(f);
    }
  };
  walk(document);
  return fields;
}

/** Labels of every visible, enabled button, through shadow roots. */
function buttonLabels() {
  const clean = (s) => String(s || '').replace(/\s+/g, ' ').trim();
  const out = [];
  const walk = (root) => {
    for (const el of root.querySelectorAll('*')) {
      if (el.shadowRoot) walk(el.shadowRoot);
      if (!el.matches('button, input[type=submit], input[type=image], input[type=button], [role=button]')) continue;
      if (el.disabled || !el.getClientRects().length || getComputedStyle(el).visibility === 'hidden') continue;
      out.push(...[el.getAttribute('aria-label'), el.tagName === 'INPUT' ? el.value || el.alt : el.innerText, el.getAttribute('title')]
        .map(clean).filter(Boolean));
    }
  };
  walk(document);
  return out;
}

module.exports = { hitTarget, inspect, fieldFacts, controlOf, pageText, readForm, buttonLabels };
