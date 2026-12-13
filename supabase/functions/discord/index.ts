// The Our Futures First Discord bot. Discord calls this function whenever someone presses one of the
// bot's buttons or submits one of its forms (an "interactions endpoint"), so nothing has to stay running.
//
// What it does: a newcomer presses "Join as an organizer" or "Join as a member" in #start-here and types their
// university email and a short introduction of themselves.
// The database emails that address a 6-digit code (discord_start). When the code comes back
// (discord_finish) the bot gives them the Member role (Organizer too if they joined as an organizer) and their university's role, creating the
// university's private channel the first time someone from it arrives, posts their introduction in
// #introductions and in their campus channel, and tells them what to do next.
//
// When the code never arrives ("Didn't get a code?") the newcomer can ask the organizers instead: the
// request goes to #mod-log with Approve and Decline buttons, and a core team member's Approve places
// them the same way (discord_request, discord_decide).
//
// Once someone is in (either way), the bot DMs them their personal link and its reach (welcome).
//
// People who joined the server but never got in get one DM 6+ hours later (discord-nudge function) with two buttons:
// "Verify and introduce myself" (join:member) and "Skip the intro for now" (join:skip). Both work from the DM: the
// email code is still needed, and a skipper can add an intro later with "Add an intro".
//
// The "Turn off these messages" button under the milestone DMs (discord-milestones function) works in DMs too (dm-off).
//
// Someone already in who presses a Join button in #start-here again is offered "Switch to organizer" or "Switch to
// member" (role:lead / role:member) instead of the join form, so their intro isn't posted again. Their sign-up on the
// site follows (database trigger). The other way round, ticking or unticking "I'd like to help organize" on the site
// pokes this function at .../discord/roles (no Discord signature, empty body) to give or take Organizer (syncRoles).
//
// "Open a ticket" in #tickets opens a private thread between that person and the core team (openTicket).
//
// Both intro posts carry an "Edit my intro" button that only the intro's author can use (editIntro); the old and
// new text go to #mod-log.
//
// A new university also gets its own faculty outreach folder and Google Sheet, and #mod-log gets the sheet's link
// (facultySheet). Nothing goes in the campus channel by itself: April writes the messages there, then presses "Post the
// button" in #mod-log (postFolderButton), which posts the "Get edit access" button that shares the folder (shareFolder).
// The folder is made by a Google Apps Script (discord/faculty-sheets.gs); without its two secrets this step is skipped.
//
// Secrets (supabase secrets set): DISCORD_PUBLIC_KEY, DISCORD_BOT_TOKEN. Optional: FACULTY_SHEETS_URL,
// FACULTY_SHEETS_KEY.
// The words the bot says, and the names of the channels and roles it looks for, are in messages.json.
// The server's channels and roles, and the message in #start-here, are made by discord/setup.mjs.
import M from './messages.json' with { type: 'json' };

const API = Deno.env.get('DISCORD_API') ?? 'https://discord.com/api/v10';
const TOKEN = Deno.env.get('DISCORD_BOT_TOKEN') ?? '';
const PUBLIC_KEY = Deno.env.get('DISCORD_PUBLIC_KEY') ?? '';
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const SHEETS_URL = Deno.env.get('FACULTY_SHEETS_URL') ?? '';
const SHEETS_KEY = Deno.env.get('FACULTY_SHEETS_KEY') ?? '';

// Names the setup script gives things; the bot finds them by these.
const NAMES = M.names;
const VIEW = 1 << 10, SEND = 1 << 11, EMBED = 1 << 14, HISTORY = 1 << 16, MANAGE_MESSAGES = 1 << 13;
const EPHEMERAL = 64;
// Discord allows 250 roles and 500 channels in a server, and 50 channels in a category.
const MAX_ROLES = 245, MAX_CHANNELS = 490, PER_CATEGORY = 50;

type Json = Record<string, any>;

// ---------- Discord and database calls ----------
const hex = (text: string) => new Uint8Array((text.match(/.{2}/g) ?? []).map(byte => parseInt(byte, 16)));
let key: CryptoKey | undefined;
/** Discord signs every request; anything that does not carry its signature is refused. */
async function fromDiscord(request: Request, body: string): Promise<boolean> {
	const signature = request.headers.get('x-signature-ed25519');
	const time = request.headers.get('x-signature-timestamp');
	if (!signature || !time || !/^[0-9a-f]{64}$/i.test(PUBLIC_KEY) || !/^[0-9a-f]{128}$/i.test(signature)) return false;
	key ??= await crypto.subtle.importKey('raw', hex(PUBLIC_KEY), { name: 'Ed25519' }, false, ['verify']);
	return crypto.subtle.verify('Ed25519', key, hex(signature), new TextEncoder().encode(time + body));
}

async function discord(method: string, path: string, body?: unknown, tries = 3): Promise<any> {
	const response = await fetch(API + path, {
		method,
		headers: { authorization: `Bot ${TOKEN}`, ...(body === undefined ? {} : { 'content-type': 'application/json' }) },
		body: body === undefined ? undefined : JSON.stringify(body)
	});
	if (response.status === 429 && tries > 1) {
		const wait = Math.min(5, Number((await response.json().catch(() => ({}))).retry_after ?? 1));
		await new Promise(done => setTimeout(done, wait * 1000));
		return discord(method, path, body, tries - 1);
	}
	if (!response.ok) throw new Error(`Discord ${method} ${path}: ${response.status} ${(await response.text()).slice(0, 300)}`);
	return response.status === 204 ? null : response.json();
}

async function rpc(name: string, args: Json): Promise<any> {
	const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
		method: 'POST',
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
		body: JSON.stringify(args)
	});
	if (!response.ok) throw new Error(`${name}: ${response.status} ${(await response.text()).slice(0, 300)}`);
	return response.status === 204 ? null : response.json();
}

/**
 * The server, for buttons pressed in a DM (the nudge), which carry no server. DISCORD_GUILD_ID if set, otherwise the
 * one server the bot is in. Remembered for as long as this copy of the function runs.
 */
