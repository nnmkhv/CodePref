/** Google Apps Script — server side (real-time saving + resume) **/

function doGet() {
  return HtmlService
    .createHtmlOutputFromFile('index')
    .setTitle('Code Preference Survey')
    .setXFrameOptionsMode(HtmlService.XFrameOptionsMode.ALLOWALL);
}

/** Ensure "Responses" sheet exists; return it. */
function getOrCreateResponsesSheet_() {
  const ss = SpreadsheetApp.getActive();
  let sh = ss.getSheetByName('Responses');
  if (!sh) sh = ss.insertSheet('Responses');

  // Ensure header contains required columns (append missing ones without deleting data).
  const required = [
    'Timestamp','AnnotatorID','Email','TotalQuestions',
    'QuestionIndex','Selected','Problem'
  ];
  const lastCol = Math.max(1, sh.getLastColumn());
  const header = sh.getRange(1,1,1,lastCol).getValues()[0].map(v => String(v || ''));
  const existing = new Set(header.filter(h => h));

  // If sheet is empty, just write header.
  if (sh.getLastRow() === 0 || header.every(h => h === '')) {
    sh.getRange(1,1,1,required.length).setValues([required]);
    return sh;
  }

  // Append any missing columns to the right.
  const missing = required.filter(h => !existing.has(h));
  if (missing.length) {
    const start = lastCol + 1;
    sh.getRange(1, start, 1, missing.length).setValues([missing]);
  }
  return sh;
}

/** Validate annotator ID like "annotator_25" (1–30) */
function validateAnnotatorId_(idRaw) {
  const id = String(idRaw || '').trim();
  const m = id.match(/^annotator_(\d{1,2}|30)$/i);
  if (!m) throw new Error('Please enter a valid Annotator ID like "annotator_25".');
  return 'annotator_' + m[1]; // normalized
}

/** Get the sheet for the annotator, throw if missing */
function getAnnotatorSheet_(annotatorId) {
  const ss = SpreadsheetApp.getActive();
  const sh = ss.getSheetByName(annotatorId);
  if (!sh) throw new Error(`Sheet "${annotatorId}" not found.`);
  return sh;
}

/** Load all questions for the annotator (Problem, Code_A, Code_B) */
function getQuestions(annotatorIdRaw) {
  const annotatorId = validateAnnotatorId_(annotatorIdRaw);
  const sh = getAnnotatorSheet_(annotatorId);

  const values = sh.getDataRange().getValues();
  if (values.length < 2) {
    return { annotatorId, total: 0, questions: [] };
  }

  // Map header → index, independent of column order
  const header = values[0].map(h => String(h).trim());
  const idx = Object.fromEntries(header.map((h, i) => [h, i]));
  function get(row, name) {
    const i = idx[name];
    return i == null ? '' : (row[i] == null ? '' : String(row[i]));
  }

  const dataRows = values.slice(1).map((row, i) => {
    const problem = get(row, 'Problem');
    const codeA = get(row, 'Code_A');
    const codeB = get(row, 'Code_B');
    return { problem, codeA, codeB, rowNumber: i + 2 };
  }).filter(r => r.problem || r.codeA || r.codeB);

  return { annotatorId, total: dataRows.length, questions: dataRows };
}

/**
 * Return saved answers for (annotatorId, email). Used to resume.
 * total is used to compute the next unanswered index.
 */
function getSavedProgress(annotatorIdRaw, emailRaw, total) {
  const annotatorId = validateAnnotatorId_(annotatorIdRaw);
  const email = String(emailRaw || '').trim();
  const sh = getOrCreateResponsesSheet_();

  const lastRow = sh.getLastRow();
  if (lastRow < 2) return { answers: [], nextIndex: 1 };

  // Build header map
  const lastCol = sh.getLastColumn();
  const all = sh.getRange(1,1,lastRow,lastCol).getValues();
  const header = all[0].map(v => String(v || ''));
  const col = Object.fromEntries(header.map((h,i)=>[h,i]));

  const A = col['AnnotatorID'], E = col['Email'], Q = col['QuestionIndex'], S = col['Selected'];
  if ([A,E,Q,S].some(i => i == null)) return { answers: [], nextIndex: 1 };

  const map = new Map(); // qIndex -> selected
  for (let r = 1; r < all.length; r++) {
    const row = all[r];
    if (String(row[A]) === annotatorId && String(row[E] || '') === email) {
      const qi = Number(row[Q]);
      const sel = String(row[S] || '');
      if (qi >= 1 && (sel === 'A' || sel === 'B')) {
        map.set(qi, sel);
      }
    }
  }

  // Compute next unanswered
  let next = 1;
  for (; next <= Number(total || 0); next++) {
    if (!map.has(next)) break;
  }
  return {
    answers: Array.from(map.entries()).map(([qIndex, selected]) => ({ qIndex, selected })),
    nextIndex: Math.max(1, next)
  };
}

