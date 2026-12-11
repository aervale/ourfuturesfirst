// The tiny invisible image in a bulk email that asked to have its opens counted (so far only the reminder to
// people who have not signed). The address ends in a random code made for that one copy; the database adds one to
// that code's count (mail_open(), supabase/migrations/*_mail_opens.sql). The code is not stored beside any person,
// so this counts opened copies, not who opened them. Mail programs ask for the image with no Supabase login
// ([functions.mail-open] in config.toml). It always answers with the image, whatever happens.
const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const GIF = Uint8Array.from(atob('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7'), c => c.charCodeAt(0));
const image = () => new Response(GIF, { status: 200, headers: { 'content-type': 'image/gif', 'cache-control': 'no-store, max-age=0' } });

Deno.serve(async request => {
	const token = new URL(request.url).searchParams.get('t') ?? '';
	if (request.method !== 'GET' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(token)) return image();
	try {
		const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/mail_open`, {
			method: 'POST',
			headers: { apikey: SERVICE_KEY, authorization: `Bearer ${SERVICE_KEY}`, 'content-type': 'application/json' },
			body: JSON.stringify({ p_token: token }),
			signal: AbortSignal.timeout(4000)
		});
		await response.body?.cancel();
	} catch (_) { /* a busy database must never break someone's email */ }
	return image();
});