let home: Promise<string> | undefined;
const homeGuild = (): Promise<string> =>
	(home ??= (async () => {
		const set = Deno.env.get('DISCORD_GUILD_ID');
		if (set) return set;
		const guilds = await discord('GET', '/users/@me/guilds');
		if (guilds.length !== 1) throw new Error(`the bot is in ${guilds.length} servers: set DISCORD_GUILD_ID`);
		return guilds[0].id as string;
	})().catch(error => ((home = undefined), Promise.reject(error))));

// ---------- Words ----------
const fill = (text: string, values: Record<string, string | number>) => text.replace(/\{(\w+)\}/g, (all, name) => (name in values ? String(values[name]) : all));
const mention = (channels: Json[], name: string) => {
	const found = channels.find(channel => channel.type === 0 && channel.name === name);
	return found ? `<#${found.id}>` : `#${name}`;
};
function problem(code: string, values: Record<string, string | number> = {}) {
	const errors = M.errors as Record<string, string>;
	return fill(errors[code] ?? errors.other, values);
}

const reply = (data: Json) => Response.json({ type: 4, data: { flags: EPHEMERAL, allowed_mentions: { parse: [] }, ...data } });
const buttons = (...list: [id: string, label: string, style?: number][]) => [
	{ type: 1, components: list.map(([custom_id, label, style = 2]) => ({ type: 2, custom_id, label, style })) }
];
const modal = (custom_id: string, title: string, ...inputs: Json[]) =>
	Response.json({ type: 9, data: { custom_id, title, components: inputs.map(input => ({ type: 1, components: [{ type: 4, style: 1, required: true, ...input }] })) } });
/** Whether someone is joining as an organizer, from a button's or form's id: true, false, or null (not asked). */
const leadOf = (id: string): boolean | null => (id.endsWith(':lead') ? true : id.endsWith(':member') ? false : null);
const tagOf = (lead: boolean | null) => (lead === true ? ':lead' : lead === false ? ':member' : '');
/** The two ways in, as buttons: also offered again whenever someone has to start over. */
const joinButtons = () => buttons(['join:lead', M.start.joinLead, 1], ['join:member', M.start.joinMember, 1]);
/** For someone already in: switch to the other role, or start over with another email (the join form, as before). */
const switchMessage = (lead: boolean, pressed: boolean | null) => ({
	content: lead ? M.roleSwitch.isLead : M.roleSwitch.isMember,
	components: buttons(lead ? ['role:member', M.roleSwitch.toMember, 1] : ['role:lead', M.roleSwitch.toLead, 1], ['rejoin' + tagOf(pressed ?? lead), M.otherEmail])
});
/** The email and the introduction, on one form. Opens filled in with what this account typed last time. */
const emailModal = (lead: boolean, draft: Json = {}) =>
	modal('email' + tagOf(lead), lead ? M.start.joinLead : M.start.joinMember,
		{ custom_id: 'email', label: 'Your university email', placeholder: 'you@university.edu', min_length: 6, max_length: 160, ...(draft.email ? { value: String(draft.email) } : {}) },
		{ custom_id: 'intro', style: 2, label: M.introLabel, placeholder: lead ? M.introPlaceholderLead : M.introPlaceholder, min_length: lead ? 100 : 20, max_length: 1000, ...(draft.intro ? { value: String(draft.intro) } : {}) });
/** "Skip the intro for now" (from the nudge DM): the email alone, and they join as a member with no intro. */
const skipModal = (draft: Json = {}) =>
	modal('email:skip', M.nudge.skipTitle,
		{ custom_id: 'email', label: 'Your university email', placeholder: 'you@university.edu', min_length: 6, max_length: 160, ...(draft.email ? { value: String(draft.email) } : {}) });
const ticketModal = () =>
	modal('ticket', M.tickets.title, { custom_id: 'text', style: 2, label: M.tickets.label, placeholder: M.tickets.placeholder, min_length: 10, max_length: 1500 });
/** "Edit my intro", under someone's intro posts. The id names whose intro it is, so nobody else can use it. */
const editButton = (userId: string) => buttons([`intro:${userId}`, M.introEdit.button]);
const introModal = (draft: Json = {}) =>
	modal('introedit', M.introEdit.title, {
		custom_id: 'intro', style: 2, label: M.introLabel, placeholder: draft.lead ? M.introPlaceholderLead : M.introPlaceholder,
		min_length: draft.lead ? 100 : 20, max_length: 1000, ...(draft.intro ? { value: String(draft.intro) } : {})
	});
const codeModal = () => modal('verify', 'Enter your code', { custom_id: 'code', label: 'The 6-digit code we emailed you', placeholder: '123456', min_length: 6, max_length: 12 });
const typed = (interaction: Json, id: string): string =>
	(interaction.data?.components ?? []).flatMap((row: Json) => row.components ?? []).find((input: Json) => input.custom_id === id)?.value ?? '';
const nameOf = (interaction: Json): string => {
	const user = interaction.member?.user ?? interaction.user ?? {};
	return interaction.member?.nick ?? user.global_name ?? user.username ?? '';
};
/** A direct message, when the person allows them; nothing is lost if they do not. */
const dm = (userId: string, content: string) =>
	discord('POST', '/users/@me/channels', { recipient_id: userId })
		.then(channel => discord('POST', `/channels/${channel.id}/messages`, { content, allowed_mentions: { parse: [] } }))
		.catch(() => null);

/**
 * Discord allows three seconds for the first answer, so slow work is answered at once and filled in after.
 * As a new private message by default; with `update`, by rewriting the message the button is on.
 * Work that returns null leaves things as they are.
 */
function later(interaction: Json, work: () => Promise<Json | null>, update = false): Response | Promise<Response> {
	const doing = work().catch(error => {
		console.error(error);
		return update ? null : ({ content: problem('other'), components: [] } as Json);
	});
	const runtime = (globalThis as Json).EdgeRuntime;
	if (!runtime?.waitUntil) return doing.then(message => (update ? Response.json(message ? { type: 7, data: message } : { type: 6 }) : reply(message ?? {})));
	runtime.waitUntil(
		doing
			.then(message => message && discord('PATCH', `/webhooks/${interaction.application_id}/${interaction.token}/messages/@original`, { allowed_mentions: { parse: [] }, ...message }))
			.catch(error => console.error(error))
	);
	return Response.json(update ? { type: 6 } : { type: 5, data: { flags: EPHEMERAL } });
}