/** Upsert a single response row (called on every "Next"). */
function submitPartial(annotatorIdRaw, emailRaw, qIndex, selected, problem, totalQuestions) {
  const annotatorId = validateAnnotatorId_(annotatorIdRaw);
  const email = String(emailRaw || '').trim();
  const q = Number(qIndex);
  const sel = String(selected || '').toUpperCase();
  if (!(sel === 'A' || sel === 'B')) throw new Error('Selected must be "A" or "B".');

  const sh = getOrCreateResponsesSheet_();
  const lock = LockService.getDocumentLock();
  lock.waitLock(30000);

  try {
    const lastRow = sh.getLastRow();
    const lastCol = sh.getLastColumn();
    const all = sh.getRange(1,1,lastRow,lastCol).getValues();
    const header = all[0].map(v => String(v || ''));
    const col = Object.fromEntries(header.map((h,i)=>[h,i]));

    // Ensure all required columns exist
    const need = ['Timestamp','AnnotatorID','Email','TotalQuestions','QuestionIndex','Selected','Problem'];
    need.forEach(name => {
      if (col[name] == null) {
        const newCol = sh.getLastColumn() + 1;
        sh.getRange(1, newCol).setValue(name);
        col[name] = newCol - 1; // 0-based index in our "all" array
      }
    });

    // Try to find an existing row for (AnnotatorID, Email, QuestionIndex)
    let foundRowIndex = -1; // 1-based in sheet
    for (let r = 1; r < all.length; r++) {
      const row = all[r];
      if (String(row[col['AnnotatorID']]) === annotatorId &&
          String(row[col['Email']] || '') === email &&
          Number(row[col['QuestionIndex']]) === q) {
        foundRowIndex = r + 1; // convert to sheet row
        break;
      }
    }

    const payload = [
      new Date(),
      annotatorId,
      email,
      Number(totalQuestions || ''),
      q,
      sel,
      String(problem || '')
    ];

    if (foundRowIndex > 0) {
      // Update the existing row
      const rowArr = new Array(Math.max(sh.getLastColumn(), 7)).fill('');
      // place values by header names
      const names = ['Timestamp','AnnotatorID','Email','TotalQuestions','QuestionIndex','Selected','Problem'];
      names.forEach((n, i) => {
        const c = col[n] + 1; // sheet column
        sh.getRange(foundRowIndex, c).setValue(payload[i]);
      });
      return { updated: true, row: foundRowIndex };
    } else {
      // Append new row
      sh.appendRow(payload);
      return { inserted: true, row: sh.getLastRow() };
    }
  } finally {
    lock.releaseLock();
  }
}

/**
 * Optional final submit (kept for compatibility). We "upsert" all answers,
 * so final submit is mostly a no-op marker.
 */
function submitResponses(annotatorIdRaw, answers, emailOptional) {
  const annotatorId = validateAnnotatorId_(annotatorIdRaw);
  const email = String(emailOptional || '').trim();
  if (!Array.isArray(answers) || !answers.length) return { ok: true, saved: 0 };

  const sh = getOrCreateResponsesSheet_();
  const lock = LockService.getDocumentLock();
  lock.waitLock(30000);
  let saved = 0;

  try {
    const lastRow = sh.getLastRow();
    const lastCol = sh.getLastColumn();
    const all = sh.getRange(1,1,lastRow,lastCol).getValues();
    const header = all[0].map(v => String(v || ''));
    const col = Object.fromEntries(header.map((h,i)=>[h,i]));
    const now = new Date();

    // Ensure columns exist
    const need = ['Timestamp','AnnotatorID','Email','TotalQuestions','QuestionIndex','Selected','Problem'];
    need.forEach(name => {
      if (col[name] == null) {
        const newCol = sh.getLastColumn() + 1;
        sh.getRange(1, newCol).setValue(name);
        col[name] = newCol - 1;
      }
    });

    // Build an index of existing rows for faster lookup (key = A|E|Q)
    const existing = new Map();
    for (let r = 1; r < all.length; r++) {
      const row = all[r];
      const key = [
        String(row[col['AnnotatorID']]),
        String(row[col['Email']] || ''),
        Number(row[col['QuestionIndex']])
      ].join('|');
      existing.set(key, r + 1); // sheet row
    }

    answers.forEach(a => {
      const q = Number(a.qIndex);
      const sel = String(a.selected || '').toUpperCase();
      if (!(sel === 'A' || sel === 'B')) return;
      const key = [annotatorId, email, q].join('|');
      const rowValues = [
        now, annotatorId, email,
        Number(answers.length),
        q, sel,
        String(a.problem || '')
      ];

      const rowNum = existing.get(key);
      if (rowNum) {
        const names = ['Timestamp','AnnotatorID','Email','TotalQuestions','QuestionIndex','Selected','Problem'];
        names.forEach((n, i) => {
          const c = col[n] + 1;
          sh.getRange(rowNum, c).setValue(rowValues[i]);
        });
      } else {
        sh.appendRow(rowValues);
      }
      saved++;
    });

    return { ok: true, saved };
  } finally {
    lock.releaseLock();
  }
}
