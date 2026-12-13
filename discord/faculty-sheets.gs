// Makes each university's organizing sheet (the faculty outreach list). This is a Google Apps Script: it is not run from this
// repo. Paste it into a project at script.google.com and deploy it as a web app (discord/README.md, "Professor
// lists"). It runs as whoever deployed it, so the folders and sheets belong to that Google account.
//
// The Discord bot calls it when it makes a campus channel (supabase/functions/discord/index.ts, facultySheet),
// and discord/faculty-sheets.mjs calls it for the channels that were already there. Each call makes a folder
// named "[Our Futures First] <university>" inside the folder FOLDER_ID, copies the template sheet into it, and answers with
// the sheet's link. Asking again for the same university answers with the sheet it already has.
//
// Script properties (Project Settings > Script properties). None of them belong in this repo. Fill in SETTINGS
// below in the pasted copy and run setup() once: it saves them, makes up KEY, and asks for Google's permission.
//   KEY          a long random string; the bot sends the same one (Supabase secret FACULTY_SHEETS_KEY)
//   FOLDER_ID    the Drive folder that holds one folder per university (the id in its address)
//   TEMPLATE_ID  the template spreadsheet that each university's sheet is a copy of (the one in the Drive
//                folder's _Templates folder). A copy is named like the template, with the university's name
//                in place of the word "Template".
//   SHARE        optional. "comment": anyone with a sheet's link can comment on it. "edit": can edit it. "view": anyone with the link can
//                read it. Left out: a new sheet is open only to the people the main folder is shared with.
//
// One university's list is private from the others only because each has its own file and its link is posted
// only in that campus channel. The master list (refreshMaster) sits in the main folder and is open to whoever
// that folder is shared with; this script never shares it further.

// Only in the copy pasted into Apps Script; left empty here.
const SETTINGS = { FOLDER_ID: '', TEMPLATE_ID: '', SHARE: 'comment' };

const PREFIX = '[Our Futures First] '; // every university's folder is named this and then the university
const MASTER_NAME = 'All campuses: faculty outreach';

function props_() {
  const all = PropertiesService.getScriptProperties().getProperties();
  ['KEY', 'FOLDER_ID', 'TEMPLATE_ID'].forEach(function (name) {
    if (!all[name]) throw new Error('Script property ' + name + ' is not set.');
  });
  return all;
}

const json_ = (value) => ContentService.createTextOutput(JSON.stringify(value)).setMimeType(ContentService.MimeType.JSON);

/**
 * The bot's calls. {"key", "uni"}: make or find that university's sheet. {"key", "uni", "email"}: let that address
 * edit the university's folder (someone pressed "Get edit access" and agreed); answers {"shared"}.
 * The first answers {"url", "folder", "made", "names"} or {"error"}. */
function doPost(event) {
  try {
    const body = JSON.parse((event && event.postData && event.postData.contents) || '{}');
    const props = props_();
    if (typeof body.key !== 'string' || body.key !== props.KEY) return json_({ error: 'key' });
    return json_(body.email === undefined ? campusSheet_(props, body.uni) : share1_(props, body.uni, body.email));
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
    const folders = root.getFoldersByName(PREFIX + name);
    const folder = folders.hasNext() ? folders.next() : root.createFolder(PREFIX + name);
    const sheets = folder.getFilesByType(MimeType.GOOGLE_SHEETS);
    if (sheets.hasNext()) {
      const there = sheets.next();
      share_(there, props);
      return { url: there.getUrl(), folder: folder.getUrl(), made: false, names: names_(there) };
    }

    const template = DriveApp.getFileById(props.TEMPLATE_ID);
    const title = /template/i.test(template.getName()) ? template.getName().replace(/template/i, name) : template.getName() + ': ' + name;
    const file = template.makeCopy(title, folder);
    share_(file, props);
    return { url: file.getUrl(), folder: folder.getUrl(), made: true, names: names_(file) };
  } finally {
    lock.releaseLock();
  }
}