// ---------- Placing someone in their campus ----------
/** An introduction as a Discord quote block, with mentions and links to everyone defused. No intro: nothing. */
const quote = (text: string) =>
	!String(text ?? '').trim() ? '' : String(text ?? '').trim().replace(/@(everyone|here)/g, '@​$1').replace(/<@[!&]?\d+>/g, '@someone').split('\n').map(line => `> ${line}`).join('\n').slice(0, 1600);

const slug = (name: string) => name.toLowerCase().normalize('NFKD').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 90) || 'campus';

/** Work that may finish after the answer has gone out. It never fails the thing that started it. */
const background = (work: Promise<unknown>) => {
	const quiet = work.catch(error => console.error(error));
	(globalThis as Json).EdgeRuntime?.waitUntil?.(quiet);
};

/** Calls the Apps Script (discord/faculty-sheets.gs). Its answer, or {error}. */
async function sheets(ask: Json): Promise<Json> {
	const response = await fetch(SHEETS_URL, {
		method: 'POST', headers: { 'content-type': 'application/json' },
		body: JSON.stringify({ key: SHEETS_KEY, ...ask }), signal: AbortSignal.timeout(40000)
	});
	return response.json().catch(() => ({ error: `status ${response.status}` }));
}

/**
 * A new campus channel's faculty outreach: the Apps Script makes the university's folder and sheet, and #mod-log gets
 * the sheet's link and "Post the button". The campus channel itself gets nothing until someone presses that.
 * If the sheet can't be made now, pressing "Get edit access" later tries again (shareFolder).
 */
async function facultySheet(channel: string, uni: string, log?: string): Promise<void> {
	if (!SHEETS_URL || !SHEETS_KEY) return;
	const made = await sheets({ uni }).catch(error => ({ error: String(error) }) as Json);
	const url = String(made?.url ?? '');
	// Only ever a Google Sheets address: this goes into a channel as a link.
	const good = /^https:\/\/docs\.google\.com\/spreadsheets\/d\/[\w-]+/.test(url);
	if (!good) console.error(`faculty sheet for ${uni}: ${String(made?.error ?? 'no link').slice(0, 200)}`);
	if (log) await discord('POST', `/channels/${log}/messages`, {
		content: fill(good ? M.facultyAccess.made : M.facultyAccess.notMade, { uni, url, channel: `<#${channel}>` }), allowed_mentions: { parse: [] },
		components: buttons([`postfolder:${channel}`, M.facultyAccess.postIt, 1])
	}).catch(error => console.error(error));
}

/** The university's role and private channel, made the first time someone from it arrives. */
async function campus(guild: string, bot: string, dom: string, uni: string, roles: Json[], channels: Json[]): Promise<{ role: string; channel: string } | null> {
	let made = await rpc('discord_uni', { p_dom: dom, p_uni: uni });
	// Someone else from this university is being placed this very second: wait for their channel.
	for (let i = 0; !made.mine && !made.channel_id && i < 8; i++) {
		await new Promise(done => setTimeout(done, 1000));
		made = await rpc('discord_uni', { p_dom: dom, p_uni: uni });
	}
	if (made.role_id && made.channel_id) return { role: made.role_id, channel: made.channel_id };
	if (!made.mine) return null;
	if (roles.length >= MAX_ROLES || channels.length >= MAX_CHANNELS) return null;

	const role = made.role_id ? { id: made.role_id } : await discord('POST', `/guilds/${guild}/roles`, { name: uni.slice(0, 100), permissions: '0', mentionable: true });
	// The first "Campuses" category with room, or a new one ("Campuses 2", ...).
	const categories = channels.filter(c => c.type === 4 && c.name.toLowerCase().startsWith(NAMES.campuses.toLowerCase()));
	let parent = categories.find(category => channels.filter(c => c.parent_id === category.id).length < PER_CATEGORY);
	if (!parent) {
		parent = await discord('POST', `/guilds/${guild}/channels`, {
			name: categories.length ? `${NAMES.campuses} ${categories.length + 1}` : NAMES.campuses, type: 4,
			// the bot is let in by name, or it could not see the category it just made
			permission_overwrites: [{ id: guild, type: 0, deny: String(VIEW) }, { id: bot, type: 1, allow: String(VIEW) }]
		});
	}
	const team = roles.find(r => r.name === NAMES.team);
	const channel = await discord('POST', `/guilds/${guild}/channels`, {
		name: slug(uni), type: 0, parent_id: parent.id, topic: fill(M.campusTopic, { uni }).slice(0, 1000),
		permission_overwrites: [
			{ id: guild, type: 0, deny: String(VIEW) },
			{ id: role.id, type: 0, allow: String(VIEW) },
			...(team ? [{ id: team.id, type: 0, allow: String(VIEW) }] : []),
			{ id: bot, type: 1, allow: String(VIEW | SEND | EMBED | HISTORY | MANAGE_MESSAGES) }
		]
	});
	await rpc('discord_uni_save', { p_dom: dom, p_role_id: role.id, p_channel_id: channel.id });
	background(facultySheet(channel.id, uni, channels.find(c => c.type === 0 && c.name === NAMES.log)?.id));
	return { role: role.id, channel: channel.id };
}

/**
 * Roles, campus channel and greeting for someone the database has just recorded as a member
 * (discord_finish or discord_decide). Returns the words that tell them what to do next.
 */
