'use strict';
// The user's own resume, exactly as they imported it. Nothing here changes it.
const fs = require('fs');
const path = require('path');

const TYPES = {
  '.pdf': 'application/pdf',
  '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.doc': 'application/msword',
  '.rtf': 'application/rtf',
  '.txt': 'text/plain',
};

/** Halo keeps one file in <workspace>/resume/file, under its original name. */
function resumeUpload(workspace) {
  const folder = path.join(workspace, 'resume', 'file');
  const name = fs.existsSync(folder) && fs.readdirSync(folder).find((f) => !f.startsWith('.'));
  if (!name) throw new Error('there is no resume yet; the user must import it in Profile');
  return {
    name,
    mimeType: TYPES[path.extname(name).toLowerCase()] ?? 'application/octet-stream',
    buffer: fs.readFileSync(path.join(folder, name)),
  };
}

module.exports = { resumeUpload };
