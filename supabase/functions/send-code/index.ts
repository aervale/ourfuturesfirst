// The six-digit confirmation code (and the sign-in code, with `signin: true`): the page sends the sign-up's edit token and a Cloudflare Turnstile answer here.
// The answer is checked with Cloudflare first (so bots are stopped before any email goes out), and only then is the
// database asked to make and email the code (send_confirm_code, which only this function may call).
// Called by the page with its publishable key, so JWT checks are off ([functions.send-code] in config.toml).
// Needs the Turnstile secret key as the function secret TURNSTILE_SECRET; without it nothing is sent.
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const TURNSTILE_SECRET = Deno.env.get('TURNSTILE_SECRET') ?? '';
const SITES = /^(https:\/\/ourfuturesfirst\.org|http:\/\/(localhost|127\.0\.0\.1):[0-9]{2,5})$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

Deno.serve(async request => {
	const origin = request.headers.get('origin') ?? '';
	const cors = SITES.test(origin)
		? { 'access-control-allow-origin': origin, 'access-control-allow-headers': 'content-type, apikey, authorization', 'access-control-allow-methods': 'POST, OPTIONS', vary: 'origin' }
		: {};
	const answer = (status: number, body: unknown) => Response.json(body, { status, headers: cors });
	if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
	if (request.method !== 'POST') return new Response('Our Futures First confirmation code', { status: 200 });
	if (!SITES.test(origin)) return answer(403, { error: 'site' });
	if (!TURNSTILE_SECRET) return answer(500, { error: 'captcha_off' });

	const input = await request.json().catch(() => ({}));
	const token = String(input.token ?? '');
	const captcha = String(input.captcha ?? '');
	// `signin: true`: a sign-in code for an email address (send_signin_code) rather than a confirmation code for a token
	const email = String(input.email ?? '').trim().toLowerCase();
	if (input.signin ? !EMAIL.test(email) : !UUID.test(token)) return answer(400, { error: 'bad_request' });
	if (!captcha) return answer(400, { error: 'bad_request' });

	// the bot check: Cloudflare says whether this answer is real, fresh and unused
	const form = new FormData();
	form.append('secret', TURNSTILE_SECRET);
	form.append('response', captcha);
	const ip = request.headers.get('cf-connecting-ip') ?? (request.headers.get('x-forwarded-for') ?? '').split(',')[0].trim();
	if (ip) form.append('remoteip', ip);
	const check = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', { method: 'POST', body: form })
		.then(r => r.json()).catch(() => null);
	// Cloudflare's reason goes back with the refusal and into the function's logs: "invalid-input-secret" means
	// TURNSTILE_SECRET is wrong; "invalid-input-response" or "timeout-or-duplicate" mean the page's answer was bad or reused
	if (!check?.success) {
		const codes = check?.['error-codes'] ?? ['no-answer-from-cloudflare'];
		console.log('turnstile refused', JSON.stringify(codes));
		return answer(403, { error: 'captcha', codes });
	}

	// `support: true`: the token is a faculty or staff supporter's (send_support_code), not a sign-up's
	const rpc = input.signin ? 'send_signin_code' : input.support ? 'send_support_code' : 'send_confirm_code';
	const sent = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${rpc}`, {
		method: 'POST',
		headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
		body: JSON.stringify(input.signin ? { p_email: email } : { p_token: token })
	});
	const out = sent.ok ? await sent.json().catch(() => null) : null;
	if (!out) return answer(500, { error: 'send' });
	if (out.error) return answer(out.error === 'slow_down' ? 429 : 400, out);
	return answer(200, out);
});