async function settle(guild: string, bot: string, userId: string, result: Json, team = false): Promise<{ ok: boolean; text: string; channel?: string; components?: Json[] }> {
	const [roles, channels] = await Promise.all([discord('GET', `/guilds/${guild}/roles`), discord('GET', `/guilds/${guild}/channels`)]);
	// Member lets everyone confirmed see the server; Organizer marks campus organizers (they joined as one).
	const member = roles.find((r: Json) => r.name === NAMES.member);
	const organizer = roles.find((r: Json) => r.name === NAMES.organizer);
	const give = (role: string) => discord('PUT', `/guilds/${guild}/members/${userId}/roles/${role}`);
	const take = (member: string, role: string) => discord('DELETE', `/guilds/${guild}/members/${member}/roles/${role}`).catch(() => null);
	if (member) await give(member.id);
	if (organizer && result.lead) await give(organizer.id);
	if (organizer && !result.lead) await take(userId, organizer.id); // joined again, this time as a member
	// Only ever after an emailed code: this address is on the core team list (discord_team).
	const teamRole = team ? roles.find((r: Json) => r.name === NAMES.team) : null;
	if (teamRole) await give(teamRole.id);

	const spot = await campus(guild, bot, result.dom, result.uni, roles, channels);
	const log = channels.find((c: Json) => c.type === 0 && c.name === NAMES.log);
	if (!spot) {
		if (log) await discord('POST', `/channels/${log.id}/messages`, { content: `<@${userId}> confirmed a **${result.uni}** email (${result.dom}) but the bot couldn't make a campus channel. Please add one by hand.`, allowed_mentions: { parse: [] } }).catch(() => null);
		return { ok: false, text: problem('full', { uni: result.uni }) };
	}
	await give(spot.role);

	// The email used to belong to another Discord account, or this account used to be at another university.
	if (result.replaced) {
		await take(result.replaced, spot.role);
		if (member) await take(result.replaced, member.id);
		if (organizer) await take(result.replaced, organizer.id);
	}
	if (result.moved_from) {
		const before = await rpc('discord_uni', { p_dom: result.moved_from, p_uni: result.moved_from });
		if (before.role_id) await take(userId, before.role_id);
	}

	const intro = quote(result.intro);
	const edit = intro ? editButton(userId) : [];
	const atCampus = await discord('POST', `/channels/${spot.channel}/messages`, {
		content: (fill(result.count > 1 ? M.campusJoined : M.campusFirst, { user: `<@${userId}>`, uni: result.uni }) + (intro ? `\n${intro}` : '')).slice(0, 2000),
		allowed_mentions: { users: [userId] }, components: edit
	}).catch(error => (console.error(error), null));
	const hello = channels.find((c: Json) => c.type === 0 && c.name === NAMES.introductions);
	const posted = hello && intro ? await discord('POST', `/channels/${hello.id}/messages`, {
		content: fill(M.introPost, { user: `<@${userId}>`, uni: result.uni, intro }).slice(0, 2000),
		allowed_mentions: { parse: [] }, components: edit
	}).catch(error => (console.error(error), null)) : null;
	// remembered so "Edit my intro" can rewrite both
	await rpc('discord_intro_posted', { p_discord_id: userId, p_intro_msg: posted?.id ?? '', p_campus_msg: atCampus?.id ?? '' }).catch(error => console.error(error));

	const values = {
		name: result.first_name ? `, ${result.first_name}` : '', uni: result.uni, campus: `<#${spot.channel}>`, site: M.site,
		people: result.count === 1 ? "you're the first one so far" : `there are ${result.count} of you so far`,
		introductions: mention(channels, NAMES.introductions), announcements: mention(channels, NAMES.announcements)
	};
	// Skipped the intro: the same steps, with "Add an intro" instead of "your intro is up".
	return {
		ok: true, text: fill(intro ? M.placed : M.placedNoIntro, values) + (result.signed ? '' : fill(M.notSigned, values)), channel: spot.channel,
		components: intro ? [] : buttons([`intro:${userId}`, M.introEdit.add, 1])
	};
}

// ---------- Welcome DM: your link and its reach ----------
const rest = async (path: string): Promise<any> => {
	const response = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, { headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}` } });
	if (!response.ok) throw new Error(`${path.split('?')[0]}: ${response.status} ${(await response.text()).slice(0, 300)}`);
	return response.json();
};
/**
 * The words of the welcome DM: when this Discord account's email has a confirmed sign-up, their personal link and
 * its reach (entry_json, the same numbers as under the personal link on the site); otherwise a pointer to the site.
 * No site-wide totals, on purpose (David, 2026-12-05).
 */
async function welcomeText(userId: string, firstName = ''): Promise<string> {
	let mine: Json | null = null;
	const [member] = await rest(`discord_members?select=email&discord_id=eq.${encodeURIComponent(userId)}`).catch(() => []);
	if (member?.email) {
		const [row] = await rest(`signups?select=edit_token&verified_at=not.is.null&email=eq.${encodeURIComponent(member.email)}`).catch(() => []);
		if (row?.edit_token) mine = await rpc('get_interest', { p_token: row.edit_token }).catch(() => null);
	}
	const W = M.welcome;
	const reach = mine?.ref
		? fill(W.reach, {
			url: `${M.site}/?r=${mine.ref}&s=d`, invited: mine.invited ?? 0, // s=d: opened from a Discord DM
			downstream: Math.max(mine.downstream ?? 0, mine.invited ?? 0), chain: Object.keys(mine.chain ?? {}).length
		})
		: fill(W.noLink, { site: M.site });
	return fill(W.body, { name: firstName ? ` ${firstName}` : '', reach, templates: W.templates }).slice(0, 2000);
}
/** Sent once someone is placed; a closed DM or a failed lookup never holds up joining. */
const welcome = (userId: string, firstName = '') =>
	welcomeText(userId, firstName).then(text => dm(userId, text)).catch(error => console.error(error));

/** Runs after the code form is submitted: check the code, hand out roles, say what to do next. */
async function place(interaction: Json): Promise<Json> {
	const user = interaction.member?.user ?? interaction.user;
	const result = await rpc('discord_finish', { p_discord_id: user.id, p_code: typed(interaction, 'code'), p_discord_name: nameOf(interaction) });
	if (result.error) {
		const again = result.error === 'wrong_code' ? buttons(['code', M.enterCode, 1], ['join', M.otherEmail], ['nocode', M.noCode]) : buttons(['join', M.startAgain, 1]);
		return { content: problem(result.error), components: again };
	}
	const done = await settle(interaction.guild_id, interaction.application_id, user.id, result, !!result.team);
	if (done.ok) await welcome(user.id, result.first_name);
	return { content: done.text, components: done.components ?? [] };
}

// ---------- When the code never arrives ----------
const plain = (text: string) => String(text ?? '').replace(/[`*_~|>\\]/g, '').slice(0, 160);

