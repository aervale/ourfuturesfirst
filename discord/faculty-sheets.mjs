// Posts the "Get edit access" button (messages.json, facultyAccess) in campus channels that already exist. For new
// ones, use "Post the button" in #mod-log. Pressing it shares the university's Drive folder (index.ts, shareFolder). It pings
// nobody, and a channel that already has the button is left alone, so it is safe to run again.
//
//   node --env-file=supabase/functions/.env discord/faculty-sheets.mjs        list what it would do, change nothing
//   ... discord/faculty-sheets.mjs show "Example University"                     print the message for one, send nothing
//   ... discord/faculty-sheets.mjs go "Example University"                       post it in that one
//   ... discord/faculty-sheets.mjs go                                            post it in every one
//
// Needs DISCORD_BOT_TOKEN (in supabase/functions/.env, which git ignores). Optional: DISCORD_GUILD_ID when the bot is
// in more than one server.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const M = JSON.parse(readFileSync(fileURLToPath(new URL('../supabase/functions/discord/messages.json', import.meta.url)), 'utf8'));
const N = M.names;
const API = process.env.DISCORD_API ?? 'https://discord.com/api/v10';
const TOKEN = process.env.DISCORD_BOT_TOKEN ?? '';
const GO = process.argv[2] === 'go';
const SHOW = process.argv[2] === 'show';
const ONLY = process.argv[3] ?? '';
if (SHOW && !ONLY) throw new Error('Say which university to show.');
const VIEW = 1n << 10n;

if (!TOKEN) throw new Error('DISCORD_BOT_TOKEN is not set. Put it in supabase/functions/.env and run with --env-file.');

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

if (ONLY && !roles.some(r => r.name === ONLY)) throw new Error(`No role called ${ONLY}.`);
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
		const message = {
			content: fill(M.facultyAccess.post, { uni }).slice(0, 2000), allowed_mentions: { parse: [] },
			components: [{ type: 1, components: [{ type: 2, style: 2, custom_id: 'folder', label: M.facultyAccess.button }] }]
		};
		if (SHOW) {
			made++;
			console.log(`#${channel.name}:\n\n${message.content}\n( ${M.facultyAccess.button} )`);
			continue;
		}
		const posted = [...await discord('GET', `/channels/${channel.id}/pins`), ...await discord('GET', `/channels/${channel.id}/messages?limit=100`)];
		if (posted.some(old => (old.components ?? []).some(row => (row.components ?? []).some(button => button.custom_id === 'folder')))) {
			had++;
			console.log(`  #${channel.name}: already has the button`);
			continue;
		}
		if (GO) await discord('POST', `/channels/${channel.id}/messages`, message);
		made++;
		console.log(`  #${channel.name}: ${GO ? 'posted the button' : `would post the button for ${uni}`}`);
	} catch (error) {
		failed++;
		console.log(`  #${channel.name}: FAILED, ${error.message}`);
	}
}
console.log(`\n${campuses.length} campus channels: ${made} ${GO ? 'done' : 'to do'}, ${had} already had it, ${skipped} skipped, ${failed} failed.${GO ? '' : '\nNothing was sent. Add "go" to post it.'}`);
if (failed) process.exitCode = 1;
