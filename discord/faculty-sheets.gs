// Makes each university's "Professors to contact" sheet. This is a Google Apps Script: it is not run from this
// repo. Paste it into a project at script.google.com and deploy it as a web app (discord/README.md, "Professor
// lists"). It runs as whoever deployed it, so the folders and sheets belong to that Google account.
//
// The Discord bot calls it when it makes a campus channel (supabase/functions/discord/index.ts, facultySheet),
// and discord/faculty-sheets.mjs calls it for the channels that were already there. Each call makes a folder
// named after the university inside the folder FOLDER_ID, copies the template sheet into it, and answers with
// the sheet's link. Asking again for the same university answers with the sheet it already has.
//
// Script properties (Project Settings > Script properties). None of them belong in this repo.
//   KEY          a long random string; the bot sends the same one (Supabase secret FACULTY_SHEETS_KEY)
//   FOLDER_ID    the Drive folder that holds one folder per university (the id in its address)
//   TEMPLATE_ID  the template spreadsheet that each university's sheet is a copy of
//   SHARE        optional. "edit": anyone with a sheet's link can edit it. "view": anyone with the link can
//                read it. Left out: a new sheet is open only to the people the main folder is shared with.
//
// One university's list is private from the others only because each has its own file and its link is posted
// only in that campus channel. The master list (refreshMaster) sits in the main folder and is open to whoever
// that folder is shared with; this script never shares it further.

const MASTER_NAME = 'All campuses: professors contacted';
const HEAD = ['University', 'Professor', 'Department', 'Contacted by', 'Status', 'Notes', 'Sheet'];

function props_() {
  const all = PropertiesService.getScriptProperties().getProperties();
  ['KEY', 'FOLDER_ID', 'TEMPLATE_ID'].forEach(function (name) {
    if (!all[name]) throw new Error('Script property ' + name + ' is not set.');
  });
  return all;
}

const json_ = (value) => ContentService.createTextOutput(JSON.stringify(value)).setMimeType(ContentService.MimeType.JSON);

/** The bot's call: {"key": "...", "uni": "Example University"}. Answers {"url", "folder", "made"} or {"error"}. */
function doPost(event) {
  try {
    const body = JSON.parse((event && event.postData && event.postData.contents) || '{}');
    const props = props_();
    if (typeof body.key !== 'string' || body.key !== props.KEY) return json_({ error: 'key' });
    return json_(campusSheet_(props, body.uni));
  } catch (error) {
    return json_({ error: String((error && error.message) || error).slice(0, 300) });
  }
}

/** Drive folder names: one line, no slashes, not too long. */
function folderName_(uni) {
  return String(uni || '').replace(/[\\/\u0000-\u001f]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 120);
}

function campusSheet_(props, uni) {
  const name = folderName_(uni);
  if (!name) return { error: 'uni' };
  // One at a time, so two people arriving together do not get two folders.
  const lock = LockService.getScriptLock();
  lock.waitLock(25000);
  try {
    const root = DriveApp.getFolderById(props.FOLDER_ID);
    const folders = root.getFoldersByName(name);
    const folder = folders.hasNext() ? folders.next() : root.createFolder(name);
    const sheets = folder.getFilesByType(MimeType.GOOGLE_SHEETS);
    if (sheets.hasNext()) return { url: sheets.next().getUrl(), folder: folder.getUrl(), made: false };

    const file = DriveApp.getFileById(props.TEMPLATE_ID).makeCopy('Professors to contact: ' + name, folder);
    if (props.SHARE === 'edit') file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.EDIT);
    else if (props.SHARE === 'view') file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
    return { url: file.getUrl(), folder: folder.getUrl(), made: true };
  } finally {
    lock.releaseLock();
  }
}

/** Run once from the editor after setting the properties: asks for Google's permission and says what it found. */
function check() {
  const props = props_();
  Logger.log('Folder: ' + DriveApp.getFolderById(props.FOLDER_ID).getName());
  Logger.log('Template: ' + DriveApp.getFileById(props.TEMPLATE_ID).getName());
  Logger.log('New sheets are shared: ' + (props.SHARE === 'edit' ? 'anyone with the link can edit' : props.SHARE === 'view' ? 'anyone with the link can read' : 'not beyond the folder'));
}

/**
 * Every university's rows on one sheet, for the organizers. Rewrites the master spreadsheet in the main folder
 * (made the first time). Run it by hand, or run hourly() once to have it run every hour.
 */
function refreshMaster() {
  const props = props_();
  const root = DriveApp.getFolderById(props.FOLDER_ID);
  const rows = [];
  const folders = root.getFolders();
  while (folders.hasNext()) {
    const folder = folders.next();
    const files = folder.getFilesByType(MimeType.GOOGLE_SHEETS);
    if (!files.hasNext()) continue;
    const file = files.next();
    const sheet = SpreadsheetApp.openById(file.getId()).getSheets()[0];
    const last = sheet.getLastRow();
    if (last < 2) continue;
    sheet.getRange(2, 1, last - 1, 5).getValues().forEach(function (row) {
      if (row.join('').trim()) rows.push([folder.getName()].concat(row, [file.getUrl()]));
    });
  }
  rows.sort(function (a, b) { return a[0].localeCompare(b[0]); });

  const found = root.getFilesByName(MASTER_NAME);
  let master;
  if (found.hasNext()) master = SpreadsheetApp.openById(found.next().getId());
  else {
    master = SpreadsheetApp.create(MASTER_NAME);
    DriveApp.getFileById(master.getId()).moveTo(root);
  }
  const page = master.getSheets()[0];
  page.clearContents();
  page.getRange(1, 1, 1, HEAD.length).setValues([HEAD]).setFontWeight('bold');
  page.setFrozenRows(1);
  if (rows.length) page.getRange(2, 1, rows.length, HEAD.length).setValues(rows);
}

/** Run once to refresh the master list every hour. */
function hourly() {
  ScriptApp.getProjectTriggers().forEach(function (trigger) {
    if (trigger.getHandlerFunction() === 'refreshMaster') ScriptApp.deleteTrigger(trigger);
  });
  ScriptApp.newTrigger('refreshMaster').timeBased().everyHours(1).create();
}