/** "Ask the organizers": put the request in #mod-log for the core team, once. */
async function askTeam(interaction: Json): Promise<Json> {
	const guild: string = interaction.guild_id;
	const user = interaction.member?.user ?? interaction.user;
	const shown = nameOf(interaction);
	const asked = await rpc('discord_request', { p_discord_id: user.id, p_discord_name: shown });
	if (asked.error) return { content: problem(asked.error), components: asked.error === 'no_code' ? buttons(['join', M.startAgain, 1]) : [] };
	if (asked.post) {
		const [roles, channels] = await Promise.all([discord('GET', `/guilds/${guild}/roles`), discord('GET', `/guilds/${guild}/channels`)]);
		const log = channels.find((c: Json) => c.type === 0 && c.name === NAMES.log);
		if (!log) throw new Error(`no #${NAMES.log} channel to put the request in`);
		const team = roles.find((r: Json) => r.name === NAMES.team);
		const text =
			fill(M.request, { team: team ? `<@&${team.id}>` : '', user: `<@${user.id}>`, name: plain(shown), email: plain(asked.email), uni: asked.uni }) +
			(asked.held_by ? fill(M.requestHeld, { other: `<@${asked.held_by}>`, uni: asked.uni }) : '') +
			(asked.intro ? `\n\n${M.requestIntro}\n${quote(asked.intro)}` : '');
		const posted = await discord('POST', `/channels/${log.id}/messages`, {
			content: text.slice(0, 2000),
			allowed_mentions: { roles: team ? [team.id] : [] }, // the core team is pinged; nobody else is
			components: buttons([`approve:${asked.id}`, M.approve, 3], [`decline:${asked.id}`, M.decline, 4])
		});
		await rpc('discord_request_posted', { p_request: asked.id, p_message_id: posted.id });
	}
	return { content: fill(asked.post ? M.requested : M.requestedAgain, { uni: asked.uni }), components: buttons(['code', M.enterCode, 1]) };
}

/** A core team member pressed Approve or Decline in #mod-log. Returns the rewritten request message. */
async function decide(interaction: Json, requestId: string, approve: boolean): Promise<Json | null> {
	const guild: string = interaction.guild_id;
	const bot: string = interaction.application_id;
	const by = interaction.member?.user ?? interaction.user;
	const whisper = (content: string) =>
		discord('POST', `/webhooks/${bot}/${interaction.token}`, { content, flags: EPHEMERAL, allowed_mentions: { parse: [] } }).catch(() => null);

	// #mod-log is only shown to the core team, but the button checks too: the role, or a server admin.
	const roles = await discord('GET', `/guilds/${guild}/roles`);
	const team = roles.find((r: Json) => r.name === NAMES.team);
	const admin = (BigInt(interaction.member?.permissions ?? 0) & 8n) !== 0n;
	if (!admin && !(team && (interaction.member?.roles ?? []).includes(team.id))) {
		await whisper(M.teamOnly);
		return null;
	}

	const was: string = interaction.message?.content ?? '';
	const stamp = (line: string) => ({ content: `${was}\n\n${line}`.slice(0, 2000), components: [] });
	const who = `<@${by.id}>`;
	const result = await rpc('discord_decide', { p_request: Number(requestId), p_by: by.id, p_approve: approve });
	if (result.error) return stamp(M.requestGone);
	if (!approve) {
		await dm(result.discord_id, M.declinedDm);
		return stamp(fill(M.declined, { by: who }));
	}
	if (result.already) return stamp(fill(M.approvedAlready, { by: who }));
	try {
		const done = await settle(guild, bot, result.discord_id, result);
		if (!done.ok) return stamp(fill(M.approvedStuck, { by: who }));
		await dm(result.discord_id, done.text);
		await welcome(result.discord_id, result.first_name);
		return stamp(fill(M.approved, { by: who, campus: `<#${done.channel}>` }));
	} catch (error) {
		console.error(error);
		return stamp(fill(M.approvedStuck, { by: who }));
	}
}

// ---------- Editing an intro ----------
/** The edit form was sent: save the new intro, rewrite both posts, and show the change in #mod-log. */
async function editIntro(interaction: Json): Promise<Json> {
	const guild: string = interaction.guild_id;
	const user = interaction.member?.user ?? interaction.user;
	const saved = await rpc('discord_set_intro', { p_discord_id: user.id, p_intro: typed(interaction, 'intro') });
	if (saved.error) {
		const again = buttons([`intro:${user.id}`, M.introEdit.button, 1]);
		if (saved.error === 'short_organizer_intro') return { content: M.introEdit.shortLead, components: again };
		if (saved.error === 'not_member') return { content: M.introEdit.notMember, components: [] };
		return { content: problem(saved.error), components: again };
	}
	const channels = await discord('GET', `/guilds/${guild}/channels`);
	const intro = quote(saved.intro);
	const hello = channels.find((c: Json) => c.type === 0 && c.name === NAMES.introductions);
	// No intro before (they skipped it): this is their first, so it's posted in #introductions now.
	const first = !String(saved.old ?? '').trim();
	if (hello && saved.intro_msg) {
		await discord('PATCH', `/channels/${hello.id}/messages/${saved.intro_msg}`, {
			content: fill(M.introPost, { user: `<@${user.id}>`, uni: saved.uni, intro }).slice(0, 2000), allowed_mentions: { parse: [] }
		}).catch(error => console.error(error));
	} else if (hello && first) {
		const posted = await discord('POST', `/channels/${hello.id}/messages`, {
			content: fill(M.introPost, { user: `<@${user.id}>`, uni: saved.uni, intro }).slice(0, 2000),
			allowed_mentions: { parse: [] }, components: editButton(user.id)
		}).catch(error => (console.error(error), null));
		if (posted) await rpc('discord_intro_posted', { p_discord_id: user.id, p_intro_msg: posted.id, p_campus_msg: saved.campus_msg ?? '' }).catch(error => console.error(error));
	}
	const spot = saved.campus_msg ? await rpc('discord_uni', { p_dom: saved.dom, p_uni: saved.uni }).catch(() => null) : null;
	if (spot?.channel_id) {
		// keep the "just joined" line above the intro as it was, and swap only the intro
		const path = `/channels/${spot.channel_id}/messages/${saved.campus_msg}`;
		const was = await discord('GET', path).catch(() => null);
		if (was) {
			const text = String(was.content ?? '');
			const cut = text.indexOf('\n> ');
			const head = (cut >= 0 ? text.slice(0, cut) : text).replace(/\n+$/, '').replace(/, so there are \d+ of you now\./, '.'); // older posts had a count
			// a first intro also gets the "Edit my intro" button, which the bare "just joined" post didn't have
			await discord('PATCH', path, { content: `${head}\n${intro}`.slice(0, 2000), allowed_mentions: { parse: [] }, ...(first ? { components: editButton(user.id) } : {}) }).catch(error => console.error(error));
		}
	}
	const log = channels.find((c: Json) => c.type === 0 && c.name === NAMES.log);
	if (log) {
		await discord('POST', `/channels/${log.id}/messages`, {
			content: fill(M.introEdit.log, { user: `<@${user.id}>`, old: quote(saved.old) || '> (empty)', new: intro }).slice(0, 2000), allowed_mentions: { parse: [] }
		}).catch(error => console.error(error));
	}
	return { content: fill(first ? M.introEdit.added : M.introEdit.saved, { introductions: mention(channels, NAMES.introductions) }), components: [] };
}

