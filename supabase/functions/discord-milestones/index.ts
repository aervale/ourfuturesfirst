// Since the letter's release (2026-12-09 3 PM Eastern) the bot's updates count signatures and go in #signatures:
// a university's first signature, a university crossing 5, 10, 20, 50, 100, ... signatures (also in its private
// campus channel, with its top 3 sharers), and how many signed (3:30, 4, 5, 6, 8, 10 PM and 12 AM on release day,
// then 12 PM, 6 PM, 12 AM Eastern). Rows come from claim_sig_updates (migration signature_milestones).
// The old #updates channel was renamed #interest and moved to the Archive category; anything still waiting from
// before the release goes there (found by id, never made again).
//
// Before the release it posted in #updates: a new university's first sign-up, a university crossing 5, 10, 20, 50, 100, ...
// confirmed sign-ups (also in its private campus channel, with the university's top 3 sharers), and how many people
// signed up in the last 24 hours (12 PM, 6 PM, 12 AM Eastern). Also DMs anyone whose link's downstream crosses the
// same thresholds, unless they turned these off.
//
// The database records each one (migration uni_milestones) and calls this function with an empty body. It takes
// everything not yet posted (claim_updates, which marks it posted at the same time) and posts it. The request
// carries nothing, so calling it can only post what is already waiting: no login is asked for.
//
// Secrets: DISCORD_BOT_TOKEN (shared with the discord function). Wording is MESSAGES below.

const API = Deno.env.get('DISCORD_API') ?? 'https://discord.com/api/v10';
const TOKEN = Deno.env.get('DISCORD_BOT_TOKEN') ?? '';
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const SITE = 'https://ourfuturesfirst.org';
const INTEREST_ID = '1578908863359619102'; // was #updates until the release
const SIGNATURES = 'signatures';

const MESSAGES = {
	milestone: '{uni} just hit **{n}** people!',
	newUni: 'First sign-up from {uni}! We\'ve now reached **{unis}** universities.',
	campus: 'We just hit **{n}** people from {uni}! Keep sending your personal sharing links to your friends and communities.',
	top: '**Top sharers**',
	sharer: '{rank}. {name}: **{same}** at {uni}, **{other}** at other universities',
	recap: '**{n}** new {people} in the last 24 hours!',
	recapUnis: '**{n}** new {people} and **{unis}** new {universities} in the last 24 hours!',
	link: 'Hey{name}, **{n}** people have now signed up through your link, counting everyone who joined from the people you brought in too! Thanks for spreading the word, and keep sending it to your friends and communities. To see your exact reach, see here: {url}. Thank you again for your time and energy!',
	dmOff: 'Turn off these messages',
	sigMilestone: '{uni} just hit **{n}** signatures!',
	sigNewUni: 'First signature from {uni}! We\'ve now reached **{unis}** universities.',
	sigCampus: 'We just hit **{n}** signatures from {uni}! Keep sending your personal sharing links to your friends and communities.',
	// Release day, counted since 3 PM: {span} is "past 30 minutes", "past hour", "past 2 hours", ...
	sigSince: '**{n}** {signatures} from **{unis}** {universities} in the {span}!',
	sigRecap: '**{n}** new {signatures} in the last 24 hours!',
	sigRecapUnis: '**{n}** new {signatures} and **{unis}** new {universities} in the last 24 hours!',
	// One time at go-live, in campus channels whose university has at least 2 confirmed sign-ups, with an
	// @everyone ping (not sent by this function; campus posts now ping the university's role instead).
	kickoff: 'From now on, we\'ll post here whenever {uni} hits a student-count milestone. We\'re currently at **{n}** {people}. Keep sending your personal sharing link to your friends and communities!',
	topic: 'Milestones and new signatures, posted by the bot. Reply in a thread.'
};

type Json = Record<string, any>;
const fill = (text: string, values: Json) => text.replace(/\{(\w+)\}/g, (all, name) => (name in values ? String(values[name]) : all));
const plain = (text: string) => String(text).replace(/[\\*_~`|]/g, c => "\\" + c);
const number = (n: number) => Number(n).toLocaleString('en-US');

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

async function claim(fn = 'claim_updates'): Promise<Json[]> {
	const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
		method: 'POST',
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
		body: '{}'
	});
	if (!response.ok) throw new Error(`${fn}: ${response.status} ${(await response.text()).slice(0, 300)}`);
	return response.json();
}

// Campus posts ping the university's own role (everyone from that university who confirmed their email), never
// @everyone (David 12-07); #updates never pings. Without a role, the post goes out with no ping.
const post = (channel: string, content: string, role: string | null = null, users: string[] = []) =>
	discord('POST', `/channels/${channel}/messages`, { content: (role ? `<@&${role}> ` : '') + content, allowed_mentions: { parse: [], roles: role ? [role] : [], users } });

/** The university's Discord role (made with its campus channel; discord_unis). */
async function uniRole(dom: string): Promise<string | null> {
	const response = await fetch(`${SUPABASE_URL}/rest/v1/discord_unis?select=role_id&dom=eq.${encodeURIComponent(dom)}`, {
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}` }
	});
	if (!response.ok) { console.error(`discord_unis: ${response.status}`); return null; }
	return (await response.json())[0]?.role_id ?? null;
}

