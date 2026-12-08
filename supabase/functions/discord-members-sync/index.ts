// Keeps the admin page's "Discord members over time" chart fed. Discord only says when someone joined the server in
// its member list, and the bot hears no "someone joined" event, so every hour (pg_cron `discord-members-sync`,
// migration discord_members_chart) this reads the list and stores id + join time in discord_server_members. It also
// notes any @everyone or role ping in #announcements and #start-here (the two channels unverified people can read)
// as a mark on the chart. It reads Discord and writes those two tables, nothing else: no messages, no DMs.
//
// The request carries nothing, so calling it can only do that same sync: no login is asked for (verify JWT off).
// Secrets: DISCORD_BOT_TOKEN (shared with the discord function). Needs the bot's Server Members Intent.

const API = Deno.env.get('DISCORD_API') ?? 'https://discord.com/api/v10';
const TOKEN = Deno.env.get('DISCORD_BOT_TOKEN') ?? '';
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const WATCHED = ['announcements', 'start-here'];

async function discord(path: string, tries = 3): Promise<any> {
	const response = await fetch(API + path, { headers: { authorization: `Bot ${TOKEN}` } });
	if (response.status === 429 && tries > 1) {
		const wait = Math.min(5, Number((await response.json().catch(() => ({}))).retry_after ?? 1));
		await new Promise(done => setTimeout(done, wait * 1000));
		return discord(path, tries - 1);
	}
	if (!response.ok) throw new Error(`Discord GET ${path}: ${response.status} ${(await response.text()).slice(0, 300)}`);
	return response.json();
}

Deno.serve(async () => {
	try {
		const guild = Deno.env.get('DISCORD_GUILD_ID') ?? (await discord('/users/@me/guilds'))[0]?.id;
		const members: { id: string; joined: string }[] = [];
		for (let after = '0'; ; ) {
			const page = await discord(`/guilds/${guild}/members?limit=1000&after=${after}`);
			for (const m of page) if (!m.user?.bot && m.joined_at) members.push({ id: m.user.id, joined: m.joined_at });
			if (page.length < 1000) break;
			after = page[page.length - 1].user.id;
		}
		const pings: { key: string; at: string; reach: boolean; note: string }[] = [];
		const channels = (await discord(`/guilds/${guild}/channels`)).filter((c: any) => WATCHED.includes(c.name));
		for (const channel of channels) {
			for (const m of await discord(`/channels/${channel.id}/messages?limit=50`)) {
				if (m.mention_everyone) pings.push({ key: m.id, at: m.timestamp, reach: true, note: `@everyone in #${channel.name}.` });
				else if ((m.mention_roles ?? []).length) pings.push({ key: m.id, at: m.timestamp, reach: false, note: `Role ping in #${channel.name}.` });
			}
		}
		const saved = await fetch(`${SUPABASE_URL}/rest/v1/rpc/discord_sync_members`, {
			method: 'POST',
			headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
			body: JSON.stringify({ p_members: members, p_pings: pings })
		});
		if (!saved.ok) throw new Error(`discord_sync_members: ${saved.status} ${(await saved.text()).slice(0, 300)}`);
		return Response.json({ members: members.length, pings: pings.length });
	} catch (error) {
		console.error(error);
		return Response.json({ error: String(error) }, { status: 500 });
	}
});
