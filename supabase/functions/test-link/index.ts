// Test addresses (0@david.test to 999@april.test) can't receive mail, so the page doesn't use Supabase's own email
// sign-in for them. It calls this instead: we make the same one-time token with Supabase's admin API and hand it to
// the database function send_test_link(), which emails the link to that domain's test inbox (test_inboxes).
// Real addresses are never accepted here. Called by the page with its publishable key, so JWT checks are off
// ([functions.test-link] in config.toml); the address pattern, the allowed sites and a rate limit are the checks.
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const SITES = /^(https:\/\/ourfuturesfirst\.org|http:\/\/(localhost|127\.0\.0\.1):[0-9]{2,5})$/;
const TEST = /^(0|[1-9][0-9]{0,2})@(david|april)\.test$/;

Deno.serve(async request => {
	const origin = request.headers.get('origin') ?? '';
	const cors = SITES.test(origin)
		? { 'access-control-allow-origin': origin, 'access-control-allow-headers': 'content-type, apikey, authorization', 'access-control-allow-methods': 'POST, OPTIONS', vary: 'origin' }
		: {};
	const answer = (status: number, body: unknown) => Response.json(body, { status, headers: cors });
	if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
	if (request.method !== 'POST') return new Response('Our Futures First test sign-in', { status: 200 });
	if (!SITES.test(origin)) return answer(403, { error: 'site' });

	const input = await request.json().catch(() => ({}));
	const email = String(input.email ?? '').trim().toLowerCase();
	if (!TEST.test(email)) return answer(400, { error: 'not_test' });

	const made = await fetch(`${SUPABASE_URL}/auth/v1/admin/generate_link`, {
		method: 'POST',
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
		body: JSON.stringify({ type: 'magiclink', email })
	});
	const link = made.ok ? await made.json() : null;
	const hash = link?.hashed_token ?? link?.properties?.hashed_token;
	if (!hash) return answer(502, { error: 'link' });

	const sent = await fetch(`${SUPABASE_URL}/rest/v1/rpc/send_test_link`, {
		method: 'POST',
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
		body: JSON.stringify({ p_email: email, p_hash: hash, p_site: origin, p_signin: !!input.signin })
	});
	const text = await sent.text();
	if (!sent.ok && /slow_down/.test(text)) return answer(429, { error: 'slow_down' });
	const ok = sent.ok && text.trim() === 'true';
	return ok === true ? answer(200, { ok: true }) : answer(500, { error: 'send' });
});
