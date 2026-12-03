// Adds the "Edit my intro" button to intros the bot posted before that button existed (David, 2026-12-03).
//
//   node --env-file=<file with DISCORD_BOT_TOKEN> discord/intro-buttons.mjs members.json out.json            look only
//   node --env-file=<file with DISCORD_BOT_TOKEN> discord/intro-buttons.mjs members.json out.json --apply    add buttons
//
// members.json: a JSON list of the Discord ids in discord_members (people who left or moved to another account get no
// button). It reads #introductions and every campus channel, takes each member's latest intro post in each, and with
// --apply adds the button. out.json gets { discord_id: { intro_msg, campus_msg } }, for saving into discord_members
// so the bot knows which messages to rewrite. Nothing else in a message changes.
import { readFileSync, writeFileSync } from 'node:fs';
import M from '../supabase/functions/discord/messages.json' with { type: 'json' };

const API = process.env.DISCORD_API ?? 'https://discord.com/api/v10';
const TOKEN = process.env.DISCORD_BOT_TOKEN ?? '';
const [membersFile, outFile, flag] = process.argv.slice(2);
const apply = flag === '--apply';
if (!TOKEN) throw new Error('DISCORD_BOT_TOKEN is not set.');
if (!membersFile || !outFile) throw new Error('Usage: intro-buttons.mjs members.json out.json [--apply]');
const members = new Set(JSON.parse(readFileSync(membersFile, 'utf8')).map(String));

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
	if (!response.ok) throw new Error(`Discord ${method} ${path}: ${response.status} ${(await response.text()).slice(0, 300)}`);
	return response.status === 204 ? null : response.json();
}
/** Every message in a channel, newest first. */
async function history(channel) {
	const all = [];
	for (let before = ''; ; ) {
		const page = await discord('GET', `/channels/${channel}/messages?limit=100${before ? `&before=${before}` : ''}`);
		all.push(...page);
		if (page.length < 100) return all;
		before = page[page.length - 1].id;
	}
}

const me = await discord('GET', '/users/@me');
const guilds = await discord('GET', '/users/@me/guilds');
const guildId = process.env.DISCORD_GUILD_ID ?? (guilds.length === 1 ? guilds[0].id : '');
if (!guildId) throw new Error('Set DISCORD_GUILD_ID.');
const channels = await discord('GET', `/guilds/${guildId}/channels`);
const hello = channels.find(c => c.type === 0 && c.name === M.names.introductions);
const campusCats = new Set(channels.filter(c => c.type === 4 && c.name.toLowerCase().startsWith(M.names.campuses.toLowerCase())).map(c => c.id));
const campuses = channels.filter(c => c.type === 0 && campusCats.has(c.parent_id));

const found = {}; // discord id -> { intro_msg, campus_msg, intro_channel, campus_channel }
const ours = m => m.author?.id === me.id && !(m.components ?? []).length;
// #introductions: "<@id> from **University**" followed by the quoted intro
if (hello) {
	for (const m of await history(hello.id)) {
		const who = ours(m) && m.content.match(/^<@(\d+)> from \*\*/)?.[1];
		if (who && members.has(who) && !found[who]?.intro_msg) (found[who] ??= {}).intro_msg = m.id, (found[who].intro_channel = hello.id);
	}
}
// campus channels: the "is the first one here" / "just joined" line, then the quoted intro
for (const c of campuses) {
	for (const m of await history(c.id)) {
		const who = ours(m) && m.content.includes('\n\n> ') && m.content.match(/^<@(\d+)> (is the first one here|just joined from)/)?.[1];
		if (who && members.has(who) && !found[who]?.campus_msg) (found[who] ??= {}).campus_msg = m.id, (found[who].campus_channel = c.id);
	}
}

let added = 0;
for (const [who, f] of Object.entries(found)) {
	const button = [{ type: 1, components: [{ type: 2, custom_id: `intro:${who}`, label: M.introEdit.button, style: 2 }] }];
	for (const [msg, channel] of [[f.intro_msg, f.intro_channel], [f.campus_msg, f.campus_channel]]) {
		if (!msg) continue;
		if (apply) await discord('PATCH', `/channels/${channel}/messages/${msg}`, { components: button, allowed_mentions: { parse: [] } });
		added++;
	}
}
const out = Object.fromEntries(Object.entries(found).map(([who, f]) => [who, { intro_msg: f.intro_msg ?? null, campus_msg: f.campus_msg ?? null }]));
writeFileSync(outFile, JSON.stringify(out, null, 1));
console.log(`${Object.keys(found).length} members, ${added} posts ${apply ? 'given the button' : 'would get the button'} (${campuses.length} campus channels read).`);
