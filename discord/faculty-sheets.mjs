// Gives every campus channel that already exists its "Professors to contact" sheet: asks the Apps Script
// (discord/faculty-sheets.gs) for the university's folder and sheet, then posts the messages in the campus channel
// and pins the link. New campus channels get theirs from the bot. Safe to run again: a channel where anyone has
// already posted a Google Sheets link is left alone, and the Apps Script answers with the sheet a university already has.
//
//   node --env-file=supabase/functions/.env discord/faculty-sheets.mjs        list what it would do, change nothing
//   node --env-file=supabase/functions/.env discord/faculty-sheets.mjs go     make the sheets and post the links
//   ... discord/faculty-sheets.mjs show "Example University"                     print the messages for one, send nothing
//   ... discord/faculty-sheets.mjs go "Example University"                       only that one
//
// Needs DISCORD_BOT_TOKEN, FACULTY_SHEETS_URL and FACULTY_SHEETS_KEY (in supabase/functions/.env, which git
// ignores). Optional: DISCORD_GUILD_ID when the bot is in more than one server.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const M = JSON.parse(readFileSync(fileURLToPath(new URL('../supabase/functions/discord/messages.json', import.meta.url)), 'utf8'));
const N = M.names;
const API = process.env.DISCORD_API ?? 'https://discord.com/api/v10';
const TOKEN = process.env.DISCORD_BOT_TOKEN ?? '';
const SHEETS_URL = process.env.FACULTY_SHEETS_URL ?? '';
const SHEETS_KEY = process.env.FACULTY_SHEETS_KEY ?? '';
const GO = process.argv[2] === 'go';
const SHOW = process.argv[2] === 'show';
const ONLY = process.argv[3] ?? '';
if (SHOW && !ONLY) throw new Error('Say which university to show.');
const VIEW = 1n << 10n;
const SHEET = /https:\/\/docs\.google\.com\/spreadsheets\/d\/[\w-]+/;

if (!TOKEN) throw new Error('DISCORD_BOT_TOKEN is not set. Put it in supabase/functions/.env and run with --env-file.');
if (GO && (!SHEETS_URL || !SHEETS_KEY)) throw new Error('FACULTY_SHEETS_URL and FACULTY_SHEETS_KEY are not set (discord/README.md, "Professor lists").');

async function discord(method, path, body, tries = 4) {
	const response = await fetch(API + path, {
		method,
		headers: { authorization: `Bot ${TOKEN}`, ...(body === undefined ? {} : { 'content-type': 'application/json' }) },
		body: body === undefined ? undefined : JSON.stringify(body)
	});
	if (response.status === 429 && tries > 1) {
		const wait = Number((await response.json().catch(() => ({}))).retry_after ?? 1);
		await new Promise(done => setTimeout(done, Math.min(30, wait) * 1000 + 200));
		return discord(method, path, body, tries - 1);
	}
	if (!response.ok) throw new Error(`Discord ${method} ${path}: ${response.status} ${(await response.text()).slice(0, 400)}`);
	return response.status === 204 ? null : response.json();
}
const fill = (text, values) => text.replace(/\{(\w+)\}/g, (all, name) => (name in values ? String(values[name]) : all));

const guilds = await discord('GET', '/users/@me/guilds');
const guildId = process.env.DISCORD_GUILD_ID ?? (guilds.length === 1 ? guilds[0].id : '');
if (!guildId) throw new Error(`The bot is in ${guilds.length} servers. Set DISCORD_GUILD_ID.`);
const [roles, channels] = await Promise.all([discord('GET', `/guilds/${guildId}/roles`), discord('GET', `/guilds/${guildId}/channels`)]);

// Campus channels are the text channels under "Campuses", "Campuses 2", ... Each lets exactly one role besides
// the Core team see it, and that role carries the university's name.
const categories = new Set(channels.filter(c => c.type === 4 && c.name.toLowerCase().startsWith(N.campuses.toLowerCase())).map(c => c.id));
const team = roles.find(r => r.name === N.team)?.id;
const campuses = channels.filter(c => c.type === 0 && categories.has(c.parent_id)).sort((a, b) => a.name.localeCompare(b.name));

let made = 0, had = 0, skipped = 0, failed = 0;
for (const channel of campuses) {
	const seen = (channel.permission_overwrites ?? []).filter(o => o.type === 0 && o.id !== guildId && o.id !== team && (BigInt(o.allow) & VIEW));
	const uni = seen.length === 1 ? roles.find(r => r.id === seen[0].id)?.name : '';
	if (!uni) {
		skipped++;
		console.log(`  #${channel.name}: skipped, could not tell which university it belongs to`);
		continue;
	}
	if (ONLY && uni !== ONLY) continue;
	try {
		const role = seen[0].id;
		const write = (url, names) => M.facultySheet.map(text => fill(text, { role: `<@&${role}>`, uni, url, prefilled: names > 0 ? M.facultyPrefilled : '' }).slice(0, 2000));
		if (SHOW) {
			made++;
			console.log(`#${channel.name}, @${uni} (the sheet's address is filled in when it is sent):`);
			write('SHEET LINK', 1).forEach((text, i) => console.log(`\n[${i + 1}] ${text}`));
			console.log(`    ( ${M.facultyAccess.button} )`);
			continue;
		}
		const posted = [...await discord('GET', `/channels/${channel.id}/pins`), ...await discord('GET', `/channels/${channel.id}/messages?limit=100`)];
		if (posted.some(message => SHEET.test(message.content ?? ''))) {
			had++;
			console.log(`  #${channel.name}: already has its list`);
			continue;
		}
		if (!GO) {
			made++;
			console.log(`  #${channel.name}: would make a list for ${uni}`);
			continue;
		}
		const response = await fetch(SHEETS_URL, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ key: SHEETS_KEY, uni }) });
		const answer = await response.json().catch(() => ({}));
		const url = String(answer?.url ?? '');
		if (!SHEET.test(url) || !url.startsWith('https://docs.google.com/spreadsheets/d/')) throw new Error(`the sheet was not made: ${response.status} ${String(answer?.error ?? 'no link').slice(0, 200)}`);
		let message;
		const words = write(url, Number(answer.names));
		for (const [i, content] of words.entries()) {
			message = await discord('POST', `/channels/${channel.id}/messages`, {
				content, flags: 4, allowed_mentions: { roles: [role] },
				...(i === words.length - 1 ? { components: [{ type: 1, components: [{ type: 2, style: 2, custom_id: 'folder', label: M.facultyAccess.button }] }] } : {})
			});
		}
		// Pinning needs the bot's Pin Messages permission; the messages are there either way.
		const pinned = await discord('PUT', `/channels/${channel.id}/pins/${message.id}`).then(() => true, () => false);
		made++;
		console.log(`  #${channel.name}: ${answer.made ? 'made' : 'found'} the list for ${uni}, posted${pinned ? ' and pinned' : ', but the bot may not pin here'}`);
	} catch (error) {
		failed++;
		console.log(`  #${channel.name}: FAILED, ${error.message}`);
	}
}
console.log(`\n${campuses.length} campus channels: ${made} ${GO ? 'done' : 'to do'}, ${had} already had one, ${skipped} skipped, ${failed} failed.${GO ? '' : '\nNothing was changed. Add "go" to make the sheets and post the links.'}`);
if (failed) process.exitCode = 1;