// ---------- Switching between Organizer and Member ----------
/** "Switch to organizer" / "Switch to member": the role here, and (database trigger) their sign-up on the site. */
async function switchRole(interaction: Json, lead: boolean): Promise<Json> {
	const guild: string = interaction.guild_id;
	const user = interaction.member?.user ?? interaction.user;
	const saved = await rpc('discord_set_lead', { p_discord_id: user.id, p_lead: lead });
	if (saved.error) return { content: M.introEdit.notMember, components: [] };
	const roles = await discord('GET', `/guilds/${guild}/roles`);
	const organizer = roles.find((r: Json) => r.name === NAMES.organizer);
	if (organizer) await discord(lead ? 'PUT' : 'DELETE', `/guilds/${guild}/members/${user.id}/roles/${organizer.id}`);
	const S = M.roleSwitch;
	return {
		content: (lead ? S.nowLead : S.nowMember) + (saved.signed ? ` ${S.site}` : ''),
		components: lead ? buttons(['guide', M.start.guide]) : []
	};
}

/** The site's "I'd like to help organize" changed: bring the Organizer role in line for everyone waiting. */
async function syncRoles(): Promise<Response> {
	const waiting: Json[] = await rpc('discord_claim_roles', {});
	if (!waiting.length) return Response.json({ done: 0 });
	const guild = Deno.env.get('DISCORD_GUILD_ID') ?? (await discord('GET', '/users/@me/guilds'))[0]?.id;
	const organizer = (await discord('GET', `/guilds/${guild}/roles`)).find((r: Json) => r.name === NAMES.organizer);
	if (!organizer) throw new Error(`no ${NAMES.organizer} role`);
	let done = 0;
	for (const { discord_id, lead } of waiting) {
		// someone who has left the server answers 404: nothing to do
		await discord(lead ? 'PUT' : 'DELETE', `/guilds/${guild}/members/${discord_id}/roles/${organizer.id}`).then(() => done++, error => console.error(error));
	}
	return Response.json({ done });
}