/** Gives one person edit access to their own university's folder, never to the main one. Google emails them about it. */
function share1_(props, uni, email) {
  const name = folderName_(uni);
  const address = String(email || '').trim();
  if (!name) return { error: 'uni' };
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(address)) return { error: 'email' };
  const folders = DriveApp.getFolderById(props.FOLDER_ID).getFoldersByName(PREFIX + name);
  if (!folders.hasNext()) return { error: 'folder' };
  const folder = folders.next();
  folder.addEditor(address);
  return { shared: true, folder: folder.getUrl() };
}

function share_(file, props) {
  if (props.SHARE === 'edit') file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.EDIT);
  else if (props.SHARE === 'comment') file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.COMMENT);
  else if (props.SHARE === 'view') file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
}

const example_ = (name) => /^\s*ex(ample)?\b[.:]?/i.test(String(name)); // the template's example entry

/** How many professors are on a sheet already, so the bot only says "we've prefilled" when that is true. */
function names_(file) {
  const sheet = SpreadsheetApp.openById(file.getId()).getSheets()[0];
  const last = sheet.getLastRow();
  if (last < 2) return 0;
  return sheet.getRange(2, 1, last - 1, 1).getValues().filter(function (row) { return String(row[0]).trim() && !example_(row[0]); }).length;
}

/** Run once from the editor: saves SETTINGS, makes up KEY the first time, and checks the folder and template. */
function setup() {
  const store = PropertiesService.getScriptProperties();
  Object.keys(SETTINGS).forEach(function (name) { if (SETTINGS[name]) store.setProperty(name, SETTINGS[name]); });
  if (!store.getProperty('KEY')) store.setProperty('KEY', (Utilities.getUuid() + Utilities.getUuid()).replace(/-/g, ''));
  check();
  Logger.log('KEY is saved under Project Settings > Script properties.');
}

/** Asks for Google's permission if needed and says what it found. */
function check() {
  const props = props_();
  Logger.log('Folder: ' + DriveApp.getFolderById(props.FOLDER_ID).getName());
  Logger.log('Template: ' + DriveApp.getFileById(props.TEMPLATE_ID).getName());
  Logger.log('New sheets are shared: ' + (props.SHARE === 'edit' ? 'anyone with the link can edit' : props.SHARE === 'comment' ? 'anyone with the link can comment' : props.SHARE === 'view' ? 'anyone with the link can read' : 'not beyond the folder'));
}

/**
 * Every university's rows on one sheet, for the organizers. Rewrites the master spreadsheet in the main folder
 * (made the first time). Run it by hand, or run hourly() once to have it run every hour.
 */
function refreshMaster() {
  const props = props_();
  const root = DriveApp.getFolderById(props.FOLDER_ID);
  // The columns are whatever the template's first tab has.
  const top = SpreadsheetApp.openById(props.TEMPLATE_ID).getSheets()[0];
  const width = Math.max(1, top.getLastColumn());
  const head = ['University'].concat(top.getRange(1, 1, 1, width).getValues()[0], ['Sheet']);
  const rows = [];
  const folders = root.getFolders();
  while (folders.hasNext()) {
    const folder = folders.next();
    if (folder.getName().charAt(0) === '_') continue; // _Templates and the like
    const files = folder.getFilesByType(MimeType.GOOGLE_SHEETS);
    if (!files.hasNext()) continue;
    const file = files.next();
    const sheet = SpreadsheetApp.openById(file.getId()).getSheets()[0];
    const last = sheet.getLastRow();
    if (last < 2) continue;
    sheet.getRange(2, 1, last - 1, width).getValues().forEach(function (row) {
      if (example_(row[0])) return;
      if (row.join('').trim()) rows.push([folder.getName().replace(PREFIX, '')].concat(row, [file.getUrl()]));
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
  page.getRange(1, 1, 1, head.length).setValues([head]).setFontWeight('bold');
  page.setFrozenRows(1);
  if (rows.length) page.getRange(2, 1, rows.length, head.length).setValues(rows);
}

/** Run once to refresh the master list every hour. */
function hourly() {
  ScriptApp.getProjectTriggers().forEach(function (trigger) {
    if (trigger.getHandlerFunction() === 'refreshMaster') ScriptApp.deleteTrigger(trigger);
  });
  ScriptApp.newTrigger('refreshMaster').timeBased().everyHours(1).create();
}
