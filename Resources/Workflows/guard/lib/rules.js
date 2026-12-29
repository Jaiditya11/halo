'use strict';
// Pure rules: button labels, URLs, secret fields, consent and confirmation text.

/** Text as a person reads it: no zero-width characters, single spaces, lower case. */
const norm = (s) => String(s ?? '').normalize('NFKC').replace(/[\u00ad\u200b-\u200f\u2060\ufeff]/g, '')
  .replace(/\s+/g, ' ').trim().toLowerCase();

/** "dateOfBirth", "date_of_birth" -> "date of birth". */
const words = (s) => norm(String(s ?? '').replace(/([a-z0-9])([A-Z])/g, '$1 $2')).replace(/[_\-.[\]]+/g, ' ');

const FINAL = /\b(submit\w*|apply|applying|send|sending|finish|finali[sz]e|confirm|complete (my |your |the )?application|post (my |your )?application|place (my |your |the )?order|pay|purchase|buy|checkout|publish|sign ?up|register|create (an |a |my |your )?account|withdraw|envoyer|enviar|postuler|soumettre|absenden|senden|bewerben|invia)\b/;
const isFinalLabel = (s) => FINAL.test(norm(s)) || FINAL.test(words(s));

const SAFE = /^(next|next step|continue|save( (and|&))? (continue|next)|save|add|add another( \w+){0,2}|add more|back|previous|go back|cancel|edit|remove|search|browse|choose file|upload( \w+){0,2}|attach( \w+){0,2}|continue to( \w+){1,3}|next: .{1,40})$/;
/** Form-submitting buttons that may be clicked without asking. */
const isSafeSubmitLabel = (s) => SAFE.test(norm(s).replace(/^[^a-z0-9]+|[^a-z0-9)]+$/g, ''));

/** Wording that ticks a box on the user's behalf. */
const CONSENT_FIELD = /\b(agree\w*|consent\w*|terms|privacy|certif\w*|acknowledg\w*|attest\w*|i accept|i authori[sz]e)\b/;
const CONSENT_BUTTON = /\b(agree|consent|accept|certify|acknowledge|attest)\b|\bi authori[sz]e\b/;

const SECRET = /\b(password|passwd|passcode|pwd|otp|one ?time|verification code|security code|authentication code|2fa|mfa|captcha|recaptcha|hcaptcha|turnstile|date of birth|birth ?date|birth ?day|birth|dob|ssn|social security|social insurance|national (id|identity|insurance)|government id|govt id|aadhaar|aadhar|pan|passport|driver'?s? licen[cs]e|driving licen[cs]e|tax ?(id|number|payer)|voter id|iban|bank\w*|account (number|no)|routing|ifsc|swift (code|bic)|sort code|credit card|debit card|card number|cvv|cvc|atm pin)\b/;

/** Why a field must never be typed into, or null. `f` is the field's real attributes and labels. */
function secretField(f) {
  if (f.type === 'password') return 'password field';
  const auto = norm(f.autocomplete);
  if (/(one-time-code|current-password|new-password|bday|cc-)/.test(auto)) return `autocomplete="${auto}"`;
  for (const s of [f.name, f.id, f.placeholder, ...(f.labels || [])]) {
    const m = words(s).match(SECRET) || norm(s).match(SECRET);
    if (m) return `"${m[0]}"`;
  }
  return null;
}

const BLOCKED_HOSTS = {
  mail: ['mail.google.com', 'gmail.com', 'googlemail.com', 'inbox.google.com', 'outlook.com', 'outlook.live.com',
    'outlook.office.com', 'outlook.office365.com', 'hotmail.com', 'live.com', 'mail.yahoo.com', 'proton.me',
    'protonmail.com', 'fastmail.com', 'mail.zoho.com', 'mail.zoho.in', 'hey.com', 'superhuman.com', 'aol.com'],
  linkedin: ['linkedin.com', 'lnkd.in'],
  'email finder': ['hunter.io', 'apollo.io', 'rocketreach.co', 'contactout.com', 'lusha.com', 'snov.io',
    'zoominfo.com', 'clearbit.com', 'signalhire.com', 'anymailfinder.com', 'findthatlead.com', 'voilanorbert.com',
    'skrapp.io', 'getprospect.com', 'leadiq.com', 'seamless.ai', 'kaspr.io', 'prospeo.io', 'icypeas.com',
    'findymail.com', 'swordfish.ai', 'uplead.com', 'peopledatalabs.com', 'emailfinder.io', 'adapt.io',
    'spokeo.com', 'whitepages.com', 'truepeoplesearch.com', 'beenverified.com'],
};

const PRIVATE = /^(localhost|.*\.localhost|.*\.local|0\..*|127\..*|10\..*|192\.168\..*|169\.254\..*|172\.(1[6-9]|2\d|3[01])\..*|\[.*\])$/;

/** Why an agent may not open this URL, or null. */
function blockedURL(url) {
  let u;
  try { u = new URL(url); } catch { return 'not a valid URL'; }
  if (u.protocol !== 'http:' && u.protocol !== 'https:') return `${u.protocol} URLs are not allowed`;
  if (u.username || u.password) return 'URLs with credentials are not allowed';
  const host = u.hostname.toLowerCase().replace(/\.+$/, '');
  if (PRIVATE.test(host)) return 'local and private addresses are not allowed';
  if (/^(web)?mail\./.test(host)) return `${host} is a mail site`;
  for (const [kind, list] of Object.entries(BLOCKED_HOSTS)) {
    if (list.some((d) => host === d || host.endsWith('.' + d))) return `${host} is blocked (${kind})`;
  }
  return null;
}

const CONFIRMATIONS = [
  /thank(s| you) for (applying|your application|submitting)/,
  /(?<!\b(after|once|when|if|until) )your (job )?application (has been|was|is) (successfully )?(received|submitted|sent)/,
  /(?<!\b(after|once|when|if|until) your )application (successfully )?(submitted|sent)\b/,
  /application (submitted|received|sent) successfully/,
  /we('ve| have) received your (application|submission)/,
  /you('ve| have) (successfully )?applied\b/,
  /successfully (applied|submitted)/,
  /your (message|form|response|submission) has been (sent|submitted|recorded|received)/,
];

/** Indexes of the confirmation patterns found in a page's text. */
function confirmations(text) {
  const t = norm(text).replace(/’/g, "'");
  return CONFIRMATIONS.flatMap((re, i) => (re.test(t) ? [i] : []));
}

module.exports = {
  norm, words, isFinalLabel, isSafeSubmitLabel, CONSENT_FIELD, CONSENT_BUTTON, secretField, blockedURL, confirmations,
};