// ---------- "Get edit access" to the university's folder ----------
/** The confirmed university and email of whoever pressed, if the button is in their own campus channel. */
async function folderFor(interaction: Json): Promise<{ email: string; uni: string } | { problem: string }> {
	const user = interaction.member?.user ?? interaction.user;
	const response = await fetch(`${SUPABASE_URL}/rest/v1/discord_members?select=email,uni,dom&discord_id=eq.${encodeURIComponent(user.id)}`, {
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}` }
	});
	if (!response.ok) throw new Error(`discord_members: ${response.status}`);
	const member = (await response.json())[0];
	if (!member) return { problem: fill(M.facultyAccess.notMember, { start: `#${NAMES.start}` }) };
	// The core team sees every campus channel, but only someone's own university's folder is theirs to open this way.
	const spot = await rpc('discord_uni', { p_dom: member.dom, p_uni: member.uni });
	if (!spot?.channel_id || spot.channel_id !== interaction.channel_id) return { problem: fill(M.facultyAccess.elsewhere, { uni: `<#${interaction.channel_id}>` }) };
	return { email: String(member.email), uni: String(member.uni) };
}

/** "Post the button" in #mod-log: puts "Get edit access" in that campus channel, once. Only for the core team. */
async function postFolderButton(interaction: Json, channel: string): Promise<Json | null> {
	const roles = await discord('GET', `/guilds/${interaction.guild_id}/roles`);
	const team = roles.find((r: Json) => r.name === NAMES.team);
	const admin = (BigInt(interaction.member?.permissions ?? 0) & 8n) !== 0n;
	if (!admin && !(team && (interaction.member?.roles ?? []).includes(team.id))) return null;
	const was = String(interaction.message?.content ?? '');
	const uni = was.match(/\*\*(.+?)\*\*/)?.[1]; // the message names the university first, in bold
	if (!uni) throw new Error('no university in the #mod-log message');
	await discord('POST', `/channels/${channel}/messages`, {
		content: fill(M.facultyAccess.post, { uni }).slice(0, 2000), allowed_mentions: { parse: [] }, components: buttons(['folder', M.facultyAccess.button])
	});
	const by = interaction.member?.user ?? interaction.user;
	return { content: `${was}\n\n${fill(M.facultyAccess.posted, { by: `<@${by.id}>` })}`.slice(0, 2000), components: [] };
}

/** First press: say what sharing means. Nothing is shared until they agree. Only they see this. */
async function askFolder(interaction: Json): Promise<Json> {
	const found = await folderFor(interaction);
	if ('problem' in found) return { content: found.problem, components: [] };
	return { content: fill(M.facultyAccess.ask, { email: found.email }), components: buttons(['folder:yes', M.facultyAccess.yes, 1]) };
}

async function shareFolder(interaction: Json): Promise<Json> {
	const found = await folderFor(interaction);
	if ('problem' in found) return { content: found.problem, components: [] };
	const again = { content: M.facultyAccess.failed, components: buttons(['folder:yes', M.facultyAccess.yes, 1]) };
	if (!SHEETS_URL || !SHEETS_KEY) return again;
	const share = { uni: found.uni, email: found.email };
	let answer = await sheets(share).catch(error => (console.error(error), null));
	// No folder yet (it couldn't be made when the channel was): make it, then share it.
	if (answer?.error === 'folder') answer = await sheets({ uni: found.uni }).then(() => sheets(share)).catch(error => (console.error(error), null));
	const folder = String(answer?.folder ?? '');
	if (answer?.shared !== true || !/^https:\/\/drive\.google\.com\//.test(folder)) {
		console.error(`folder for ${found.uni}: ${String(answer?.error ?? 'no answer').slice(0, 200)}`); // never the address
		return again;
	}
	return { content: fill(M.facultyAccess.done, { uni: found.uni, email: found.email, folder: `<${folder}>` }), components: [] };
}

// ---------- Tickets ----------
/**
 * "Open a ticket" in #tickets: a private thread that only the sender and the core team can see. The sender is added by
 * the bot; the core team is added by the role mention in the first message, and pinged. #mod-log gets a link too.
 */
async function openTicket(interaction: Json): Promise<Json> {
	const guild: string = interaction.guild_id;
	const user = interaction.member?.user ?? interaction.user;
	const [roles, channels] = await Promise.all([discord('GET', `/guilds/${guild}/roles`), discord('GET', `/guilds/${guild}/channels`)]);
	const home = channels.find((c: Json) => c.type === 0 && c.name === NAMES.tickets);
	if (!home) throw new Error(`no #${NAMES.tickets} channel`);
	const team = roles.find((r: Json) => r.name === NAMES.team);
	const thread = await discord('POST', `/channels/${home.id}/threads`, {
		name: `Ticket: ${plain(nameOf(interaction)) || 'someone'}`.slice(0, 100), type: 12, invitable: false, auto_archive_duration: 10080
	});
	await discord('PUT', `/channels/${thread.id}/thread-members/${user.id}`);
	// The core team by name too, in case the role mention alone does not let them in.
	const teamIds: string[] = await rpc('discord_team_ids', {}).catch(() => []);
	await Promise.all(teamIds.filter(t => t !== user.id).map(t => discord('PUT', `/channels/${thread.id}/thread-members/${t}`).catch(() => null)));
	await discord('POST', `/channels/${thread.id}/messages`, {
		content: fill(M.tickets.post, { team: team ? `<@&${team.id}>` : '', user: `<@${user.id}>`, text: quote(typed(interaction, 'text')) }).slice(0, 2000),
		allowed_mentions: { users: [user.id], roles: team ? [team.id] : [] }
	});
	const log = channels.find((c: Json) => c.type === 0 && c.name === NAMES.log);
	if (log) await discord('POST', `/channels/${log.id}/messages`, { content: fill(M.tickets.log, { user: `<@${user.id}>`, thread: `<#${thread.id}>` }), allowed_mentions: { parse: [] } }).catch(() => null);
	return { content: fill(M.tickets.opened, { thread: `<#${thread.id}>` }), components: [] };
}

// ---------- Demo of the nudge for the core team (demo:...): the same forms and replies, nothing saved or sent ----------
const DEMO = '\n\n-# Example only: nothing was saved and no email was sent.';
async function demo(interaction: Json, id: string): Promise<Response> {
	const skip = id.endsWith(':skip');
	const tag = skip ? 'skip' : 'member';
	const email = { custom_id: 'email', label: 'Your university email', placeholder: 'you@university.edu', min_length: 6, max_length: 160 };
	if (id === 'demo:member') return modal('demo:email:member', M.start.joinMember, email, { custom_id: 'intro', style: 2, label: M.introLabel, placeholder: M.introPlaceholder, min_length: 20, max_length: 1000 });
	if (id === 'demo:skip') return modal('demo:email:skip', M.nudge.skipTitle, email);
	if (id.startsWith('demo:email:')) {
		const typedEmail = typed(interaction, 'email').trim();
		const uni = await within(1500, rpc('lookup_uni', { p_email: typedEmail }), null);
		if (!uni?.name) return reply({ content: problem('not_university') + DEMO, components: buttons([`demo:${tag}`, M.startAgain, 1]) });
		return reply({ content: fill(M.codeSent, { email: typedEmail, uni: uni.name }) + DEMO + ' Type any 6 digits next.', components: buttons([`demo:code:${tag}`, M.enterCode, 1]) });
	}
	if (id.startsWith('demo:code:')) return modal(`demo:verify:${tag}`, 'Enter your code', { custom_id: 'code', label: 'The 6-digit code we emailed you', placeholder: '123456', min_length: 6, max_length: 12 });
	if (id.startsWith('demo:verify:')) {
		const values = {
			name: '', uni: 'your university', campus: '#your-university', site: M.site, people: 'there are 5 of you so far',
			introductions: `#${NAMES.introductions}`, announcements: `#${NAMES.announcements}`
		};
		return reply({ content: fill(skip ? M.placedNoIntro : M.placed, values) + DEMO, components: skip ? buttons(['demo:add', M.introEdit.add, 1]) : [] });
	}
	if (id === 'demo:add') return modal('demo:introedit', M.introEdit.title, { custom_id: 'intro', style: 2, label: M.introLabel, placeholder: M.introPlaceholder, min_length: 20, max_length: 1000 });
	if (id === 'demo:introedit') return reply({ content: fill(M.introEdit.added, { introductions: `#${NAMES.introductions}` }) + DEMO });
	return reply({ content: problem('other') });
}

/** A promise's value, or `fallback` if it takes longer than `ms` or fails. */
const within = <T>(ms: number, promise: Promise<T>, fallback: T): Promise<T> =>
	Promise.race([promise.catch(() => fallback), new Promise<T>(done => setTimeout(() => done(fallback), ms))]);

// ---------- The endpoint ----------
// Discord allows three seconds for the first answer. Each answer's time is logged (Edge Functions > discord > Logs),
// so a slow one can be found.
Deno.serve(async request => {
	const started = performance.now();
	const response = await answer(request);
	if (request.method === 'POST') console.log(`answered ${response.status} in ${Math.round(performance.now() - started)} ms`);
	return response;
});

async function answer(request: Request): Promise<Response> {
	if (request.method !== 'POST') return new Response('Our Futures First Discord bot', { status: 200 });
	// The database's poke after a change on the site (signups_lead_to_discord). It carries nothing.
	if (new URL(request.url).pathname.replace(/\/+$/, '').endsWith('/roles')) {
		return syncRoles().catch(error => (console.error(error), new Response('failed', { status: 500 })));
	}
	const body = await request.text();
	if (!(await fromDiscord(request, body))) return new Response('Bad signature', { status: 401 });
	const interaction: Json = JSON.parse(body);

	if (interaction.type === 1) return Response.json({ type: 1 }); // Discord checking the address works
	const id: string = interaction.data?.custom_id ?? '';
	const user = interaction.member?.user ?? interaction.user;
	// "Turn off these messages" under a milestone DM (discord-milestones function): pressed in a DM, so no server.
	if (interaction.type === 3 && id === 'dm-off' && user?.id) {
		try {
			await rpc('discord_dm_optout', { p_discord_id: user.id });
		} catch (error) {
			console.error(error);
			return reply({ content: problem('other') });
		}
		const was = String(interaction.message?.content ?? '');
		return Response.json({ type: 7, data: { content: `${was}\n\n-# ${M.dmOff}`.slice(0, 2000), components: [], allowed_mentions: { parse: [] } } });
	}
	if (!user?.id) return reply({ content: 'This only works inside the Our Futures First server.' });
	// The nudge demo: nothing is saved, so it needs no server and touches no one's membership.
	if (id.startsWith('demo:') && (interaction.type === 3 || interaction.type === 5)) {
		try {
			return await demo(interaction, id);
		} catch (error) {
			console.error(error);
			return reply({ content: problem('other') });
		}
	}
	// Pressed in a DM (the nudge's buttons, and every step after them): no server comes with it, so use ours.
	// Approve and Decline check the core team role, which a DM can't show, so they still only work in the server.
	if (!interaction.guild_id) {
		if (/^(approve|decline):/.test(id)) return reply({ content: M.teamOnly });
		try {
			interaction.guild_id = await homeGuild();
		} catch (error) {
			console.error(error);
			return reply({ content: problem('other') });
		}
	}

	try {
		if (interaction.type === 3) {
			// A button.
			// A form has to be the first answer, so it cannot wait long for last time's answers: after a second it opens empty.
			// "Join as an organizer" / "Join as a member" open the form; a plain "join" (starting over) asks which first.
			if (id === 'join') return reply({ content: M.start.which, components: joinButtons() });
			// Already in: offer the switch instead of the form (nothing is posted again).
			if (id === 'join:lead' || id === 'join:member') {
				const [status, draft] = await within(1000, Promise.all([rpc('discord_status', { p_discord_id: user.id }), rpc('discord_draft', { p_discord_id: user.id })]), [{}, {}]);
				if (status?.member) return reply(switchMessage(!!status.lead, id === 'join:lead'));
				return emailModal(id === 'join:lead', draft);
			}
			// "Use a different email" under the switch: the join form, as before.
			if (id === 'rejoin:lead' || id === 'rejoin:member') return emailModal(id === 'rejoin:lead', await within(1000, rpc('discord_draft', { p_discord_id: user.id }), {}));
			if (id === 'role:lead' || id === 'role:member') return later(interaction, () => switchRole(interaction, id === 'role:lead'), true);
			// "Skip the intro for now" (nudge DM): someone who got in since is offered the switch instead, like the Join buttons.
			if (id === 'join:skip') {
				const [status, draft] = await within(1000, Promise.all([rpc('discord_status', { p_discord_id: user.id }), rpc('discord_draft', { p_discord_id: user.id })]), [{}, {}]);
				if (status?.member) return reply(switchMessage(!!status.lead, false));
				return skipModal(draft);
			}
			if (id === 'code') return codeModal();
			if (id === 'guide') return reply({ content: fill(M.guide, { site: M.site, announcements: `#${NAMES.announcements}` }) });
			if (id === 'nocode') return reply({ content: M.noCodeHelp, components: buttons(['request', M.askTeam, 1], ['code', M.enterCode]) });
			if (id === 'request') return later(interaction, () => askTeam(interaction));
			if (id === 'ticket') return ticketModal();
			if (id === 'folder') return later(interaction, () => askFolder(interaction));
			if (id === 'folder:yes') return later(interaction, () => shareFolder(interaction), true);
			// "Edit my intro": only for the person whose intro it is. The form opens with their current intro.
			const mine = id.match(/^intro:(\d+)$/);
			if (mine) {
				if (mine[1] !== user.id) return reply({ content: M.introEdit.notYours });
				return introModal(await within(1000, rpc('discord_intro', { p_discord_id: user.id }), {}));
			}
			const post = id.match(/^postfolder:(\d+)$/);
			if (post) return later(interaction, () => postFolderButton(interaction, post[1]), true);
			const verdict = id.match(/^(approve|decline):(\d+)$/);
			if (verdict) return later(interaction, () => decide(interaction, verdict[2], verdict[1] === 'approve'), true);
		}
		if (interaction.type === 5 && (id === 'email' || id.startsWith('email:'))) {
			const skip = id === 'email:skip';
			const lead = skip ? false : leadOf(id);
			// The email form: send the code.
			// Answered at once ("thinking"), and filled in once the database has recorded the address and queued the email.
			const email = typed(interaction, 'email').trim();
			return later(interaction, async () => {
				const sent = await rpc('discord_start', { p_discord_id: user.id, p_email: email, p_intro: typed(interaction, 'intro'), ...(lead === null ? {} : { p_lead: lead }), ...(skip ? { p_skip: true } : {}) });
				// Mail is off: the address is on record all the same, so the organizers can be asked straight away.
				if (sent.error === 'mail_off') return { content: problem(sent.error), components: buttons(['request', M.askTeam, 1]) };
				const over = skip ? 'join:skip' : 'join' + tagOf(lead);
				if (sent.error) return { content: problem(sent.error), components: buttons([over, M.startAgain, 1]) };
				return { content: fill(M.codeSent, { email, uni: sent.uni }), components: buttons(['code', M.enterCode, 1], [over, M.otherEmail], ['nocode', M.noCode]) };
			});
		}
		// The code form: answer at once ("thinking"), then do the placing and fill the answer in.
		if (interaction.type === 5 && id === 'verify') return later(interaction, () => place(interaction));
		if (interaction.type === 5 && id === 'ticket') return later(interaction, () => openTicket(interaction));
		if (interaction.type === 5 && id === 'introedit') return later(interaction, () => editIntro(interaction));
	} catch (error) {
		console.error(error);
		return reply({ content: problem('other') });
	}
	return reply({ content: problem('other') });
}