/** A milestone DM (no link preview) with its "Turn off these messages" button (handled by the discord function: dm-off). */
const dm = (userId: string, content: string) =>
	discord('POST', '/users/@me/channels', { recipient_id: userId })
		.then(channel => discord('POST', `/channels/${channel.id}/messages`, {
			content, allowed_mentions: { parse: [] }, flags: 4, // no link preview (David 12-06)
			components: [{ type: 1, components: [{ type: 2, style: 2, label: MESSAGES.dmOff, custom_id: 'dm-off' }] }]
		}))
		.catch(error => console.error(error)); // closed DMs: nothing lost

/** #signatures (made once by hand on release day, with #updates' permissions). */
async function signaturesChannel(): Promise<string | null> {
	const [guild] = await discord('GET', '/users/@me/guilds');
	const channels: Json[] = await discord('GET', `/guilds/${guild.id}/channels`);
	return channels.find(c => c.type === 0 && c.name === SIGNATURES)?.id ?? null;
}

/** The campus post, with the top 3 sharers when anyone's link has brought someone in. */
function campusText(item: Json, lead = MESSAGES.campus): string {
	const values = { uni: item.uni, n: number(item.n) };
	const top: Json[] = item.top ?? [];
	if (!top.length) return fill(lead, values);
	// Sharers in the Discord are mentioned, the rest named by first name (David 12-05).
	const lines = top.map((t, i) => fill(MESSAGES.sharer, { rank: i + 1, name: t.discord_id ? `<@${t.discord_id}>` : plain(t.name), uni: item.uni, same: number(t.same), other: number(t.other) }));
	return [fill(lead, values), '', MESSAGES.top, ...lines].join('\n');
}

/** The 24-hour post. (No top sharers in #updates for now, David 12-05: those are only in campus channels.) */
function recapText(item: Json): string {
	return fill(item.unis ? MESSAGES.recapUnis : MESSAGES.recap, {
		n: number(item.n), people: item.n === 1 ? 'person' : 'people', unis: number(item.unis), universities: item.unis === 1 ? 'university' : 'universities'
	});
}

/** A signatures recap: counted since the release on release day, then over 24 hours. */
function sigRecapText(item: Json): string {
	const words = { n: number(item.n), signatures: item.n === 1 ? 'signature' : 'signatures', unis: number(item.unis), universities: item.unis === 1 ? 'university' : 'universities', span: item.span };
	return fill(item.span !== 'last 24 hours' ? MESSAGES.sigSince : item.unis ? MESSAGES.sigRecapUnis : MESSAGES.sigRecap, words);
}

Deno.serve(async () => {
	try {
		// Signatures: until migration signature_milestones is live, claim_sig_updates doesn't exist and nothing is taken.
		const sigs = await claim('claim_sig_updates').catch(error => { console.error(error); return [] as Json[]; });
		const due = [...await claim(), ...sigs];
		if (!due.length) return new Response('nothing to post');
		const updates = INTEREST_ID;
		const signatures = sigs.length ? await signaturesChannel() : null;
		// Recaps first, then milestones from the smallest up, then DMs.
		const order: Json = { recap: 0, sigrecap: 0, milestone: 1, sig: 1, link: 2 };
		due.sort((a, b) => order[a.kind] - order[b.kind] || a.n - b.n);
		for (const item of due) {
			if (item.kind === 'sig' || item.kind === 'sigrecap') {
				const text = item.kind === 'sigrecap' ? sigRecapText(item)
					: item.n === 1 ? fill(MESSAGES.sigNewUni, { uni: item.uni, unis: number(item.unis) }) : fill(MESSAGES.sigMilestone, { uni: item.uni, n: number(item.n) });
				if (signatures) await post(signatures, text).catch(error => console.error(error));
				if (item.kind === 'sig' && item.n > 1 && item.channel_id) await post(item.channel_id, campusText(item, MESSAGES.sigCampus), await uniRole(item.dom), (item.top ?? []).map((t: Json) => t.discord_id).filter(Boolean)).catch(error => console.error(error));
				continue;
			}
			if (item.kind === 'link') {
				if (item.discord_id && item.ref) await dm(item.discord_id, fill(MESSAGES.link, {
					name: item.first_name ? ` ${item.first_name}` : '', n: number(item.n), url: `${SITE}/?r=${item.ref}&s=d`
				}));
				continue;
			}
			const values = { uni: item.uni, n: number(item.n) };
			const text = item.kind === 'recap' ? recapText(item)
				: item.n === 1 ? fill(MESSAGES.newUni, { uni: item.uni, unis: number(item.unis) }) : fill(MESSAGES.milestone, values);
			if (updates) {
				await post(updates, text).catch(error => console.error(error));
			}
			if (item.kind === 'milestone' && item.n > 1 && item.channel_id) await post(item.channel_id, campusText(item), await uniRole(item.dom), (item.top ?? []).map((t: Json) => t.discord_id).filter(Boolean)).catch(error => console.error(error));
		}
		return new Response(`posted ${due.length}`);
	} catch (error) {
		console.error(error);
		return new Response('failed', { status: 500 });
	}
});
