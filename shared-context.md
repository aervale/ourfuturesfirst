# Shared context

What David, April and their Claude sessions need to know that the code does not say: decisions, how live is
changed, pitfalls, and open questions. Read it before starting work. Update it in the same commit as the change
that makes it true.

**This repository is public** on GitHub (the site itself serves only its own files). Never put emails, tokens, passwords, people's names or anything private here.

## How to keep this file

- One line per item where possible, with the date (YYYY-MM-DD) and who decided or found it.
- Decisions go in **Decisions**; questions waiting on David or April go in **Open**. When one is answered, move it
  to Decisions.
- Delete items that stop being true. Do not keep history here; git has it.
- Pull before editing and push straight after (`git fetch && git rebase origin/main`, then `git push origin HEAD:main`).
  Both sessions edit this file, so keep each change small to make conflicts easy.

## Working together

- Everything lands on `main`. Fetch and rebase before every push; push small commits often.
- Live must match `main`. If you change live, the repo change is pushed in the same sitting, and the other way round.
- Each person keeps their own copy of the bot token, outside git. Never reset the token: it breaks the live bot.

## Changing live

- **Database:** write the migration file in `supabase/migrations/` first, commit it, then apply it to live.
  Use `apply_migration` (Supabase MCP), or run the file and record it in `supabase_migrations.schema_migrations`
  under the file's own version. Never run plain SQL that is not in a file.
- **Never run `supabase db push`.** Live's migration history mixes the files' versions with timestamps that
  `apply_migration` chose (for example `admin_discord` is 20261128052919 on live, 20261128000500 in the repo), so
  `db push` would try to re-run nearly everything. Match migrations by **name**, not version.
- **Naming a migration:** start the file name with a fresh timestamp (`YYYYMMDDHHMMSS`), not the next small
  number: two sessions picking "the next number" collided once (2026-11-28, April's session).
- **Running a file without the MCP** (April's session, CLI 3.x): `supabase db query --remote=pexnchjiphwyftvhykih --yes -f <file>`,
  then insert `(version, name, statements)` into `supabase_migrations.schema_migrations`. `--read-only` for looking.
- **Bot:** after changing `supabase/functions/discord/`, redeploy the `discord` function (verify JWT off: Discord
  signs its own requests) and say the new version number in the commit or here. CLI:
  `supabase functions deploy discord --remote=pexnchjiphwyftvhykih --no-verify-jwt --use-api --yes`.
- **Confirmation email:** the live template is set by hand in the Supabase dashboard (Authentication > Emails >
  Confirm sign up). `supabase/templates/confirm.html` is the copy in the repo: change both, paste the file's whole
  text. Only HTML can be set there; the plain-text part is generated from it on the way out.
- **Discord server:** `node --env-file=<your env file> discord/setup.mjs`. Safe to re-run: it finds things by
  name and only adds or corrects.

## Decisions

- 2026-12-17 April: every star on the banner map is placed state by state on the hand-drawn map (`assets/pen/map_shift.js`, `penXY`): a table of every `uni_domains` position as of Dec 17, each mapped into its own drawn state; anything newer falls back to a smooth whole-map warp. The database keeps true positions; stories and the admin map still use them. If `map_hand.png` is redrawn or many domains are added, rerun the fit (scripts are outside the repo, in April's project files: map-check/work).
- 2026-12-15 David: NO more daily "N new signatures in the last 24 hours!" recaps in Discord #signatures. APPLIED TO LIVE `20261215073500_signature_recaps_off.sql` (unschedules the `discord-recap` cron job; `queue_recap()`, `sig_recaps` and the bot's recap wording are left but nothing calls them). Milestone and first-signature posts carry on. The four recaps posted Dec 14-15 were deleted from #signatures (one-off function `discord-recap-delete`, now a 410, safe to delete).
- 2026-12-14 April: NO automatic thank-you email to faculty after approval. APPLIED TO LIVE `20261214203000_faculty_thanks_off.sql` (unschedules the `faculty-thanks` cron job; functions kept). None had been sent.
- 2026-12-14 April: Faculty list is one column whenever the page is (<=920px). Order = `supporters.priority` (lower first, set by hand from the Master Faculty Outreach sheet), then newest approved. APPLIED TO LIVE `20261214201500_faculty_priority.sql`. Set `priority` when approving someone notable.
- 2026-12-14 April: the Faculty list now sits BELOW People and Universities (was above). Faculty who said yes by email (not the form) are added straight into `supporters` on live, verified and approved (Duvenaud, Krueger, Knox on Dec 14); no thank-you email goes out (see below).
- 2026-12-13 David: the faculty code email reads "Enter this code on the site to confirm your university address.
  We'll manually verify your details and publish your name shortly. Thank you." and ends "It works for 24 hours. If
  you didn't ask for this code, you can safely ignore this email." (his second wording the same afternoon; live as
  `20261213193500_faculty_code_email_thanks.sql` and `20261213194000_faculty_code_email_last_line.sql`, on top
  of the first). Its accent colour (label, code and its box outline) is the site's blue `#4A72C8`, not red.
  APPLIED TO LIVE 2026-12-13 (`20261213193000_faculty_code_email_blue.sql`, rewrites `deliver_support_code` in
  place from its live text). The student code, sign-in and other emails are still red. To test the email without
  the page's bot check: in SQL call `support_start(jsonb)` then `send_support_code(token)` with an address you
  own, then delete the row from `support_codes` and `supporters`. Measured: 2.7 s to the recipient's mail server.
- 2026-12-13 April: faculty get a thank-you email at 10am Eastern the day after an admin approves them, once each
  (`20261213090000_faculty_thanks_email.sql`). APPLIED TO LIVE 2026-12-13, with the hourly `faculty-thanks` job
  that does the sending. Un-approving or hiding someone before 10am stops theirs. `support_thanks_due()` only looks;
  `send_support_thanks()` with no address emails everyone due, so never run it by hand.
- 2026-12-10 David: the Slide's drift (the page carrying itself on after you stop part-way, `drift()` at the foot of
  index.html) now picks up speed over its first 0.6 s, and the letter always follows the scroll with the same weight,
  drift or not. Before, the drift started at full speed 350 ms after any pause and the letter stopped dead when a new
  scroll cut it off; both read as a jerk near the top of the page. Where it drifts to and when is unchanged.
- 2026-12-09 5:05pm ET David: Share to three friends! moved under 2. Share your link (old heading above the boxes
  hidden after launch).
- 2026-12-09 4:20pm ET David: the admin page has an "All time / Before launch / After launch" switch under the tabs
  (`F.period`, kept in localStorage `off_period`). Before launch is the page as it stood at the release: sign-ups, the
  chart, universities, visits, sources, the Sankey and sharing up to then. After launch counts SIGNATURES by when each
  was made (heading says Signatures), and visits, sources, the Sankey and sharing since then; sections about how people
  arrive (Sankey, sources, personal links) count NEW sign-ups there, never signatures. Discord, email delivery and
  Settings are not narrowed. The exact release moment is recorded as `released_at()`: 2026-12-09 20:11:23.585 UTC
  (3:11:23 PM ET), the `launch` switch's own changed_at; the first signature came 17 seconds later. `reach_start()`
  (April, 3 PM) is untouched. Migration `20261209234500_admin_signatures.sql` (read-only `admin_signatures()`,
  NOT YET APPLIED TO LIVE): until it is, After launch says so and shows new sign-ups since the release instead.
- 2026-12-09 3:50pm ET David: QR window picture has slightly rounded corners (10px).
- 2026-12-09 3:50pm ET David: removed the hidden 'Five backgrounds, ready to post.' line under Spread the word.
- 2026-12-09 3:45pm ET David: section 3 renamed Spread the word; QR code button between Instagram and the poster opens
  the QR window with the personal link tagged s=q; admin labels q as QR code. No migration: the Sharing tab does not
  log QR presses (log_event has no q).
- 2026-12-09 3:40pm ET David: signed block on phones, name full width and number + university under the rule; Signed
  no longer overlaps the name.
- 2026-12-09 3:35pm ET David: reach numbers in Share your link centred across the box.
- 2026-12-09 3:30pm ET David: link card description (og + twitter, index.html and _middleware.js PREVIEW) is now
  'Students nationwide are signing an open letter for safer AI.'
- 2026-12-09 3:20pm ET David: launch email text in a narrow centered 460px column, letter left-aligned, font Source
  Serif 4 like the site's letter (Georgia where a mail app blocks web fonts); applied to live. Still NOT sent.
- 2026-12-09 David (3:15pm ET): the launch email has no poll results and sets the letter like the site's (large gold
  quote marks top left and bottom right, justified text). APPLIED TO LIVE as `launch_email_no_poll_gold_quotes`
  (only `launch_email` replaced; it matches `20261208210000_launch.sql` in the repo, which now carries this version).
  Colours (David, 3:15pm ET, applied to live): the Our Futures First label is gold `#C68A26`, the button and About
  link are the site's blue `#4A72C8`; no red left. The launch email is still NOT sent.
- 2026-12-09 David (3:11pm ET): LAUNCHED. APPLIED TO LIVE `20261208210000_launch.sql` (recorded in schema_migrations as
  `launch`, with the time it was applied as its version; every function body matches the file) and the page switch
  `launch` is on. The launch email has NOT been sent by this step (`select public.mail_drip_start('launch')` is still
  to run). To close signing again: `update page_switches set shown = false where name = 'launch'`.
- 2026-12-09 David: "here" in the first About paragraph (`#poll`) scrolls to the Poll heading (`#pollHead`, 80px scroll margin so it sits under the top bar; before it landed past the heading), also on a second press. The Poll explainer on About (`.about .resintro`) is in the same size and grey as the other About paragraphs.
- 2026-12-09 David: the timeline graphic on About (`#tline`) is removed; the "Timeline" heading and its text stay.
  The first Timeline paragraph gives the sign-up numbers as "717 students from 105 universities": confirmed, non-test
  sign-ups when the launch switch went on (about 3:11 PM ET), the same pair as the bot's farewell post in #interest (was 714 / 103, the 3:00 PM count).
- 2026-12-09 David: the launch email link no longer signs on page load. The page shows a fixed "Sign the letter"
  button (`sigPerson`, `#sigTap`) and only a real click signs, because Microsoft's mail scanner opens links in a real
  browser and moves the mouse but never clicks.
- 2026-12-09 David: the link card (what a text message or post shows for the site's address) is `og.png?v=8`: the light page with "Sign the student open letter on AI.", the starred map and a strip of university names; its title is "Students at 100+ universities are calling for safer AI. Add your name." The tags live twice, in `index.html` and in `functions/_middleware.js`: change both and bump `?v=` so apps fetch the new picture. The descriptions were left as they were.
- 2026-12-08 April (evening): "Help us spread the word" on the live page is the launch-day draft's share section,
  brought over on its own (nothing else from `release-day`): the organize offer as a gold-barred strip, then three
  outlined sections, "1. Join the community", "2. Share your link", "3. Post a story", each numbered title centred on
  the top line of its outline (layout "F4": 1px outline at 20% of `--ink`, `.band>.blab` pulled up over it with
  `background:var(--bg)`). The CSS and markup are copied line for line from `release-day` (48e992e) so the merge
  tomorrow sees the same text. `#statSide` and `#reachRows` are in the markup but stay empty and hidden on main (their
  script is launch-day only). `buildForm()` no longer moves `#dscAfter` into `#spread`: it lives in the first section.
  Pitfall: `#bandDsc` has its own padding rule in the desktop media query, so a rule that resets `.band` padding must
  name `#bandDsc` too.
  Later the same evening: in "2. Share your link" the reach numbers open the box, above the personal link, and are
  larger on computers (52px number). The story cards on main stay at 126px; `release-day` has them at 154px (April
  chose not to bring that to main), so expect that one difference in `#storyFan` when merging.
- 2026-12-09 April: `assets/email/poll-<id>.png` (six files) are the pie charts the launch email shows under "Poll
  results". They are on main ahead of the launch so the email's pictures load; nothing on the page uses them. Drawn
  from the live counts on 2026-12-09 (PIL, 240px, colours red/gold/black/grey in the page's answer order); redraw
  before the send if the poll has moved.
- 2026-12-08 David: the admin page's Sharing tab opens with "From visit to sharing", a Sankey drawn in admin.html
  (`renderFlow`, no migration): new visitors by the first way they arrived, the part that signed up, and how those
  sign-ups shared onward (share-button presses, invitation emails sent, or the channel someone joined through their link
  by). Bands that fade out are people who stopped there. Windows 24H / 3D / 7D / All (localStorage `off_flow`). It
  replaces the Sources facts card and the per-day stacked chart (both still in the page, hidden); the Sources table
  sits behind "Show the numbers per source". Its colors are `--k1`..`--k8`, picked for telling sources apart in both themes.
- 2026-12-06 David: the admin Overview sign-ups chart has stock-chart range buttons 1H, 6H, 24H, 5D, All (All = the old
  chart, the default). "Per day" becomes per 5 min / 15 min / hour / 3 hours to match; Total over a short range starts its
  axis near the range's first value so the climb shows, and the note beside it says "+n in the last ...". The choice is
  kept in localStorage `off_range`. No 1M yet: the site is younger than a month, so it would equal All.
- 2026-12-06 David: test sign-ups (`N@david.test`, `N@april.test`) never show on the admin page; the "Test sign-ups"
  toggle is gone. The rows are still in the database.
- 2026-12-06 David: the scrolling universities banner (`.ticker`, switch `ticker`, on since 12-06) is smaller on phones
  (560px and under: 11px type, tighter spacing). Computers keep 15px.
- 2026-12-06 April: the banner's phone text is 10px (was David's 11px); computers stay at 15px.
- 2026-12-06 David: the admin page doesn't show the Breakdown (role, year, majors, offered to help) or Poll answers sections (hidden in admin.html, still computed).
- 2026-12-06 David: a second optional written question after the poll, "What should the open letter call for?", saved in
  the old unused `signups.letter` column (sign-up and edit already wrote it; no migration). Never shown publicly. Admin
  People shows its answers under Written answers ("What the letter should call for"), and the CSV has a `letter` column.
- 2026-12-06 David: sign-ups record where they came from (live: migration `signup_sources` applied 2026-12-06 00:20 UTC).
  The public page keeps the first source a browser arrived with (localStorage `off_src`: `s=` tag, `?r=`, `?l=`, referring
  host) and sends it once after sign-up (`save_source`); with nothing in the browser it matches the network's earliest
  sourced visit by the visit hash. Admin Sharing > Sources shows visitors, sign-ups, conversion and reach per source.
  Sign-ups before it carry only estimates (`admin_sources` 'open'/'invite'/'ref'), or "Not recorded". `s=d` (Discord DM)
  is already named there; `log_event` mapping for it stays with the Discord milestones change.
- 2026-12-05 David: home page intro is David's own two paragraphs (index.html `.banner .sub`), with light bolding; the closing
  "Sign up to be notified..." sentence sits in `.formnote` (desktop) and `.formnote-m` (phone, under the map): keep both the same.
- 2026-12-05 David: #start-here text is David's own wording (in `messages.json` `start.body`); change it only with him.
  It is live (edited in place via the one-off `discord-preview` function, now retired again); the bot was not
  redeployed, since only `discord/setup.mjs` reads `start.body`.
- 2026-11-29 April: the password gate is off (`GATED = false` in `functions/_middleware.js`); the middleware still
  serves only the site's own files. Cloudflare Access, if on, is set in the Cloudflare dashboard, not here.
  Page switches on live are all off except Discord.
- 2026-11-28 David: Discord is the main way we talk with everyone who signs up, and where the core team
  coordinates (#team-chat, core team only).
- 2026-11-29 David: the Discord is for organizers and non-organizers alike, and people say which when they join:
  #start-here has "Join as an organizer" and "Join as a member" (they replace "Find my campus"). Everyone who
  confirms a university email gets **Member**; those who joined as an organizer also get **Organizer**. The choice
  (`lead` on `discord_codes`, `discord_requests`, `discord_members`) wins over the site sign-up; only an old "join"
  with no choice falls back to the sign-up's offer to organize. Discord's own Onboarding was not used: it cannot
  check a university email or open a private campus channel, and it needs channels everyone can see.
- 2026-11-28 David: named links (`?l=`) are made only by the core team on the admin page and handed out.
- 2026-11-28 David: no per-university "in charge" or coordinator on the admin page.
- 2026-11-28 David: blocking unsuitable names uses the word list only; no outside screening service.
- 2026-11-28 David, April: every live change goes through a migration file in the repo.
- 2026-11-28 April: the Instagram button, once confirmed, makes a story image (`assets/story.js`, preview
  `tools/story.html?n=412&k=0`) on one of three backgrounds (`assets/story-bg-*.jpg`: hourglass, ribbons, paper, a random one first, picked from tiles in the window) with the signer number from `signer_number()`: place among confirmed sign-ups by
  confirmation time. A window shows it with steps; its Share button opens the
  phone's share sheet (Instagram, then Story). Opening the share sheet straight from the tap only offered to save a PNG
  on April's phone, so the tap always opens the window first.
- 2026-11-28 April: "Remove me" is counted (`removals`: date, university, whether confirmed, hours since
  signing up; nothing that identifies the person) and shown on the admin page. The privacy page says so.
- 2026-11-28 David: the site serves only its own files, gated or not. `functions/_middleware.js` answers 404 for
  everything else in the repo. A new file the pages use must be added to its `SITE` list (or live under `assets/`).
  To go public, set `GATED = false` there; never delete the file, or the whole repo is served.
- 2026-11-28 David: link previews (iMessage and others) show the gold star with "One letter. Every campus. Our voice on the future of AI." (`og.png`) and the title "Students are writing an
  open letter on the development of AI. Add your voice." The password page carries the same preview tags (`PREVIEW` in
  `functions/_middleware.js`): change them together with index.html's, and bump `?v=` on the image when it changes.
  The image is made from `tools/og.html`, which copies the site headline's font, weight and colours from
  index.html, so re-render it after the headline style changes (how is at the top of that file).

- 2026-11-28 David: Discord moderation, all set by `discord/setup.mjs`: medium verification (account at least
  5 minutes old), image filter for everyone, only admins can ping @everyone, slowmode (#general 5 s,
  #introductions 60 s), #resources posted to by the core team only, and four AutoMod rules (other servers' invites,
  mass mentions, spam, slurs and sexual content) that block and report in #mod-log, core team exempt. Pinned guides
  in #resources and #team-chat come from `resourcesPin` and `teamPin` in messages.json.
- 2026-11-29 David: #introductions is threads only: the bot posts each introduction, members answer in a thread
  under it (core team can post). #help is replaced by #tickets: nobody posts there; its "Open a ticket" button makes
  a private thread with the sender and the core team (not anonymous), pings the core team and links it in #mod-log.
  Core team members are added by the role mention and by `discord_team_ids()` (core team list emails that joined).
- 2026-11-29 April: the accent is the original red `#A22C29` again (burgundy was tried and dropped); the design
  panel keeps "Burgundy" as a preset.
- 2026-11-29 April: once a sign-up is confirmed, the big "Add your voice" button gives way to "Help it reach your
  campus" on the page itself (the `#afterHelp` block is moved out of the popup into `#helpSlot`); a link under it
  opens the popup to edit or remove the sign-up.
- 2026-11-29 April: dark only for now. The light-mode switch is removed from the site and admin page; the light
  colours stay in the CSS, unused. Results charts use a palette built on the red and gold (`--c1`..`--c9`): red,
  gold, cream, salmon, oxblood, sand, warm grey, rust, dark brown.
- 2026-11-30 April: suggestions on the Letter page are always anonymous; the "send it with my name" choice is gone
  (`submit_suggestion` still accepts a token, the page just never sends one). No letter text is bold and there is no box around it.
- 2026-11-30 April: the emailed link confirms on its own when it opens in the browser that signed up (it holds
  `off_token`); any other browser still shows "Confirm my email" to press, so mail scanners (always a fresh browser)
  cannot use up the link. The confirmation email is Georgia throughout, label and button included.
- 2026-11-30 April: with the `list` switch off, the names and universities panel is left out entirely (no
  placeholder or "isn't shown" line).
- 2026-11-30 April: "Thank you!" shows only right after confirming from the emailed link; then it fades, "You're
  counted for <university>." flies up to sit above the People and Universities counts (where it stays on later
  visits), and the help section rises (`thankYou()`). It is a small grey line above the counts. The map's viewBox is cropped to the land so it lines up with them.
- 2026-11-30 April: the headline is always three lines: "Add your voice / to our student-written / open letter on
  pacing AI", its first line over the banner picture. On computers the subtitle stays under it in the left column.
  Up to tablet width the counts stack beside a smaller map. Phones have no arrow to the big button; a small pill
  shows while it is off screen and scrolls it to the middle.
- 2026-11-30 April: "Help it reach your campus" lists, in order, "I can help organize", "Email an invitation to my
  friends", then the Discord button. "Send it again" waits two minutes.
- 2026-11-30 April: sharing shows two previews: the link's preview card as messages show it (Text, WhatsApp, Threads under it) and
  the three Instagram stories fanned out (the front one is shared; "Share to Instagram" under them). The story
  window has no "Your story is ready" heading.
- 2026-11-30 April: admins' own browsers are not counted in share, copy and link-open stats. Signing in to the admin
  page sets `off_notrack` in that browser; visiting the site once with `?notrack` does the same (`?track` undoes it).
- 2026-11-30 David: a countdown to the letter's release (Saturday 2026-12-05, 4 PM ET = 21:00 UTC) sits centered
  above the big button, behind the page switch `countdown` (starts off). It hides itself once the time has passed. The date
  is `RELEASE` in index.html; the label shows it in the visitor's time zone ("1 PM PT"), Eastern if the browser can't say.
- 2026-12-01 April: the release is now Monday 2026-12-07, 3 PM ET (20:00 UTC; was 4 PM until 2026-12-02). The big countdown is a framed timer
  (gold line, slow glow, date on top, "Letter release" below); a small copy sits in the top bar on every page
  (`body.cdhead`), floating centred under the bar on phones. Both follow the `countdown` switch. `?cdtune` opens a
  styling panel (assets/design/countdown-tuner.js). Branch `april-restructuring`, not merged yet.
- 2026-12-01 April (branch `april-restructuring`): About rewritten ("Who are we?", "Why does the letter center around
  international pacing?" with sources), a graduation-year chart of how many times more capable AI could be (METR
  time-horizon doubling every 7 and 3.6 months, log scale), and a horizontal ring timeline under "Why can't I sign the letter
  now?": rings for pre-release (Dec 3) and letter release (Dec 7, 3 PM ET), spreading interest and collecting opinions
  in between, signing after. The Letter tab is gone: the letter sits on the main page in `#letter`, between the countdown (now "Official Letter Release") and the I'm interested button: helper text and "Last updated" line up with the top text, the letter itself is a centred 600px column. Suggest a change (`#suggest`) shows only after sign-up, inside `#helpHere` above the sharing. A red "Sign below" pill shows on all screens until someone signs up, and `#draft`/`#letter` links scroll there; the `letter` switch hides that section. The timeline has gold ticks instead of rings. On computers About, Privacy and the letter section are all 920px wide; on big screens Results and the top bar go to 1360px while the home page keeps 1200px. The letter's quote marks are gold. New home subtitle text.
- 2026-11-30 April: wider screens use the full banner (`assets/banner-dark.jpg`, its horizon inside the fade); phones
  use `assets/banner-sky.jpg` (cut off above the horizon), zoomed on the star, fading out on a diagonal just above
  the headline. The About page has no banner for now (`assets/about-star.jpg` is kept for later). Story backgrounds: hourglass, ribbons, paper (arcs dropped).
- 2026-11-30 April: the design panel loads only with `?design` in the address, so localhost looks like the live site.
- 2026-11-30 April: sign-ups are confirmed with a six-digit code typed on the site, not a link. The database makes
  it and sends it straight to Resend like the Discord code (`send_confirm_code`, `confirm_code`, migration
  `confirm_code`), so Supabase's own sign-up email is no longer used for new sign-ups (old links still work; signing in
  from another browser still uses Supabase's link email). The page asks through the `send-code` function, which checks
  a Cloudflare Turnstile answer first; only that function may call `send_confirm_code`. Backstop limits: 30 s per
  sign-up, 10 a day, 8 an hour per address (test addresses exempt), 600 an hour in all; 5 wrong tries spend a code.
  Live needs the function deployed (verify JWT off) with the secret `TURNSTILE_SECRET` (the Turnstile secret key);
  locally `supabase/functions/.env` holds Cloudflare's always-pass test secret.
- 2026-11-30 April: every poll question has "Other", with a box to say what. (Removed 2026-12-05, see below.) Headline "Show your interest / in our student-written / open letter on pacing AI",
  button "I'm interested"; Prata for page titles, Tenor Sans for headings, accent #9E1A1A.
- 2026-11-30 April: the poll questions are optional (no star; Next skips one; "Count me in" works at any time). Name,
  university email and role are still required.
- 2026-12-08 David: the fade at the foot of the sign-up popup (`.signdlg::after`, sticky) needs `bottom` set to minus the
  popup's bottom padding (-30px, -24px on phones). At 0 it stops above the padding and shows as a dark band across the
  form. Change both together if the padding changes.
- 2026-12-08 David: the sign-up popup has no intro line under "Add your voice". "Count me in" is grey until name,
  university email and role are filled in, with a line under it saying what is missing; an empty required field gets a
  red outline once the person leaves it or presses the button; the button glows when all three are in. The grey
  button is `aria-disabled`, not `disabled`, so pressing it can point at what is missing. The poll stays optional.
- 2026-11-28 April: Discord buttons use Discord's own blurple (`#5865F2`, hover `#4752C4`, white text, blurple glow), not the site's colour scheme; the nav icon hovers to blurple. Keep it when restyling.

- 2026-11-30 David: new work goes on the `next` branch, not `main`; `main` stays what is deployed. `next` is merged
  into `main` when David says deploy. Tag `wording-2026-11-30` keeps the site's wording from before the changes on `next`.
- 2026-11-30 David (on `next`): once confirmed, "Help us spread the word" lays out as: personal link, invite box, the
  two share previews (April's), "I'd like to help organize", then Discord. On computers inviting friends and the
  previews are the right column and everything else the left (grid areas in `.helphere #afterHelp`). The reach picture
  (your stars, joined from your link, the chain's universities) is set aside on the `reach-graphic` branch. Discord shows
  "N people from <university> are already there, and M in all" (`discord_counts`: a university from 5, the total
  from 20). The big numbers show "+X in the last N hours" (`recent_signups`).
- 2026-11-30 David (on `next`): invitations carry the sender's full name or no name, never a first name alone
  (migration `invite_full_name`; "Mention my name in the email"). Personal addresses can be invited.
- 2026-11-30 David (on `next`): inviting friends shows "0/20 people" (counts up) and confirms after sending: who it went to,
  and which addresses were skipped as "already invited or signed up" (opt-outs too, never told apart). Skips and
  addresses past 20 don't count. `send_invites` returns `sent`, `skipped_emails`, `over` (migration
  `invites_report`); the page needs it, so apply it together with `next`.

- 2026-11-30 David (on `next`): the invite box is always shown, not in a callout, with its explanation behind a "?"
  (hover or tap). Phones: under the personal link, above the share previews; computers: top of the right column. The Discord button has a steady thin ring and soft halo that slowly deepen and ease
  back (no sheen or glint: David doesn't want one); with "I'd like to help organize" ticked it's a little stronger (no sparkles), and its text stays. On phones an Instagram pill
  (April's pill style) takes you down to the story sharing while it is off screen.

- 2026-11-30 David (on `next`): "I'd like to help organize this at my university" is plain text: no underline on
  "organize" and no hover explanation. The thank-you note after ticking it links "campus organizer" to the About
  FAQ (#organizers); while About is off that link is plain text.

- 2026-11-30 David (on `next`): test addresses `0@david.test` to `999@april.test` sign up like anyone (university "Test
  University (David)" / "(April)"), but never count toward anything public: totals, map, people list, poll results,
  recent sign-ups, Discord counts (`is_test_dom()`, used in `board()` and the rest). Share links still count for them.
  Their story number is the real count before them plus themselves. The admin page always leaves them out
  (the "Test sign-ups (N)" toggle was removed 2026-12-06). Their emails (confirmation, sign-in, Discord codes, invitations) go to the
  domain's inbox in `test_inboxes`; confirmation and sign-in go through the `test-link` function (verify JWT off),
  never Supabase's own email. On live, fill `test_inboxes` by hand (two rows; the addresses are private, not in git).
  Joining Discord with one makes a "Test University" campus channel and posts the intro in #introductions.

- 2026-11-30 David (on `next`): an invitation goes to an inbox once, ever. `invite_sent` keeps a SHA-256 of each invited
  address in a cleaned-up form (`email_key`: lower case, no "+tag", no dots for Gmail) and is never deleted, so a
  removed sign-up (which deletes its invites) can't reopen an address. The email matches the confirmation email
  ("<Full name> (<University>) thought you might want to hear about this.", an "Add your voice" button, no
  unsubscribe link in the text; the List-Unsubscribe header stays). Migration `invite_once_and_style`.

- 2026-11-30 David (on `next`): faculty and staff don't sign up; they show their support. "Faculty or staff? Show your
  support" under the big button opens a box (name, university email, title, department, optional statement); a
  six-digit code (send-code with `support: true`, same bot check and limits) confirms it, and they're listed publicly
  with title and university under "Faculty and staff" (below People and Universities), with a count. No hiding one's own name. All behind the page
  switch `faculty` (starts off; on when the letter is out). Admins can hide an entry (Settings > Faculty and staff).
  The sign-up form's "I am" no longer offers faculty or staff. Migration `faculty_support`; deploy `send-code` too.

- 2026-12-01 David (on `next`): replaces the entry above. Faculty and staff don't back the letter before it's released.
  The line under the big button is now "Faculty or staff? Get notified when it's released", framed simply as signing up
  to be notified (no explaining why they can't endorse): same box and code, minus the statement,
  and nothing about them is shown on the site (no public list; `supporters_list()` returns nobody). Their details are
  on the admin page so we can email them when it's released. The switch `faculty` now just shows that line, so it
  can be on before release. Migration `faculty_notify` (live 2026-12-01).

- 2026-12-01 David: the letter is described as "an open letter on pacing AI development" everywhere: headline,
  share previews, share text and the invitation email (migration `invite_pacing_wording`, live). Pitfall: port 54322
  on David's Mac can be another project's local Supabase; check `\dt public.*` shows `signups` before running SQL there.

- 2026-12-01 David (on `next`): page switch `feedback` ("Feedback stage (sharing paused)" on the admin page, starts off).
  While on, Copy and Share for the personal link, the invite Send, and Text, WhatsApp, Threads and Instagram are greyed
  out; pointing at or tapping one says we're still gathering feedback and will email them when the letter is live.
  The phone pill to Instagram stays hidden. Migration `feedback_switch`.

- 2026-12-01 David (on `next`): on computers (921px and up) the People and Universities counts stay under the map,
  each centred in its half of the map's width; the countdown, the big button and the lines under it are one centred stack below the headline and map. April's
  left-column `voiceSlot` is gone. Phones and tablets keep the map beside the counts, with less space above the
  countdown.

- 2026-12-01 April: a correct code leaves the sign-up popup open with only "Thank you! You're counted for X. Close this
  to help spread the word." Closing it (X, outside click, Escape) fades the popup while the help pieces glide out from it
  onto the page (`thankInPopup`, `reveal`). The emailed-link path still plays the on-page `thankYou`.
- 2026-12-01 April: help layout. Computers: "Help us spread the word" across the top; left column is organizing, Discord,
  then the personal link; right is inviting and the share previews. Phones: the personal link is last.
- 2026-12-01 April: the confirmation code email has no border round the code (soft fill only) and its digits are in
  Helvetica/Arial. Migration `confirm_code_email_plain` (applied live).
- 2026-12-02 April: the code's digits are now in Prata (one weight, so not bold), falling back to Times New Roman where
  web fonts don't load (Gmail, Outlook). Migration `confirm_code_email_prata` (applied live).
- 2026-12-02 April: changed again: the code's digits are in Nunito Sans (bold), falling back to Helvetica/Arial.
  Migration `confirm_code_email_nunito` (applied live).
- 2026-12-02 April: and again: Menlo/Consolas (bold), Courier New after, no web font. Migration
  `confirm_code_email_menlo` (applied live).
- 2026-12-02 April (branch `april-restructuring`): the main page's first screen is only the headline, map and counts;
  later the same day the countdown became a wide, low band right under the headline (no scroll effects; `fitFirst()` is
  now empty), with `body.attop` hiding the top-bar countdown while the band is on screen or near the top. Release moved to
  Dec 7, 3 PM ET. The letter's helper text sits above the letter, "Last updated" under it. "Already signed up" is a white note and doesn't scroll. Grey text runs full width.
- 2026-12-02 April (branch `april-restructuring`): new home-page and letter wording. Subtitle: "will live with the consequences
  of superintelligence the longest", "faster than our ability to control it", "an international agreement on a safe pace for
  AI development". The sign-up note no longer says who can sign. The letter now asks the U.S. government to "strengthen its
  channel of communication with China" toward "an internationally coordinated pace" and ends "so we ask our leaders to put
  our futures first." The
  About chart now shows METR's 95% range (doubling every 2.1 to 4.9 months) with a 3.6-month marker.
  Trying: from 621 to 1359px every page is as wide as About (66ch + 56px up to 920px, then 920px), so side margins match.
  Except the main page from 921 to 1359px: it spans the width with max(28px, 5vw) gutters, the same as the top bar, so the
  headline and map aren't squeezed.
  Thank-you popup order is now link, email your friends, organizing and Discord, then the Instagram stories and sharing last
  (CSS order under `.signdlg #afterHelp`; the page layout after closing is unchanged). A blurred fade along the popup's
  bottom shows while there's more to scroll (`dlgEnd()` sets `.atend`).
- 2026-12-03 April (branch `april-restructuring`): headline is now "Join students nationwide / shaping an open letter /
  for safer AI." Link previews (index.html and functions/_middleware.js), the search description and share messages now say
  "Students nationwide are shaping an open letter for safer AI…". The invitation email (live DB) still says "slowing the AI race".
  About timeline: up to 920px wide, "Collect opinions" (`.vtn.lo`) sits on a second row below the line so the labels never overlap.

- 2026-12-01 April: "Check your email" shows only the code step (the sharing part waits until the code is in), with
  no graphic beside it (David removed April's `assets/check-email.jpg` from the step on 2026-12-08; the file is still in `assets/`). The code box's placeholder
  is 000-000. A failed send is in red. An address that's already confirmed gets no token from submit_interest, so the
  form now stops with "We can't start a new sign-up for this address…" instead of a stuck "Check your email".
- 2026-12-01 April: the form asks "Anyone else who'd be interested?" under "I am" (optional, commas between
  addresses). They're kept in the browser (`off_pinv`) and sent through send_invites once the person confirms
  (`sendPending`, from applyEntry); not while the feedback switch is on.

- 2026-12-01 April: sharing. The link preview card is gone; under a bigger story carousel, Instagram runs full width,
  then Text, WhatsApp and Threads a third each. On computers "Email your friends" is under the personal link on the
  left; on phones it's last. A correct code morphs the popup into the thanks (fade out, resize, fade in; 0.75 s).

- 2026-12-01 April: new wording, live. Headline "Students are writing / an open letter on / slowing the AI race. / Help us
  steer the future."; the subtitle is two paragraphs (the US and China racing; we ask the US government to work towards
  an international agreement on the pace of AI development; "anyone who resonates with our cause"). The letter draft is
  the new paragraph ending "Now is the time to put our futures first and to refuse…" (last updated December 1); its page
  is "Help us improve our message". Link preview, search description, share messages and the invitation email say "an
  open letter on slowing the AI race" (migration `invite_ai_race_wording`, applied live).
- 2026-12-02 April: the headline is now three lines, "Join students nationwide / shaping an open letter / for safer AI."
  (also the link preview titles). Not changed yet: the search and preview descriptions, share messages and invitation
  email still say "slowing the AI race", and the preview image has not been re-rendered.
- 2026-12-01 April: the thank-you popup shows all the sharing (link, inviting, stories and tiles, organizing, Discord)
  under "Thank you! You're counted for X."; closing it still glides those pieces onto the page. For confirmed visitors the
  first screen ends before "Help us spread the word" (`fitFirst`). No Instagram icon in the top bar any more.
- 2026-12-03 David: site visits are counted (migration `site_visits`, live). The page calls `log_visit` once per
  browser session (not for admins or previews); the database keeps a salted HMAC of the IP (salt in `visit_salt`,
  never in the repo), country, time zone, device, referring host, link and whether the browser has a sign-up. Repeat
  visits from one address within 30 minutes count once. The About page's Analytics section says so.
- 2026-12-03 David: the admin page has four tabs: Overview (now with Visits and Letter suggestions), Universities
  (organizers' Discord intros and Discord members' intros show on hover, not as a column), People (all sign-ups,
  held names, Discord waiting list, written answers) and Settings. "To review" is gone. Nothing scrolls sideways:
  tables wrap, and below 760px (1100px for tables with 8+ columns) each row stacks with its column names.
- 2026-12-03 April: new letter text ("As students, we've spent years investing in our education…put our futures first.").
  The letter's width follows its column smoothly (container query units on `#letter`): full width on phones, narrowing
  to 70% of the column once it is 850px or wider, no breakpoint. Justified with no hyphenation (whole words, stretched
  spaces). A little more space above and below it. The Instagram pill shown on phones after confirming is removed.
- 2026-12-05 April: letter text replaced again ("As students, we've spent years planning for the future ahead…We must put our futures first."); it no longer names China. Still two paragraphs, split at "We demand". "Last updated" under the letter now says December 5.
- 2026-12-05 April: faculty and staff endorse the letter and are listed publicly, replacing "get notified" (David's
  12-01 entry). The line reads "Faculty or staff? Endorse us", beside "Already signed up? Sign in". The form asks name,
  email, title and department. Checked in two steps: email code, then an admin looks them up by hand and approves
  (Admin > Settings > Faculty and staff). Only approved entries show, in a "Faculty and staff" card above People and
  Universities, hidden while there are none. Migration `faculty_endorse` (live 2026-12-05). The `faculty` switch is
  still OFF on live, so none of this shows yet. Open: David moved away from endorsing a draft on 12-01; talk before
  switching it on.
- 2026-12-05 April: invitations record which box they came from. `invites.src` is `form` ("Anyone else who'd be
  interested?", sent at confirmation), `box` ("email your friends") or empty (older rows). Migration `invite_source`
  (live 2026-12-05); `send_invites` takes a fourth argument `p_src` with a default, so old pages keep working.
- 2026-12-05 April: the letter's intro line and "Last updated" sit below the letter; on computers 40px from the
  countdown to the letter and 50px from the letter to that text. My Instagram story steps and link auto-copy were
  dropped in the merge in favour of David's (4c9f3a7).
- 2026-12-05 April: two migrations had the same version (20261205010000: David's `no_other_answers` and my
  `faculty_endorse`); mine is renamed to 20261205210000.
- 2026-12-05 April: the floating pill reads "Express your interest" (arrow down, or up once past the button) with
  10px corners; the letter is two paragraphs, split at "We demand".
- 2026-12-05 April: results redesign. `assets/design/results-tuner.js` now loads for everyone and redraws the results
  in the design in its `DEF`: each poll question as a ring, three across; the who charts as one stacked bar with the
  number of people. It works on the cards the page draws (the page's own stacked bars are hidden, not removed).
  With `?restune` it also shows a panel (like `?design` and `?cdtune`) for trying other looks: which questions show
  and their order, per row, drawing style, colours (site, ramps, Coolors, pasted) and the who charts; "Copy settings"
  gives text to hand to Claude, who edits `DEF`. Results colours (`--c1` to `--c9`, dark theme) run deep red, red,
  orange, yellow, cream (Coolors "Warm Autumn Glow" plus a deep red), then umber, rose, navy, stone as off colours. The "Undergraduates and graduate students only" label is gone
  (the questions are still asked only of them).
- 2026-12-05 April: Instagram story image is the "editorial" design in `assets/story.js`: small capitals near the
  four corners, "Our Futures First" large and centred, then (David, 2026-12-06) "AI companies are racing to build
  superintelligence. As the generation that will live with the consequences the longest, we call for our government to
  put our futures first." No "I signed" and no number:
  the letter isn't out. Other designs remain for `tools/story.html?design=center|poster|left`. The corner labels sit
  inside the areas Instagram covers with its own controls; move them in if people report the address is hidden.
- 2026-12-05 April: "Suggest a change" is a link beside "Why can't I sign the letter now?"
  under the letter; pressing it opens the suggestion box there. Anyone can send one, signed up or not (the function
  always took anonymous suggestions). It is no longer above the sharing.
  Results colours: the red is the site's accent (#9E1A1A) and the blue is #274E62.
- 2026-12-05 April: the About page opens with "Our plan" (`#plan`): interest from Dec 3, launch Dec 7 at 3pm ET (the
  timeline now sits here, after the second paragraph), then media coverage and further initiatives, ending with the
  Discord link. "What happens on launch day?" is removed (it promised a public comment on a signature, signing
  without the interest form, and an email the day before).
- 2026-12-06 David (live 12-06): links the bot sends in DMs (welcome DM, later milestone DMs) carry `s=d`, shown as
  "Discord DM" in the admin Sharing tab (`log_event` maps it, in migration `uni_milestones`).
- 2026-12-05 David: #updates (threads only, like #introductions; bot can add reactions there) is where the bot
  posts updates (David: the one-time campus kickoff has no exclamation marks; the regular posts do). Made and first used live 2026-12-05 6 PM ET ("**106** new people in the last 24 hours!"). No bot reactions there (David).
- 2026-12-06 David (live 12-06): milestones at 5, 10, 20, 50, 100, 200, 500, 1000, ...
  confirmed sign-ups per university (by domain, test addresses never) post "X just hit N people!" in #updates and David's text plus a top-3 "Top sharers" list (same university / at other universities; a Discord mention if they joined it, even if anonymous
  on the site; otherwise first name, and only if they show their name publicly) in the campus channel, pinging that university's role there (campus posts only; #updates never pings). 2026-12-07 David: the bot never pings @everyone; it pings roles (campus milestone posts ping the university's role from `discord_unis.role_id`, so the core team is no longer pinged by them). A link whose downstream crosses the same thresholds gets its owner a DM
  (verified Discord members only) with a "Turn off these messages" button (`dm-off`, handled by the discord bot even in DMs;
  stored in `discord_dm_optouts`). Every personal DM ends "Thank you again for your time and energy!" "First sign-up from X! We've now reached N universities." in #updates for a new university;
  "N new people and M new universities in the last 24 hours!" (no top sharers in #updates for now) at 12 PM, 6 PM, 12 AM ET
  (pg_cron hourly, New York hour checked). Rows in `uni_milestones`, `link_milestones`, `recaps`; a trigger on
  `signups` pokes the `discord-milestones` function (verify JWT off, empty body; posts only what `claim_updates()`
  hands it). Thresholds crossed before go-live are recorded as skipped and never posted
  anywhere: no #updates, campus or DM backfill (David).
- 2026-12-09 David (release day): the bot's updates now count signatures. #updates was renamed **#interest** and moved
  to a new **Archive** category (last); a new **#signatures** (same permissions, same place in Community) gets
  "First signature from X! We've now reached N universities.", "X just hit N signatures!" and recaps; campus channels get
  "We just hit N signatures from X! ..." with Top sharers and the role ping, as before. Signatures start from zero, so
  every university posts its first signature again. Recaps on release day at 3:30, 4, 5, 6, 8, 10 PM and 12 AM ET, counted
  since the 3 PM release ("N signatures from M universities in the past 2 hours!"), then 12 PM, 6 PM, 12 AM (since the release
  until it is 24 hours old, then "new ... in the last 24 hours"). Migration `signature_milestones` (apply after `launch`;
  tables `sig_milestones`, `sig_recaps`, trigger on `signatures`, `claim_sig_updates()`, `discord-recap` cron now every
  half hour); sign-up milestones stop once `launched()`, link milestone DMs go on. `discord-milestones` finds #interest by
  id and #signatures by name and never makes a channel any more.
  Live since 2026-12-09 3:16 PM ET (the release itself went live about 3:11 PM; the thresholds crossed in between were
  queued once by the migration). Applied by running the file and recording version 20261209194500, because the
  `apply_migration` prompt timed out. Last post in #interest: "717 students from 105 universities signed up early"
  (confirmed, non-test sign-ups at the moment the launch switch went on); About must say the same pair.
  David: the bot does not post a release announcement in campus channels (he announces it himself).
  Pitfall found the same day: several first signatures claimed in one go all showed the same "reached N universities"
  (six posts said 6; edited by hand to 1-6 in channel order). Migration `sig_first_order` numbers each by its own
  place and returns rows oldest first. Live 2026-12-09 3:23 PM ET (David OK).
- 2026-12-06 David: bot milestone DMs are sent without link previews (`flags: 4`, SUPPRESS_EMBEDS).
- 2026-12-06 Pitfall: `discord_members.signup_id` is only set when someone verifies in Discord, so anyone who joined
  the server before their site sign-up was confirmed has none (6 people on 12-06, April included). Match a sign-up
  to its Discord member with `discord_id_of(signup_id)` (link, else same email; migration
  `discord_member_by_email`), not `signup_id` alone.
- 2026-12-08 David: he and April (co-leads) are left out of the campus posts' "Top sharers" list. Hidden sign-ups
  are rows in `top_sharers_hidden` (by sign-up id), added by hand on live so no personal details are in this repo.
- 2026-12-08 David: admin Universities tab, under Discord, has a "Discord members over time" chart: joined the server,
  verified (has access), verified with an introduction, verified but skipped it, with numbered markers for pings and
  changes (filled = it reached people who had not verified). Join times exist only in Discord's member list and the bot
  hears no join event, so the `discord-members-sync` function (verify JWT off, empty body, read-only on Discord) is
  poked hourly at :50 by pg_cron and stores them in `discord_server_members` (leavers keep their row, `left_at`).
  Markers live in `discord_marks`: add a row by hand for a bot change worth marking; the sync adds @everyone and
  role pings in #announcements and #start-here by itself, and reminder DMs come from `discord_nudges`. The page
  reads it all through `admin_discord_chart()`. Migration `discord_members_chart`. The bot cannot read what people
  wrote (no Message Content intent), only that a message pinged. Anyone who joined and left before 2026-12-08 is
  not in the "joined" line.
- 2026-12-05 David: the Discord line after signing up ("N people from <university> are already there, and M in
  all") takes M from Discord's own server count (invite API `approximate_member_count`), so it includes everyone who
  joined the server, not only those who verified and wrote an intro (`discord_members`). `discord_counts` total stays
  as the fallback, and the larger of the two shows. The server count includes the bot. The university number is
  still verified members only (Discord can't tell us universities). On 12-05: 97 in the server, 52 verified.
- 2026-12-05 April: university names are one style, the short name people say, following aisafetyseeding.org
  (`20261205230000_uni_names.sql`, live): "UC Santa Barbara", "UC Irvine", "UVA", "Ohio State", "NC State", "BYU",
  "Rutgers"... about 75 well-known universities; the other ~2,300 keep the directory name. "University of X" stays
  in full (no "UMich"), UIUC stays. `cmc.edu` is Claremont McKenna (the directory had another college). To rename
  one more, update `uni_domains.name` and the copies of the name (`uni` on signups, signups_unconfirmed, supporters,
  links, removals, discord_members, discord_requests, discord_unis), as the migration does; all matching is by
  domain. The five Discord campuses made before this (Georgetown, Rutgers, UC Irvine, UC Santa Barbara,
  UMass Boston) had their role, channel and channel topic renamed by hand through the bot the same day.
- 2026-12-06 April: UNLV students sign up with `@unlv.nevada.edu`; that domain now points at `unlv.edu` (named
  "UNLV"), and the two sign-ups that sat under "Nevada System of Higher Education" (`nevada.edu`) were moved
  (`20261206030000_unlv.sql`, live). Plain `nevada.edu` still resolves to the system name.
- 2026-12-11 April: only schools on the U.S. list (`uni_domains`, aliases and subdomains included) can sign up,
  endorse or pass the Discord check. `lookup_uni` no longer accepts an unlisted `.edu` domain under its bare name
  (`20261211170000_listed_unis_only.sql`, live); that fallback had let in a university in Thailand and a high
  school. Those two sign-ups were left in place. To let a missing U.S. college in, add its domain to
  `uni_domains`. `uniFromEmail` in `index.html` (preview mode, or when the lookup call errors) still has the old
  fallback; the server decides.
- 2026-12-06 April: the results' field counts fold two pairs through `major_group()`: "Artificial Intelligence and
  Decision Making" into "Artificial Intelligence", "Computer Science and Engineering" into "Computer Science"
  (`20261206031000_major_groups.sql`, live; board() otherwise unchanged). People's own entries keep their major.
  To fold another pair, add a line to `major_group()`.
- 2026-12-05 April: admin counts calendar days in Eastern time, not UTC (`etKey`/`etDay` in `admin.html`): link
  opens per day, the Sources 14-day columns and the CSV file name. Before, anything after 7pm Eastern was filed under
  the next day. Wording that said "Dec 6" for when sign-ups began recording their source now says "late on Dec 5".
  The sign-ups chart still uses the viewer's own time zone, and the visits list is rolling 24-hour windows.
- 2026-12-12 April: each campus channel gets its own
  faculty outreach Google Sheet, in a folder per university ("[Our Futures First] <university>") inside the shared
  Drive folder. A Google Apps Script (`discord/faculty-sheets.gs`, pasted into script.google.com, not run from the repo)
  copies David's template in `_Templates`; the bot calls it from `campus()` when it makes a channel (`facultySheet`).
  It is deployed (2026-12-13) as a web app that runs as the shared Our Futures First Google account; its address and key
  are the Supabase secrets `FACULTY_SHEETS_URL` and `FACULTY_SHEETS_KEY`. The 66 universities that existed then had
  theirs made by hand. Setup and how to change it: `discord/README.md`, "Professor lists".
- 2026-12-13 April: April writes the messages about professors herself, from her own account. The bot makes a
  new university's folder and sheet by itself and puts the link in #mod-log, but posts nothing about it in the campus
  channel: her messages go first, then she presses "Post the button" in #mod-log. When a campus has one person, word the
  messages for one person. The "Get edit access" button
  shares that university's folder with the presser's confirmed email, only after they agree: anyone with access to a
  Drive folder can see who else has it, and the privacy page promised emails stay private (a sentence was added there).
  Never share folders with members' emails without that press. Sheet links are comment-only for anyone who has them
  (`SHARE: 'comment'` in the script); the button is how people get to edit.
- 2026-12-13 pitfall: the live `discord` function (v27) had code that was never on main: the buttons under the nudge DM
  (`join:skip`, "Add an intro", `homeGuild`). It is now on main, taken from the live source. The `discord-nudge`
  function itself is still only live, not in this repo. Before deploying any function, `supabase functions download` it
  and compare with main, or you may undo someone's work.

- 2026-12-16 David: the link card title follows the live university count. `functions/_middleware.js` rewrites the
  "N+ universities" in og:title and twitter:title of `/` (HTMLRewriter) to the site's own "U.S. universities" number
  (`board().unis`), rounded down to the ten below (143 -> "140+"), asked of Supabase at most every 10 minutes per
  Cloudflare location. If Supabase is slow or down, the number written in `index.html` shows, so keep that one roughly
  right. Changing the title wording: keep the "N+ universities" phrase or the swap does nothing. Apps keep their own
  copy of a preview (see Pitfalls).
- 2026-12-16 David: the link card picture follows the count too. The middleware points og:image and twitter:image at
  `assets/og/<N>.png?v=<OG_V>` (N = the count rounded down to ten, 140 to 300; above 300 it uses 300.png; if the count
  can't be read, the old `og.png?v=10` from `index.html` stays). Each picture is the 12-11 design with the strip
  ending "and <N-10>+ more universities" and the map's stars as of 12-16 (146 universities; star shape and map read
  from `index.html`). Made by `tools/og-card/build.cjs` (instructions at its top). To freshen the map or add counts
  above 300: run it again with `select board()->'unis'` from the live database, raise OG_MAX, bump OG_V.

## Pitfalls
- 2026-12-16: link previews are cached by the apps, not by us. iMessage keeps a link's preview on each phone once
  fetched; Facebook/Instagram/WhatsApp keep theirs for days (Facebook's Sharing Debugger "Scrape Again" refreshes
  it), X and LinkedIn about a week (LinkedIn Post Inspector refreshes), Slack and Discord for hours. A new count
  only shows in a preview an app has not already fetched; adding something like `?s=x` to the link makes it new.
- **The bot cannot pin.** Discord now keeps "Pin Messages" apart from Manage Messages, and the bot's role lacks it;
  only the server owner (April) can tick it on that role. The two guides were pinned by hand (2026-11-28); once
  pinned, the script finds and updates them. A new guide is posted unpinned until someone pins it.
- **Settings the script owns are put back on every run** (overwrites, slowmode, AutoMod rules, guide text). Change
  them in `discord/setup.mjs` or messages.json, not by hand.

- **Discord form limits.** Discord drops a form that breaks a limit and shows "didn't respond in time":
  input labels 45 characters, placeholders 100, form titles 45. `discord/test.mjs` checks the intro box.
- **Discord's three seconds.** The first answer must come within 3 s; slow work goes through `later()`.
  Each answer's time is in the function's logs.
- **The bot cannot list server members** (no privileged intent). Who is in the server comes from our database.
- **A hidden category hides itself from the bot too.** Every private category and channel must let the bot in by
  its user id, or it cannot add to it.
- **The bot test needs the server picture** (`our-futures-first-profile.png`, kept outside the repo). Without it,
  "server renamed and given a picture" fails; everything else should pass.
- **Supabase CLI:** version 2.62 cannot read `supabase/config.toml` (`[local_smtp]`); use 3.x.
- **Fake data for the admin page:** `supabase/fake.sql` adds Discord members and requests, invitations, email
  delivery events, removals and opt-outs on top of the seed. Load it after `supabase db reset --local` (command at the
  top of the file). It is kept out of `seed.sql` because `discord/test.mjs` needs the Discord tables empty. (2026-11-28, April's session)
- **Two migration files must never share a version.** `supabase db reset` stops at the second one. Two pairs did
  (`20261127000500`, `20261127000600`); the second of each is now `…000550_mail_timing` and `…000650_review_fixes`.
  Live matches by name, so nothing there changes. (2026-11-28, April's session)
- **Local sign-ups confirm themselves** (2026-11-30, April's session): with `dev` in config.js, a new sign-up calls
  `dev_confirm()` (only in `supabase/seed.sql`, never on live) and plays the thank-you, so sharing can be tried
  without the email. After a fresh `supabase db reset` it is there; on an older local database, run that part of seed.sql.
- **Local confirmation codes are not emailed** (2026-11-30, April's session): `supabase/seed.sql` replaces
  `deliver_confirm_code` with one that keeps the code in `dev_mail`, and the page shows it under the code box
  (`dev_last_code`). Quick sign-up still confirms at once; a normal local sign-up goes through the code. `?design=reset`
  clears the design panel's saved choices.
- **Local admin page** uses `dev_admin_*` functions that exist only in `supabase/seed.sql`, never on live.
  `discord/test.mjs` expects the Discord tables empty, so seed data must not add rows there.
- **Never add, drop or reorder columns of `public.signups`.** `sweep_unconfirmed()` copies its rows by position;
  put new per-sign-up data in a side table keyed by the sign-up's id (2026-11-28, April's session).
- **Email delivery tracking** (2026-11-28, April's session): Resend posts every email event to the `resend-webhook`
  function (verify JWT off), which hands the raw body and Svix headers to `mail_event()`. That checks the signature
  in SQL against the Vault secret `resend_webhook_secret`, refuses anything over 10 minutes old, and stores the event
  in `mail_events` (kept 120 days). The admin page's "Email delivery" section reads `admin_mail_report()`. Vault
  also holds `resend_api_key` (send only, used by the database) and `resend_read_key` (full access, used to read
  Resend's status and to set the webhook up). Never print a secret: move it from Resend's answer straight into Vault.
- **Junk folders are invisible.** No provider tells a sender an email went to Junk. The admin page's stand-in is
  the share of sign-ups confirmed, per university, after at least an hour. A slow arrival after "delivered" is the
  university's own scanning (Microsoft Defender at MIT), not us.
- **Page switch for Discord:** with the `discord` switch off, every element with class `dsc` is hidden
  (`body.nodiscord .dsc`). Give any new Discord link or button that class.
- **Every email we send must skip addresses in `email_optout`** (filled by the "Don't email me again" link,
  `?unsub=<key>`), and should carry a List-Unsubscribe header (`unsub_key()`). Invitations no longer show the link
  in their text, since nobody gets a second one. Invitations do
  (2026-11-28). mail-tester.com scored an invitation 9.5/10; the only deduction was the domain being new.
- 2026-12-03 David: people can edit their own Discord intro. Both intro posts (#introductions and the campus channel)
  get an "Edit my intro" button; only the intro's author can use it (`intro:<discord id>`), and it opens the intro form
  filled in. Saving rewrites both posts and puts the old and new text in #mod-log, since nobody checks intros first.
  Same length rules as joining. Migration `discord_intro_edit` (columns `intro_msg`, `campus_msg` on
  `discord_members`). Live 2026-12-03 (bot v15). The 17 earlier members' intros got the button too, through
  `discord/intro-buttons.mjs` (run it again if posts ever lack the button; it only touches posts without one).
- 2026-12-03 David: the campus-channel post no longer says "so there are N of you now" (it went stale as people
  joined), and the quoted intro sits right under the "just joined" line with no blank line. Bot v16. The 18 existing
  campus posts were edited to match; editing an intro also tidies an old-style post.
- 2026-12-04 David: no limit on campus organizers per university any more (was 5, MIT 15). The admin switch that
  stops a university taking new organizers stays (Universities tab, "Taking new ones"). Migration `no_organizer_cap`;
  the sign-up page no longer greys out "full" universities, and the admin page lost the limit inputs. The
  `organizer_caps` table and `admin_caps`/`admin_set_cap` are still in the database, unused.
- 2026-12-04 David (layout 2026-12-05): your reach is back under the personal link, centred: a big gold N with
  "joined from your link" beside it, then "M total downstream, across K universities." Shown at zero too (0, 0, 0),
  no "Nobody has joined" line. "total downstream" is dotted-underlined: hover (computers) or tap shows what it
  counts (DOWNTIP in index.html). Numbers come from
  `entry_json` (`invited`, `downstream`, `chain`; confirmed sign-ups only) and refresh every 30 s. Hidden with the
  Sharing switch. No milestones or progress bar on purpose (David: too gamey). The old sky picture stays on `reach-graphic`.
- 2026-12-04 David: Discord user ayans1 was let in by hand to NYU (Member + NYU roles) with no email and no intro.
  That made the NYU campus (role, #nyu channel, saved in `discord_unis`), so later NYU joiners land there as usual.
  They are not in `discord_members` (it needs an email), so Discord counts leave them out and "Edit my intro" won't work for them.
- 2026-12-04 David (live 2026-12-04): admin tabs are Overview, Sharing, Analytics, Universities, People,
  Settings. Sharing: "Top personal links" (ranked; direct, downstream, opens, buttons), the share-button counts, and
  "Links we hand out". Analytics: a U.S. map of where visitors are, top places, countries, then Visits. The
  confirmation-rate-by-university table is gone. Visits now keep an approximate place: the page asks `/geo`
  (functions/_middleware.js, Cloudflare's `request.cf`) and passes city, state and a point rounded to 0.1° to
  `log_visit` (migration `visit_location`). The About page's Analytics paragraph says so. The admin map's outline is
  `assets/usmap.js`, copied from index.html's MAP_LAND/MAP_EDGE.
- 2026-12-04 David: the short popups (Sign in, faculty "Get notified") stay a card sized to their text on phones;
  only the sign-up popup fills the screen. They also never show the "more below" fade. Before, Sign in's "Check your
  email" on a phone was a full-screen black box with its last line faded out. Pitfall: a modal dialog needs
  `height:fit-content`, not `auto`, or it stretches to the full screen.
- 2026-12-04 David (live 2026-12-04): Sign in on the main page emails a 6-digit code, not a link, in its own email ("Your sign-in
  code"). send-code with `signin: true` calls send_signin_code (service role only); the page trades address and code
  with signin_with_code for the entry (and its edit token). 30 minutes, 5 tries, one code per 30 s, limits shared
  with the confirmation email. An unknown address gets the same answers as a known one. A right code also confirms an
  unconfirmed sign-up. Test addresses work too (mail_to sends to the test inbox). Admin sign-in is still a link.
- 2026-12-05 David (live 2026-12-05): the poll has no "Other" answer any more; each question has four. The 5 people who
  had picked it lost just that answer (the question is unanswered for them) and the 3 typed comments were deleted;
  they can answer again by editing their sign-up. A trigger (`signups_no_other`, migration `no_other_answers`) strips
  "Other" and `<question>_other` from anything saved, so an old open page can't bring it back. The admin page's
  written answers and the CSV no longer have Other columns.
- 2026-12-05 David (live 2026-12-05): the Instagram story window has three steps: share or save, add a link sticker
  and paste your link, tag @ourfuturesfirst. Pressing Instagram copies the personal link right away (while the tap
  still counts, so the Share button's own tap stays free for the share sheet). Tags only help if someone on the team
  reposts tagged stories from the account. The link copied for stories (and the window's Copy link) ends in `&s=i`, so
  opens from stories count as Instagram on the admin Sharing and Analytics tabs (migration `instagram_link_source`).
- 2026-12-06 David: the third Instagram story choice (was the paper background with one gold line) is now a two-slide
  story from David's mockups: cream paper over a watercolour dawn (`assets/story-bg-dawn-1/2.jpg`, the mockups with the
  words taken out), slide 1 "We deserve a say in our future.", slide 2 what we are plus the signer's own reason (a box, "Why you joined", in
  the story window, our wording by default, kept in the browser as `off_story_quote`, max 240 characters). No link on the
  picture: the space under the reason is for Instagram's link sticker. Share sends both PNGs to the share sheet; whether
  Instagram takes two at once from it is untested on a real phone. Preview `tools/story.html?k=2&slide=2&quote=...`.
- 2026-12-05 David: every share button now tags its link: Copy `s=c` (new), Text `t`, WhatsApp `w`, Threads `h`,
  Instagram `i`, phone share sheet `n`, invitation email `e` (migration `copy_link_source`). Only a link copied by hand
  from the box is untagged. Admin Sharing tab: one "By channel" table (shares, opens, opens per share) and a 14-day
  column chart replace the three bar cards; Analytics' visits per day is the same column chart.
- 2026-12-05 David (live 2026-12-05, bot v20): once someone is in the Discord (their code, or a core team Approve), the
  bot DMs them their personal link `?r=<ref>` with its reach (joined from it, total downstream, universities;
  `entry_json`, same as under the link on the site), when their Discord email has a confirmed sign-up, then "Every
  new name makes the letter harder to ignore, so please share your link with your friends and communities!" No
  sign-up: it points them to the site instead. No site-wide totals in it (David). It ends with David's line linking his
  shared template messages Google Doc (`welcome.templates`), asking people to add their own ("add it to this shared
  doc", David 12-06, bot v23). Words in messages.json `welcome`.
  Pitfall: the bot is an interactions endpoint with no gateway connection, so it never hears the moment someone
  joins the server; the DM goes out when they finish joining (verified), which is also when we know who they are.
- 2026-12-05 David (bot v20): the intro box's hint and the "You're in!" message say you can edit your intro later
  (Edit my intro). The #introductions topic in setup.mjs says so too (goes up when setup.mjs next runs).
- **Organizers write at least 100 characters** when joining Discord (`discord_start`, error
  `short_organizer_intro`, and the form's own minimum); everyone else 20 (2026-11-28, David).
- **Admin emails live only in the database** (`admins`, `discord_team`), never in the repo.
- **Writing style:** say "university", not "school"; U.S. only; no middle dot (U+00B7) anywhere on the site or admin page.
- **Bot voice** (2026-11-29, David): friendly and casual, with contractions ("couldn't", "you're"), sentences joined with "since" or "so" rather than chopped short, "we" for the core team. No stiff "could not" or "There is nothing more to do".

- **Bulk email takes the site down if it goes out at once** (2026-12-08, David's session). The reminder went to 664
  people inside one minute (seven `send_reminder_emails` calls in a row). The email service reported about 1,300
  events in the same seconds, and university mail systems opened the links in every copy to check them (about 2,000
  page requests in 20 seconds, nearly all from Microsoft, Amazon and Cisco addresses). The backend's 20 database
  connections ran out and the page showed 0 people for two minutes (20:06:37 to 20:08:43 UTC). The database itself
  was fine. So: **never call a `send_*_emails` function in a loop.** Start it with
  `select public.mail_drip_start('launch')` (migrations `mail_pacing`, `mail_pacing_rate`): first batch now, then a
  batch every 30 seconds by itself until nobody is left. Speed is per minute: the launch goes at 200 a minute (David,
  for 2026-12-09; the fastest there is, about three minutes for 600 people), anything else at 100;
  `mail_drip_start('launch', 100)` to give another. `mail_drip_status()`, `mail_drip_stop('launch')`.
  A new kind of bulk email needs a line in `mail_drip_sender()` (and in `mail_drip_rate()` for its own speed).
- **Mail scanners move the mouse** (measured 2026-12-09 with a temporary probe page, since removed): Microsoft's
  link scanner opened 3 of 3 test emails within 35 seconds in a real 1920x1080 Chrome, fired trusted
  mousemove/pointermove within half a second and ran 40-second timers after 2 seconds, but fired no click,
  pointerdown, touch, key or scroll. Anything a link in an email does must wait for a click, tap or key, never for
  load, mouse movement or a timer.
- **The page keeps the last counts it saw** (`off_board_v1` in the browser, 2026-12-08). If `board()` cannot be
  reached, a returning visitor sees those, not 0, and the page keeps asking (3 s, 6 s, 12 s... up to 30 s). A
  first-time visitor still sees 0 until it answers. **If `board()`'s shape changes, change `BOARD_KEY`'s number in
  `index.html`** so an old copy is never drawn by new code.
- 2026-12-14 David (live 2026-12-14): popup windows flashed narrow. Cause: in the pen
  look every dialog's box and border is one drawn SVG background, redrawn only by a 400 ms timer (the script after
  the pen styles in index.html). A window just opened had no frame until the timer came round, and when its content
  changed height ("Endorse us" to "Thank you!", sign-up to the after-signing view, "Check your email") the frame of
  the old size was fitted inside the new box, so it looked much narrower for up to 0.4 s. Now a ResizeObserver
  redraws the frame before the browser paints, for dialogs, their text boxes, and the two masked buttons; the timer
  stays as a fallback. The SVGs also carry `preserveAspectRatio="none"`. If you add a framed element, add it to `SEL`.

## Open

- 2026-12-08 David's session: live since 20:46 UTC and on `main`: migrations `mail_pacing` and `mail_pacing_rate`,
  `resend-webhook` v4 (tries once more after one to four seconds when the database is busy), the page keeping its
  last counts. No bulk email has been started; David: send nothing before the launch. The launch email is started
  with `select public.mail_drip_start('launch')` once the `launch` migration is live.
- Live has a migration `reminder_email` (2026-12-08 20:05 UTC) whose file is not on `main`.

- 2026-12-08 David: the admin sign-in email (Supabase dashboard, Authentication > Emails > Magic link or OTP) is now
  `supabase/templates/signin.html`, worded for the admin page: subject "Your sign-in link for Our Futures First", button
  "Sign in". Saved live 2026-12-08 20:46 UTC. Before, it had the sign-up wording ("Count my answers"), which made David
  miss three sign-in emails. Only admins get this email. The link opens the main page, where one more button has to be
  pressed. Change the file and the dashboard together.

- Should joining Discord need a confirmed sign-up on the site? Today any U.S. university email gets in, and
  people who have not signed are pointed to the site.
- Core team list (`discord_team`) has one address. Add the others so their codes give them the Core team role.
- 2026-12-06 David: switching Organizer/Member (live 12-06 02:40 UTC: bot `discord` v24, migration `discord_role_switch`). Someone already in who presses a Join
  button in #start-here again gets "Switch to organizer" / "Switch to member" (plus "Use a different email" for the old
  join form) instead of the form, so no intro is re-posted and no "just joined". Discord and the site's "I'd like to
  help organize" stay in step both ways (migration `discord_role_switch`: triggers on `discord_members.lead` and
  `signups.spread`; a site change pokes `.../functions/v1/discord/roles`, empty body, like the milestones poke). Joining
  Discord now also sets the site's organize flag from the choice. Switching never changes whether their name is shown
  on the site. No backfill.
- Pitfall (2026-12-06): an RPC that runs `delete from x` with no WHERE fails through the REST API ("DELETE requires
  a WHERE clause", pg-safeupdate) though it works in the SQL editor. Add `where id > 0` or similar.
- Which page switches are on at launch, and when the gate and Cloudflare Access come off.
- The About page promises things not built yet (a public comment on your signature, signing without signing up
  first, an early-December email). Build them or soften the words.
- 2026-12-06 April: campus posters (pushed and live 12-06). A confirmed
  signer sees "Print a campus poster" under the share buttons; the window offers April's two Canva posters, used as
  pictures (`assets/poster-bold.webp`, 3:4, black and gold with the date, its Canva yellow recoloured to #D3993B and
  its "4PM" repainted as "3PM"; `assets/poster-stars.webp`, US Letter, gold night sky), with Download (PNG) and Print.
  `assets/poster.js` only paints over the picture's QR code and draws the university's own in its place. The QR code
  opens a named link that belongs to the signer's university, `?l=p-<domain with dashes>` (e.g. `p-mit-edu`, label
  "Poster: MIT", `made_by` "poster"), made on first use by `poster_link(p_token)` (`20261206200000_poster_link.sql`).
  Scans and sign-ups then show per university under the admin page's "Links we hand out" and Sources.
  `assets/qrcode.js` is qrcode-generator 1.4.4 (MIT licence), copied from cdnjs. Preview without signing up:
  `tools/poster.html?design=bold&l=p-mit-edu`; `tools/poster-story.html` and `tools/poster-post.html` draw the gold
  poster at Instagram story and post sizes. The migration was applied to live on 12-06, a
  little after the push; if the database can't be asked, the page works out the same link itself.
  Open: the gold poster says December 9, 3PM ET while the site's countdown `RELEASE` is
  December 7, 3pm ET.
- 2026-12-06 April (pushed 2026-12-06): story previews, on top of David's branch `story-options-v3` (merged into main with this work). April's changes, for David to keep
  when merging: (1) headlines are one colour and weight, no gold or italic words (`voiceHead` in
  `tools/story-stardust.html`, the heads in `tools/story-gen.html`); (2) left-aligned: Compass star, Misty quad and
  Campuses in `story-gen.html`, and the site's own Hourglass and Ribbons stories (`assets/story.js`, "editorial");
  (3) the "Why I joined" slide has an accent bar beside the reason, no quotation mark and no rule under it
  (`story-gen.html`, `story-why.html`); (4) Eclipse in `story-stardust.html` is redrawn after April's Canva poster
  (eclipse high up with a bead of light, "Our Futures First" in EB Garamond, three facts with icons, one line bottom
  left; denser corona dust and dust clouds; no Canva picture used). `tools/stories.html` is a contact sheet that loads
  those pages and shows every slide small. Also (5) every first slide has a "NEXT" arrow (`nextTag` in
  `story-gen.html` and `story-stardust.html`; `opt.next` in `story.js`, used only by previews through
  `tools/story.html?next=1`), and (6) the eclipse uses the site's story faces on both slides (EB Garamond title, Nunito Sans small type).
  Times are 3 PM ET everywhere (April): the eclipse's facts say "9 December 2026 / Letter out 3 PM ET / Campuses
  nationwide", and `assets/poster.js` paints a "3" over the Canva picture's "4PM". Open: these say December 9 while
  the site countdown is December 7, 3pm ET.
- 2026-12-06 April (pushed 2026-12-06): the Instagram window offers five two-slide stories, April's choice from
  David's previews: Map light, Map dark, Dawn dust, Night quad, Misty quad (`assets/story-set.js`, loaded after
  `assets/story.js`; `STORY_BACKGROUNDS` is now these five). David's two-slide window from `story-options-v3` is merged
  into `index.html` by hand (the "Why you joined" box, `off_story_quote`, both slides shared or saved), and every story
  uses it: slide 2 is "Why I joined" with the signer's words beside an accent bar. The map stories draw the live board
  (`storyBoard()`). Slides are JPEG now (a photo took 3 s to pack as PNG and came out at 4 MB). The three earlier
  stories stay as `storyImageOld` / `storySlidesOld` for previews. The small labels "OUR FUTURES FIRST" and "WHY I
  JOINED" are one gold everywhere: #D3993C on dark slides, #A8731C on cream. `tools/stories.html` shows the five, a
  dark Dawn dust kept only there (`?id=dawn-dust-dark`), and the ones not on the site (Eclipse, Campuses, Hourglass,
  Ribbons, Dawn); `tools/story.html?k=0..4` or `?id=` draws any of them full size. The drawing code for these stories
  now lives twice (David's preview pages and `story-set.js`): change `story-set.js` for the site.
- 2026-12-06 David: poster QR codes now open the signer's own personal link tagged as a poster, `?r=<ref>&s=p`
  (not the per-university `?l=p-<domain>` link), so poster sign-ups count toward the signer's reach. The admin page
  shows `s=p` as "Campus poster" (Sources, Sharing, visits). Visits and sign-ups keep any one-letter tag already;
  migration `20261206230000_poster_source.sql` (log_event learns `p`/`poster`, so poster-tagged opens keep their
  channel and opening the poster window counts as a share) is needed only for the Sharing tab. April's `poster_link`
  function and the `Poster: <uni>` link rows stay in the database, unused by the page.
- 2026-12-13 David: a hand-written word after `s=` is tracked (`ourfuturesfirst.org/?s=anno`). Before this, only one
  letter was read (`s=c`, `s=i`, ...), so `?s=anno` was dropped and the visit counted as direct. `qTag` in `index.html`
  keeps the word (2 to 31 characters, letters, digits, hyphens, lowercased) as the named link `s-<word>` in
  `visits.link` and `signup_sources.link`; no migration, no row in `links`, a real `?l=` wins. `admin.html` `srcOf`
  shows it in Sources as kind "Source tag" and the Sankey counts it under "Links we hand out". Readable names live in
  `TAGN` in `admin.html` (anno, mail, slack, discord, ...); a word without a name shows as `?s=word`. Add a name there
  when a new tag is handed out. Query: `select count(*) from visits where link='s-anno'`.
  Same day: a hand-written `?v=8` (any `?v=` number or short word) is kept the same way as the link `v-8` (`qLink` in
  `index.html`), shown in admin as "?v=8 link". This was written on 2026-12-09 but never reached main, so nothing
  with `?v=` or an `s=` word was recorded before 2026-12-13 07:26 UTC.
- 2026-12-06 David: the letter release moves to Wednesday 2026-12-09, 3 PM ET (20:00 UTC). Changed on the site:
  countdown `RELEASE`, its fallback text, and the About page's "Our plan" paragraph and timeline. This settles the
  Dec 7 vs Dec 9 mismatch with April's posters and stories (they already say Dec 9). Still says Dec 7: older notes
  above, and `tools/story-candidates.html` (an unused preview page).
- 2026-12-07 April: slide 1's sentence may be up to 200 characters (`STORY_SUB_MAX` in `story-set.js`, and the `storySub` box), not 140:
  the quads' own sentence is 172 and was being cut mid-word. A default longer than the limit gets cut, so keep the limit above every default.
  `tools/story.html` takes `&title=` and `&sub=` to preview typed slide 1 text.
- 2026-12-06 April: "Share to Instagram" hands the two slides to the share sheet last first (`storyShare` in `index.html`), because
  Instagram posted them backward (slide 2 before slide 1). Not yet confirmed on a phone; if they now come out reversed, undo it.
- 2026-12-06 April: Instagram window. The "Why you joined" box is the site's own text box (a lighter fill, because the
  window is lighter than the page), its label left-aligned right above it. Our wording shows in the box as grey example
  text; "Use our wording" puts it in as real text. The default reason is "I joined because I believe students deserve to
  have a say in the future. If you’re concerned too, read the letter and add your name!" and the second slide's
  sentence is "Our Futures First is a student-led open letter calling for a safe pace for AI development." (no
  "international agreement"), in `story-set.js`, `story.js` and the preview pages.
- 2026-12-06 David: front-page intro now says "launches on Wednesday, December 9th at 3pm EST", and the line under it
  (desktop and phone copies) is "Sign up to join our network, and we'll notify you once the letter releases!"
- 2026-12-06 David: the letter's intro (above the letter) is now "This is the latest version of the letter. We will continue
  updating the wording as we receive input from everyone."
- 2026-12-06 David: the map stories always show the latest map. `drawStory` redraws a map story whenever the board
  changed since it was drawn (any university's count, or a new one), checked each time the story window opens or a
  story is picked.
- 2026-12-06 David: the default "Why I joined" reason is "I joined because I believe students deserve a say in the
  future. If you’re concerned too, read the letter and add your name!" (`STORY_QUOTE` in `assets/story.js` and
  `assets/story-set.js`).
- 2026-12-06 David: the #resources pinned guide no longer ends with "The core team will post flyers, talking points
  and how-tos here as they're ready. Reply to any of them in a thread." Removed from `resourcesPin` in
  `messages.json` and edited in the live Discord message (12-06 ~23:55 UTC, via a one-off edge function that patched
  only that message; it is back to a no-op). Only `discord/setup.mjs` posts that text, so no bot redeploy was needed.
  Running the full `setup.mjs` from main could undo live changes not on main yet (e.g. #announcements visibility).
- 2026-12-06 David: slide 1's title and subtitle can be rewritten in the story window (Title and Subtitle boxes, prefilled
  with the story's own words; kept per story in this browser as `off_story_text`; Use our wording resets). Titles wrap
  and shrink to fit (`head()` in `assets/story-set.js`; `TEXT` holds each story's defaults). Both quad stories now say
  "Our Futures First" (gold title) over "AI companies are racing to build superintelligence. As the generation that
  will live with the consequences the longest, we call for our government to put our futures first."
- 2026-12-05/06 April: outreach emails to campus groups each carry their own named link, slugs `e-<school>-<kind>-<name>`
  (kind: gov, dems, gop, tech, labor, ea, ais), labels "Email: …", `made_by` "April (outreach emails)", inserted as data
  with `supabase db query` (no schema change). 282 club emails went out Dec 5; 49 AI-safety-group emails Dec 6 (26
  single, `e-<school>-ais-<name>`; 23 one-per-university letters with organizers cc'd, `e-<school>-ais-all` and
  `e-wisc-ais-people`). Five `e-` links were made for emails never sent; they are listed in `OUT_UNSENT` in admin.html.
- 2026-12-06 April: admin Sharing tab has "Outreach emails" above "Links we hand out": one row per batch (emails,
  opened at least once, opens, sign-ups, confirmed, sign-ups per email), worked out in the page from `admin_links`
  by slug kind, so no database change. A new batch needs a new kind word in the slug and a row in `OUT_KINDS`.
- 2026-12-07 David ("superimposed"): the map stories' slide 2 is on the same plain paper / night ground as slide 1,
  not slide 1 blurred, so no ghost of the headline and map shows behind the reason.

- 2026-12-07 (April): About page copy replaced with April's new text. "Why does the letter center around..." is now about stopping AI from building more advanced AI (anchor is still `#pacing`); new section "What happens on launch day?" (`#launch-day`). The timeline, the graduation chart and the JS-built contact list (still includes Discord) were kept. The pasted copy said launch is Dec 7 in "Our plan"; the page keeps Dec 9, 3pm ET.
- 2026-12-07 April: admin Outreach emails table has three Dec 7 rows: `e-st-…` (states with few or no sign-ups: clubs, papers, student governments), `e-st-…-p`/`-p2` (officers found on those clubs' public pages) and `e-jl-…` (organizers Jason flagged "April/David to reach out"). The Slack DM row now says Dec 6.
- 2026-12-07 David: "Who can take part?" is removed from the About page. Nothing linked to it.
- 2026-12-07 David: the "Discord member count" switch (`discord_count`) is gone from the admin page, with its page
  code (`paintDcount`, `.dcount`). It only labelled "Join our Discord" buttons outside the after-sign-up box, and none
  were left, so it did nothing. The `page_switches` row and its name in the check constraint stay in the database
  (harmless, nothing reads them); drop them in a later migration if wanted.
- 2026-12-08 April (LOCAL DRAFT, not committed, not on live): launch day. A page switch `launch` (off by default) turns the
  site into its released state: countdown gone, "signing an open letter", the counter is Signatures (starts at 0), the
  big button and the form say "Sign the letter", the letter shows "final letter, released December 9". Someone who
  confirmed before launch has to sign: the button on the page (`sign_letter`) or the link in the launch email
  (`?sign=<key>`, `sign_with_key`), which signs as the page loads and signs that browser in (April's choice). A new
  sign-up is signed the moment it confirms (trigger). A signer can add a public comment (280 characters, word screen
  only), shown under their name on the list. Migration `20261208210000_launch.sql`: tables `signatures` and
  `launch_mail`, `launched()`, new `board`/`recent_signups`/`signer_number`/`entry_json`, `launch_email`,
  `send_launch_emails(p_max, p_test)` (Resend batch endpoint, 100 a call; never run, not even locally).
  2026-12-09 April: `launch_email` reworded in the migration file: opens with why they got it ("…Now is the time to
  sign the letter, shown below, to ask the U.S. government to put our futures first."), then the letter, the button,
  and "Lastly, thank you! Over N students from N universities (including you!) … We truly believe students can play a
  meaningful role in shaping a safer future." Subject is now "[LETTER RELEASE] Confirm your signature!". Tests of the
  wording went to April from live as one-off sends (no function or row added on live).
  Later the same night: opening reworded ("…interest in signing an open letter… Now is the time to sign and ask the
  U.S. government to put our futures first."), and the button is slightly larger with a 4px corner radius.
  Then: opening is "Thanks for your interest in our open letter calling on the US government to slow AI development!
  It’s ready to be signed below:" and the last paragraph starts "Again, thank you!".
  Then: a line after the button asking for an Instagram story ("…from a template on our website!"), and a "Poll results"
  section at the end: all six questions with bars and percentages, counted when each email is built (confirmed,
  non-test answers, as a share of those who answered that question). The question list is copied from `var Q` in index.html.
  Then (same night): the poll results are pie charts, not bars: one picture per question from
  `assets/email/poll-<id>.png` on the live site (drawn from the counts that night; redraw before the send if the poll
  moved), with a colour legend and percentages counted when the email is built.
  Then: the email is 700px wide (was 560px) and the pies sit in two columns (inline blocks, 312px each) that stack
  to one on a phone.
  Pitfall found: never add a column to `signups` (sweep_unconfirmed copies whole rows; every new sign-up then fails).
  Rehearsal: `tools/launch.html` with `supabase/launch-dev.sql` (local only; emails are kept in `dev_launch_mail`, not
  sent). Open: mail scanners that open links would sign for people; comments have no admin hide; Discord milestones and
  the admin page still count sign-ups, not signatures; the About page still says "early December".

- 2026-12-08 April: letter text replaced again ("…Unconstrained powerful AI casts a shadow on this future by threatening catastrophe and the disempowerment of humanity. / We demand the U.S. government prevent AI from automating its own development. We will not gamble our lives on an unsafe technological race. We must put our futures first."). Still split at "We demand"; "Last updated" says December 8. Not changed: `tools/story-stardust.html` and `social/templates/posts.html` still quote the older wording. Committed by index blob so the launch-day draft sitting uncommitted in the working tree was left out.

- 2026-12-08 April: About page copy updated again (Who are we, the pacing section, Why can't I sign, How can I help, launch day now says "On December 9 at 3pm ET… a single button for signing"). The pasted copy had an unfinished "… greatly amplify reach #wip" fragment in the launch day paragraph; it was left off the page. "Our plan" keeps Dec 9. `tools/story-stardust.html` "From the letter" now quotes the December 8 letter wording.
  Arriving from the launch email (`?sign=`, `body.fromemail`, still local draft): the headline is "Put our futures first.", the
  letter text replaces the explanation under it (the letter section below is hidden), and `signMoment()` writes the
  signer's name in gold script (Mrs Saint Delafield, added to the Google Fonts link), draws a line under it, and sends
  gold dust to their university's star; the count shows one short until it lands. Reduced motion: shown at once.
  Later the same day (April): after launch EVERYONE sees "Put our futures first." with the letter text as the heading, the
  sign button, "Already signed up?" and "Faculty or staff?" right under the letter (moved there by `placeVoice()`), and
  the explanation paragraphs under that; the separate letter section lower down is hidden while launched.
  Also: the letter at the top carries a gold "The letter" label and gold quotation marks; the map starts level with the
  title; beside the written signature is "Share to three friends!" with an email box (same `send_invites` as "Email your
  friends", via `sendInvites(box, msg, src)`).
  Later still: title is "Put Our Futures First" (no full stop); the "The letter" label is gone and the letter sits in a
  gold-framed box with the sign button the same width under it. Until the visitor has signed (wide screens), the
  explanation paragraphs run across both columns and the map is centred on the letter's box with the counts hung
  under it (CSS keyed on `#sigSign` being hidden; `.bhead` and `.sigview` become `display:contents`).
  Pushed 12-08 to branch `release-day` ONLY (not `main`, so not live); the migration is NOT applied to live.
  Second push to `release-day` the same day: a signed visitor keeps the written signature and the share box on every
  later visit (`sigStay()`, no animation); signature row and explanation span both columns in every launched state; the
  letter and the map (with the counts) share one shaded panel with a gold bar on its left (`.banner .wrap::before`, wide
  screens; on phones the letter alone has the bar). Localhost only: a "Rehearsal: on/off" pill flips the local `launch`
  switch (`dev_admin_set_switch`) and "Panel" opens `tools/launch.html`.
  Third push to `release-day` the same day (April's later choices; these replace the shared panel above): the shading
  and gold bar are on the letter only, not the map. Beside the signature: email box, Send, Copy link and a colourful
  "Instagram story" button; "Email your friends" lower down is hidden after launch (`body.launched #sharePop`), and the
  countdown's empty row is gone so the public comment sits closer. Signing is about twice as fast, scrolls the screen to
  the signature, then opens a thank-you window (`#sigThanks`, `sigThanks()`): big reach numbers (joined from your link,
  total downstream, universities), an email box, and the page's own `#shareRow` (story fan and share buttons) moved in
  while it is open and put back on close, plus Copy link. It opens only at the moment of signing.
  Fourth push to `release-day` the same day:
  - The release moment (`releaseMoment(swap)` in index.html) plays for anyone with the page open when `launch` turns on:
    the countdown's figures grow to the middle of the screen, burst into stars (a canvas), the stars gather into "Our
    Futures First" with "Letter Released" under it, and the words float into their place in the page title while the
    released page rises in. `prefers-reduced-motion` skips it. The countdown holds at zeros for up to 10 minutes past
    the hour and the switches are asked for every 10 seconds near release. Localhost: the "Play release" pill, or
    `?playrelease`, runs a six-second fake countdown first (it leaves the LOCAL `launch` switch on).
    Pitfall: headless Chrome with `--virtual-time-budget` shows this animation in the wrong state; check it in a
    visible browser.
  - Before release the letter's wording is hidden on the page (`body:not(.launched) #letter{display:none}`).
  - A signed, confirmed visitor keeps the written signature on later visits (`sigStay()`).
  - "Help us spread the word" is rebuilt (`#afterHelp`): the organize offer as a gold-barred strip, then three cards
    (`.bands > .band`: `#bandLink`, `#bandStory`, `#bandDsc`) that light up under the pointer, with captions above each
    group of share buttons (`.scap`). `#dscAfter` is no longer moved into `#spread` by the script. Inside the sign-up
    window (`.signdlg`) the cards fall away (`display:contents`) and the old order holds.
  - AN EXPERIMENT, April has not decided to keep it: a sidebar of your own numbers (`#statSide`, `paintSide()`):
    university, how many signed from it, how many from it are in the Discord (only from five up, else the whole
    server), joined from your link, total downstream, universities reached. Beside the cards from 1240px, a strip above
    them when narrower. `#reach` is hidden inside the section while the sidebar shows the same numbers.
  - Neutral hairlines (`var(--line2)`, not gold) above each heading on the about and privacy pages, each results
    heading, the comment box under the signature, and the footer.
  - tools/launch.html: "Play the release moment" button and an X that returns to the page.
  Fifth push to `release-day` the same day (April's later choices; where they differ, these replace the fourth push):
  - The stats sidebar is switched off (`var SIDEON=false` in index.html; its markup and CSS stay, dormant). The reach
    numbers are back in the link card (`#reach`).
  - The cards are numbered and reordered: 1 "Join the community" (`#bandDsc`), 2 "Share your link" (`#bandLink`),
    3 "Post a story" (`#bandStory`). No borders, no hover effect, no captions (`.scap` is gone), no red ring on the
    organize strip. From 1041px, 1 and 2 stack on the left and the story card runs down the right; 701 to 1040px, 1 and
    2 side by side with the story card across below; up to 700px, one column. The desktop layout is kept short on
    purpose (smaller fan cards, reach on one line, flat share tiles).
  - "Email your friends" (`#sharePop`) sits in the link card above the reach numbers and now shows after release too
    (the `body.launched #sharePop` rule is gone). Its "0/20 people" counter is hidden.
  - Thank-you window (`#sigThanks`): no border, wider, "Send it to three friends!" with the email box first, then the
    reach numbers, share buttons and Copy link. The placeholder ends with classmate@ the signer's own university domain.
  - Beside the signature the button reads "Instagram" with the icon, and the row wraps on narrow widths (container
    query on `.sigshare`).
  - The star burst lands exactly on the title's letters, with softer stars and a slower fade.
  - All the neutral hairlines from the fourth push are removed again.
  - Sixth and seventh pushes: the three sections have NO boxes now (the one-panel-with-lines version lasted one push).
    Each sits on the page with a grey hairline running out from its title (`.band>.blab::after`), and the numerals
    read "1.", "2.", "3.". Pitfall: `#bandDsc` has its own padding rule inside the desktop media query, so any rule
    that resets `.band` padding must name `#bandDsc` too or section 1 sits indented.
  - Seventh push also brings main's letter wording ("lead a global agreement", 11d35ed) and its
    tools/story-stardust.html into `release-day`; from here the draft is rebuilt on top of origin/main, not 5418c01.
  - Eighth push (April, 12-08 evening): the three sections are outlined again, layout "F4": a thin rounded outline
    (20% of `--ink`) around each, its numbered title centred on the top line with the page background behind it
    (`.band>.blab` has a negative top margin and `background:var(--bg)`), so the page background must stay `--bg`
    there. The grey hairline from each title is gone.
  - Ninth push (April, 12-08 evening): in "2. Share your link" the reach numbers open the box, above the personal
    link, and are larger on computers (52px number); the story cards are 154px wide on computers (`#storyFan`
    min-height 318px, see the pitfall below). After launch the "Sign the letter, then pass it on" line is gone (the
    whole `.formnote` / `.formnote-m` paragraph is `.prelaunch` now), the comment box sits 30px under the text above
    it (`body.launched .wrap.voice.voice2:has(#sigComment:not([hidden]))`, which has to beat the 36px
    `.voice:has(#helpHere:not([hidden]))` rule) and 56px above "Help us spread the word". In the thank-you window the
    three reach numbers sit above "Send it to three friends!".
  - Pitfall: `.fan button` cards are positioned absolutely, so lowering `#storyFan`'s min-height without shrinking
    the cards makes them overlap the Instagram button.
- 2026-12-08 David (on `release-day`, local commit, not pushed): after launch the letter has its own **Letter** tab
  (`#tabLetter`, `.postlaunch`) next to Interest. The Letter tab (`#letter`, or the bare address after launch, so the
  launch email lands there) shows the title, the letter, the sign button and the signature; the Interest tab
  (`body.inttab`) shows the "Join students nationwide signing an open letter" headline and explanation with the button
  under them. `letterTab()`/`markTabs()` decide this; `placeVoice()` moves the button by tab; the launched grid CSS is
  keyed on `body.launched:not(.inttab)`. Signing from the Interest tab jumps to the Letter tab for the signature.
  The row under the button reads "Already signed? Sign in" after launch (still "signed up" before), and "Faculty or
  staff? Endorse us" sits beside it whenever the letter is out: `supOn()` is now `faculty` switch OR `launched()`.
  Same day: Letter is the first tab and the home page after launch (the logo links to `#letter` once launched).
  Same day: opening the Letter tab plays an entrance (`body.lintro`, set once in `markTabs()`): title and letter first, the
  sign button at 1.9s, "Already signed?"/"Faculty or staff?" at 2.5s (now centred under the button), then the map and the
  rest of the page fade in at 3.1s. Skipped for reduced motion, the email link (`fromemail`), the release moment, and a
  page that took over 6s to learn it is launched. After launch on one column (<=920px) the map is centred with the two
  counts in a centred row under it.
  Later (David): slower, and the letter's words come in before its box: title 0s, words 0.7s (2.4s long), then the
  shaded box, gold bar and quotation marks at 3.3s, button 4.8s, links 5.6s, rest 6.4s. The quotation marks are curly
  Prata ones (were Tenor Sans, which looked like slashes).
  Then faster again (David): title 0s, words 0.25s, box 1.2s, button 1.8s, links 2.2s, rest 2.6s; done by about 3.6s.
  Then (David): the Letter tab title is "Our Futures First" (no "Put"), centred, with a centred grey line under it
  (`.sigdesc`): "Students at universities across the country wrote this open letter to the U.S. government. Read it, then
  add your name." On wide screens it spans both columns and the letter, button and map move down a grid row.
  Then (David): after launch the star banner picture (`.hero-art`) is hidden on every tab and the banner's negative top
  margin is reset (`body.launched .hero-art`). Before launch it still shows.
  Then (David): the line under the Letter tab title is now his text: "Our Futures First is a growing network of university
  students nationwide united by concern about the pace of AI development. Our first initiative is an open letter asking
  the U.S. government to lead a global agreement preventing AI from automating its own development."
  Then (David, 12-09): the staggered entrance is gone (it read as a template/AI pattern). Now one move: the page is there
  at once, the letter's words fade in, then the gold bar draws down the left of the box while the box fills in and the
  quotation marks fade in (`body.lintro`, done by about 2s). The big sign button has no shadow, on hover either.
  Then (David, 12-09): the sign button no longer lifts on hover; it turns a darker red instead.
- Look (David, 2026-12-09): the site now opens in the light theme on the "Paper" background (`--bg:#F6F1E7`, `--card:#ECE4D4`, `--pop:#FBF8F1`, set on `<html data-theme="light">`). Titles, headings and the letter are in Source Serif 4, everything else in Public Sans; Prata, Tenor Sans, EB Garamond and Nunito Sans are gone. Provisional while David keeps iterating on the design.
- Look (April, 2026-12-09, release-day only): the accent is blue (`--accent:#4A72C8`, chart colours `--c1/4/5/8` to match; the
  Discord button uses it too). One flat four-point gold star everywhere: logo (`.star2`), map markers, favicon
  (`assets/favicon-star.svg`), and set into a gold rule under the title (`.sigtitle::after`). The letter is centred in a fine
  double gold frame with the star in its top line; no left bar, shading or quotation marks. The signed name is in Source
  Serif in ink over a plain gold rule (no handwriting font, glow or pen). Sharing sections sit under one gold rule each,
  no boxes. Every popup is a rectangle with one gold line, light shadow, frosted cream backdrop. Instagram buttons are a light
  yellow-orange-pink-violet gradient with white words (the quiet grey version was tried and dropped).
- Poll (April, 2026-12-09): after launch the sign window shows no question card at all (`body.launched #pollCard`), the two
  written questions included. Signed-in people answer or change poll answers on Results by tapping an answer under a
  chart (`answerHere`, saved with the existing `update_interest`; no schema change). `askable(k)` is the old role rule;
  `asked(k)` is false for poll questions once launched.
- QR (April, 2026-12-09): beside Copy in "Share your link" is a small picture of the person's QR code; tapping it opens it
  large with Save image. The link carries `s=q`; admin Sources has no label for `q` yet.
- Organizers (April, 2026-12-09): the "I'd like to help organize this at my university" row has no gold bar or shading.
  When an admin has closed a university to new organizers the option is hidden; the page never says "We aren't taking
  on campus organizers" (`renderLead`).
- Comment (April, 2026-12-09): the public comment under the signature saves itself on leaving the box, never while
  typing (`comSave`). The Save button is back, to the right of the box; it does the same save.
- Lists (April, 2026-12-09): your own row in the bar lists (`.bars li.me`) has no box; name, count and bar are the accent
  blue and a 16px gold star sits before the name. In "Share your link" the link box, Copy and the QR picture are all 42px
  tall.
- QR (April, 2026-12-09): `drawQr` draws every square on whole pixels; the small picture is drawn at the screen's pixel
  size with error correction L (fewest squares) so it stays sharp at 36px.
- Signed block (April, 2026-12-09): the name is at the left and the signature number large at the right (`#sigNo`, "No. 51"
  with "Counted for <university>" under it), both on one gold rule; the share row and comment follow below. `#sigNo` is
  filled from the text of `#sigMeta` (`paintNo`), which stays in the page, visually hidden once a number is shown.
- Sharing (April, 2026-12-09): Text, WhatsApp and Threads are gone from the page and the thank-you window (`#shSms`,
  `#shWa`, `#shThreads` stay in the page, hidden). The thank-you window leads with the personal link (`#thLink`, Copy, and
  Share where the browser has a share sheet) in place of the email box (still in the page, hidden), shows a "Join our
  Discord" button between Instagram and the poster (`.thonly`), and has no "Copy link" at the bottom.
- Removed from the page (April, 2026-12-09): the public comment box under the signature (`#sigComment`) and "Email your
  friends" in the "Share your link" card (`#sharePop`). Both are still in the page, hidden with CSS; existing comments
  still show on the list. Then "Share to three friends" beside the signature became the personal link with Copy, Share and Instagram too (`#sigLink`, `#sigCopy`, `#sigMore`), so the page now has NO visible email-invite box; `send_invites` is unused from the page, the boxes are only hidden.
- QR (April, 2026-12-09): the QR picture beside Copy is hidden for now (`#btnQr{display:none}`); the code and window are
  still in the page.
- Then (April, 2026-12-09): the whole row under "Share to three friends!" beside the signature is hidden too
  (`.sigshare .linkrow`). Only the words remain, as a small gold label directly above "Help us spread the word".
- Spacing and reach (April, 2026-12-09): the stretch from the signature to the sharing sections is tight (label, heading,
  organizer row close together; about 44px between the signature rule and "Share to three friends!"). "Edit or remove
  your sign-up" sits close under the sharing sections with 48px before Faculty and staff. The reach numbers in "Share your
  link" are three numbers in a row with small capitals (`.reach .r3`, built in `paintReach`), like the thank-you window.
- After launch (April, 2026-12-09): "Help us spread the word" is hidden; "Share to three friends!" (the label beside the
  signature) is the heading of the sharing sections, in the heading serif. The organizer checkbox (`#spread`) and its
  thank-you note (`#leadPop`) are moved by script to the top of "Join the community" (`#bandDsc`, above the Discord line) while `body.launched` is set,
  and moved back when it is not.
- Then (April, 2026-12-09): the rule under the
  signed name is one solid 1px gold line (it used to fade out to the right). Stars before the section numerals were tried and removed.
- Then (April, 2026-12-09): the organizer checkbox in "Join the community" sits close above the Discord line (the 28px
  top margin on `#dscAfter` is dropped there).
- Stories (April, 2026-12-09): three more in `assets/story-set.js` on painted backgrounds, so eight are offered:
  `teal-dust` (story-bg-teal.jpg), `campus-star` (story-campus-star.jpg), `map-blue` (story-map-blue.jpg). `map-blue`
  puts a gold star on the painted map for every university on the live board and prints "N students at M universities";
  the site's map coordinates land on the painting at canvas = site * (.945, .925) + (83, 706). The fan beside
  "Post a story" is held closer together when there are more than five.
- Posters (April, 2026-12-09): the yellow Canva poster is no longer offered. The poster window shows three designs:
  `megaphone`, `earth` (both 1530 x 1980, new pictures) and `stars`. `bold` stays in `assets/poster.js` only for
  tools/poster-story.html and tools/poster-post.html.
- Stories (April, 2026-12-09, later): "map-light", "map-dark" and "misty-quad" are no longer offered. Five remain:
  dawn-dust, night-quad, teal-dust, campus-star, map-blue. The three stories and the two new posters are also on `main`
  (assets, `story-set.js`, `poster.js`, and the script versions and poster grid in `index.html`), pushed there ahead of
  the launch merge at April's request.
- No Interest page after launch (David, 2026-12-09): once launched, the Interest tab is hidden and `#interest` opens the Letter tab, which already has the map, counts, people and universities. The tabs are Letter, Results, About. Before launch nothing changes.
- Poll tab (David, 2026-12-09): the Results tab is now labelled "Poll" and links to `#poll`; `#results` still opens it.
- Poll explainer (David, 2026-12-09): after launch the Poll tab opens with a short paragraph (`.resintro`) saying the answers were collected from December 3 until the letter release.
- Poll on About (David, 2026-12-09, replaces the Poll tab): after launch there is no Poll/Results tab. The poll section (`#viewResults`, now placed after `#viewAbout` in the page) shows at the bottom of About under the heading "Poll", with the explainer under it; `#poll` and `#results` open About scrolled to it. Before launch the Results view works as before.
- No demographics after launch (David, 2026-12-09): the "Who has signed up" charts (`#whoPart`) are hidden once launched; the Poll section on About shows only the poll answers.
- Poll placement (David, 2026-12-09): after launch `route()` moves `#viewResults` inside About, just above the Contact heading (it goes back after About if the launch switch is turned off). People who cannot answer see no "Sign the letter to add your answer" line; the note under a poll chart is hidden unless they can answer.

- 2026-12-09 April (LOCAL DRAFT, uncommitted): launch-day description is one sentence ("…united by concern about the pace of AI development."), full width under the gold bar, with 48px more room above the letter and map on computers. The shared checkout also picked up main's 471a26e (About) and f9f3365 (campus poster "The letter", assets/poster-letter.webp) as uncommitted changes. `_try_layout.html` is a throwaway layout preview (?lay=a / ?lay=b): never commit it.
- 2026-12-09 April (LOCAL DRAFT): after launch the "Your signature is counted for …" line (#countedTop) is hidden by CSS (the element stays, the thank-you animation still aims at it); the launch-day description wraps to two balanced lines (max-width 36em).
- 2026-12-09 April (LOCAL DRAFT, uncommitted): "Slide" scroll animation on computers after the release (style+script block just before </body>, classes body.slide/.slend, .slghost, .slcue). First screen: title and description on top, a wide copy of the letter with the sign button just under it; scrolling (0.9 screen of runway, a spacer inside .banner, .banner>.wrap sticky) slides it into the real letter's place and slides the map and counts in from the right, then swaps the real letter back, so the end is the page's normal layout. Off on phones, reduced motion, before release, Interest/Results tabs, and during body.relin/relhold.
- 2026-12-09 April (LOCAL DRAFT): after release the description under the gold bar is hidden (all screen sizes). Slide animation: 44px between the wide letter and the button, smootherstep easing, 1.1-screen runway, and the drawing glides toward the scroll position (time-based smoothing) instead of jumping with each wheel step.
- 2026-12-09 April: on localhost only, the bottom "Sign the letter" pill (`#signCue`) shows even when this browser has already signed (it then points at the letter) and sits 72px higher to clear the local test pills (`DEVCUE` in the pill's script). The live site is unchanged: hostname-gated.
- 2026-12-09 April: the bottom "Sign the letter" pill is now a paper tag in the letter's double gold frame (cream fill, black serif words, gold arrow) instead of a filled accent pill; the rule sits right after `.signcue svg`. Local only, not committed.
- 2026-12-09 April (LOCAL DRAFT): no rule (gold line and star) under the title after release. Slide animation rewritten: the real #sigLetter is scaled/translated with transform (no copy, no font or width change), so its line breaks never change; #voiceSlot follows its bottom edge. Classes body.slide, .slcue.
- 2026-12-09 April (LOCAL DRAFT): sign popup — no glow on #btnSubmit; "Show my name on the public list" (was "first name and last initial") sits on one row with the year/role choice (#showWrap flex-wrap); "Check your email" has no period.
- 2026-12-09 April (trying looks): beside the "Pill" menu another session added (`html[data-pill]`), the local colour panel has "Pill extras" (`html[data-cuelook]`): seven add-ons that menu lacks (star, small capitals, gold italic, heavier line, double line round, black with gold frame, in the corner). They combine with whichever Pill look is chosen. Local panel only; no look picked yet.
- 2026-12-09 April (LOCAL DRAFT): signature card shows just the university in grey under No. X (was "Counted for X"); 80px before "Share to three friends!"; the three sharing sections are in a fine gold box (title set into the top line); no drop shadows anywhere (popups, menus, tooltips, story pictures, Discord button, pill; the fine frames drawn with spread shadows stay); slide: the letter is opaque so the map never shows through it; the letter fades in once when the page opens. Local panel has a "Pill" picker (html[data-pill]: single, goldline, line, fill, round, ink, gold, text, bar) and shows the pill while previewing (data-pillshow, local only).
- 2026-12-09 April (trying looks): the local "Pill" menu has 14 more looks in the accent colour (`html[data-pill="a…"]`: frames, outlines, soft tints, rings, small capitals, bars). Local panel only; no look picked yet.
- 2026-12-09 April (LOCAL DRAFT): picked up release-day a09aa13..4c6e901 (no Interest tab after launch, Poll on About) as uncommitted changes. No flash of the pre-release page on load: the page remembers the last page_switches in localStorage ofs_sw and starts from them; without a remembered launch it keeps main hidden (html.swwait) until the switches arrive (max 2.5 s). Letter paragraphs fade in on load (frame already there). Slide: the gold rule with star and the description are back on computers and fade in as you scroll (hidden only on phones). "Edit or remove your sign-up" 22px below the sharing sections. Release: quiet version by default (page fades out at zero, released page fades in, letter paragraphs appear in turn); localStorage ofs_relfx="full" plays the old star show.
- 2026-12-09 April (LOCAL DRAFT): the "Sign the letter" pill is now the accent colour, small capitals (mono, 12px, .16em), cut corners (clip-path), no shadow; DEVCUE is off and the local panel no longer sets data-pillshow, so the pill only shows to people who have not signed, locally too. canPoll() is false: no answering the poll after the fact on About. Launch-day room under the description is 80% (22px + 38px). Slide: 1.35-screen runway, softer follow (180 ms), and the first-screen letter keeps 110px clear above the bottom edge (scale .8–1.6).
- 2026-12-09 April (LOCAL DRAFT): letter text fades in on load as two paragraphs (text runs wrapped in span.lfadep at load/release), from 0.6 s, 1.6 s each. Slide: one scroll glides fully between the full letter and letter-and-map (wheel captured, ~1.1-1.6 s ease); scrolling up from further down stops at letter-and-map, a further scroll up glides back; only the fading tail of trackpad momentum is absorbed (max 0.5 s); keyboard/scrollbar stops are finished. Theme follows the launch: dark (as the live site) before release, light after; the quiet release fades the dark page out, turns the background light, then fades the released page in. Gold star (14px) before "Signed", label 4px above the name.
- 2026-12-09 April (LOCAL DRAFT): history.scrollRestoration = "manual" (head script), so a reload always opens at the top on the full-screen letter instead of where you were scrolled.
- 2026-12-09 April (LOCAL DRAFT): slide scrolling is now damped, not a scripted glide: between the full letter and letter-and-map, wheel/trackpad deltas (x1.5) push a target and the page eases after it (time constant 150 ms), clamped at letter-and-map with momentum tail absorbed (<=0.5 s); let go part-way and it drifts (200 ms) to the side you were heading. Scrolling up from below stops at letter-and-map; up again goes back to the full letter. The slide drawing curve is 30% linear + 70% smootherstep so it responds from the first pixel; map/description/rule opacity floor .004 so they stay rendered.
- 2026-12-09 April (LOCAL DRAFT): the slide no longer captures the wheel (it "held the screen captive"): scrolling is native everywhere; the slide follows with the tick smoothing; stopping part-way in the runway drifts (220 ms, after 350 ms idle) to the side you were heading, and any wheel/key/touch/mouse-down cancels the drift.
- 2026-12-09 April: new migration `20261209200000_confirm_code_email_signing.sql` (NOT applied to live yet): the confirmation-code email opens "Thanks for signing!", then "Confirm your email by typing this code on the site.", code with no fill behind it (still Menlo/Consolas pending April's font pick). One test sent to April via a one-off DO block (no live change). `tools/code-email-fonts.html` updated to show the new look.
- 2026-12-09 April (pushed to `release-day`, ~2:45pm ET): after launch the site and sign-in speak of signing, not interest/sign-up: "Edit or remove your signature", "Someone else who'd sign?", sign-in window ("the university email you signed with… opens your signature"), "Signed as", remove/wrong-email/already-signed/invite-skip notes, About plan + help copy (launch-day section is prelaunch-only), "Who has signed", footer "collecting signatures", timeline "Spread the word". Pre-launch wording is unchanged (`.prelaunch`/`.postlaunch` spans or `launched()`). The migration `20261209200000_confirm_code_email_signing.sql` also rewords the sign-in code email ("open your signature"); still NOT applied to live. Restored `body:not(.launched) #letter{display:none}` (the draft had dropped it).
- 2026-12-09 April (~2:55pm ET): APPLIED TO LIVE `20261209200000_confirm_code_email_signing` (recorded in schema_migrations under that version/name): confirmation-code email "Thanks for signing!" / "Confirm your email by typing this code on the site.", sign-in code email "open your signature"; both codes in Arial (Arial,Helvetica,sans-serif), no fill behind the code. Also committed to `release-day`: the afternoon launch-email file `20261208210000_launch.sql` (shorter opening, plain margins, no Instagram line; still NOT applied to live, the release order owns that) and `20261208200500_reminder_email.sql` (already on live, file was uncommitted). Not pushed on purpose: `_*.html`/`_mock/` scratch pages, `social/`, `tools/eclipse-post.html`, and `assets/email/poll-*.png` (release-day has newer pie images; the afternoon launch email no longer uses them).
- About copy for release (David, 2026-12-09, from the "About Page" tab of his planning doc): "Our plan" is now "Timeline" in past tense (the `#plan` id is kept), new Who are we and pacing text (heading now "…stopping AI from automating its own development?"; the aistatement sentence is gone, the graduation chart stays), "What happens on launch day?" removed, and the information paragraph no longer mentions poll answers. "on Discord" in the first paragraph has a hover card (`#dpv`, `.dcard`, computers only; on phones it is a plain link) in the same box as the "total downstream" note; its member count is Discord's own, asked for on first open. The "total downstream" note now ends "and so on."
- 2026-12-11 David: About, "Who are we?" now opens "Our Futures First is led and organized by university students across the country." (was "…was started by a group of students at MIT."), from the About Page tab of his Postlaunch doc. That tab still says "staff/faculty endorsements"; the site keeps "faculty endorsements" (his faculty-only rule of the same day).
- 2026-12-13 David: About, "Who are we?": the first paragraph now ends "...on our Discord server." (", where we plan to coordinate future events" removed).
- 2026-12-13 David: About text is the size of the text on the statement page: paragraphs and list lines 16px (were 19.5px, April's "larger reading sizes" in the pen design), section headings 25.6px like "People" and "Universities" (were 27px). The Poll heading on About reads "717 students" after the release (was "717 people").
- 2026-12-14 David: About pacing text follows his Postlaunch doc again ("an early step towards recursive self-improvement", "…research and development at Anthropic has sped up by 1.9x, with employees self-reporting a 12x speedup…", "we could see progress that outpaces human understanding and steering"). About links: "the list" is now `#people`, which opens the statement page at the People and Universities lists (`toList()` repeats the scroll while the page settles; `#interest` only opened the top of the page); `#who` and `#pacing` are in `ANCH`, so those addresses open About at their headings. The doc still says "staff/faculty endorsements"; the site keeps "faculty".

- 2026-12-08 April: letter wording changed again the same day: "casts a shadow over this future" and "We demand the U.S. government lead a global agreement preventing AI from automating its own development." Story tool "From the letter" follows.
- 2026-12-08 April: SEO. The page title is "Our Futures First: Student Open Letter for Safer AI"; index.html carries a JSON-LD block (WebSite + Organization, Instagram and X in sameAs) after the canonical link. `robots.txt` and `sitemap.xml` are in the repo root and in the middleware SITE and OPEN lists; update the sitemap's lastmod when the page changes a lot. Cloudflare adds its own content-signal lines to robots.txt. Google Search Console is verified by DNS; Bing Webmaster Tools was imported from it. On launch day, request indexing of https://ourfuturesfirst.org/ in both.
- Stories and posters (April, 2026-12-09): `main` now has the launch-day story set and posters ahead of the launch
  merge. Stories offered: dawn-dust, night-quad, teal-dust, campus-star, map-blue ("map-light", "map-dark" and
  "misty-quad" are no longer offered but still drawn by id). `map-blue` puts a star on a painted map for every university
  on the live board and prints "N students at M universities". Posters offered: megaphone, earth, stars (the yellow
  "bold" stays in `assets/poster.js` for tools/ only). `release-day` has the same files, so the merge should be clean.
- 2026-12-09 David: a fourth campus poster, "The letter" (`letter`, last in the poster window, which now shows four
  across). It is the site's dark page with the whole letter, "680+ signups", "100+ U.S. universities", a plain gold
  star and a "Sign the letter" button. Unlike April's Canva posters it is drawn in code: `tools/poster-letter.html`
  is the source and `assets/poster-letter.webp` (3060 x 3960, QR box left empty) is its export; `assets/poster.js`
  draws the signer's own QR code into the box as for the others. Pitfall: the letter wording and the two counts are
  baked into the picture, so when either changes, edit the tools page, export again (steps in its first comment) and
  bump `poster.js?v=`. `release-day` does not have this yet: its merge needs `poster.js?v=8` and the four-column
  `#poster .pair` rule from `main`.
- 2026-12-09 David: the About page no longer says "You can optionally attach a public comment to your signature."
  (`index.html` on `main`; the comment box is gone from the page). Pitfall: `release-day` still has this sentence in
  its About text, so drop it there too or it comes back at the launch merge.
- Story "The letter" (David, 2026-12-09): the story window offers one story, on plain paper, and no background
  picker (David: "it should just be this one, either 2 or 3 pages"). `SET` in `assets/story-set.js` has that one entry;
  nine watercolour grounds (`LETTER_SET`) and the five stories offered before (`PRE_SET`) are still drawn by id but not
  offered. Slide 1 is a gold star, "AN OPEN LETTER FROM STUDENTS", the site's map in light mode with plain four-point
  stars, and "700+ students at 100+ U.S. universities signed up early and helped shape this letter." Three slides by
  default (the checkbox `#storyThree`; unticking is kept as `off_story_three` = "0"): slide 2 is the whole letter,
  slide 3 is "WHY I SIGNED" with the person's reason beside a red bar and "Tap to read and sign". Two slides when
  unticked: slide 2 is the letter's first paragraph and the link line. No button is drawn: the foot of the link slide
  is left clear for Instagram's link sticker. The Title and Subtitle boxes are gone from the window. `storySlides`
  takes a sixth argument (3 for three slides).
  - "700+" and "100+" are fixed text (the early sign-ups), not the live board. The letter's wording is also written
    in `story-set.js` (`L_P1`, `L_P2`): change it there when the letter changes.
  - Pitfall: `release-day` no longer loads EB Garamond or Nunito Sans, so every story was falling back to Georgia and
    the system font. `story-set.js` now fetches the story fonts itself the first time a story is drawn.
  - On your own machine, `http://localhost:PORT/?story` opens the story window without signing.
  - Default reason is now "I signed because …" (`STORY_QUOTE` in `assets/story.js`).
- 2026-12-09 April: the scrolling list of universities (`#ticker`) is hidden in the page's CSS on `main` and
  `release-day`, whatever the admin page's `ticker` switch says. Remove the `#ticker{display:none!important}` rule to
  bring it back.
- 2026-12-09 April: "The letter" Instagram story's accents (label, figures, "Tap to read and sign", the bar) are the
  site's blue `#4A72C8`, not red (`L_RED` in `assets/story-set.js`, `?v=16`). The organizer tick box (`#spread .key`)
  has its gold outline again: it was invisible after the row moved out of `.helphere`.
- 2026-12-09 April: "The letter" story's map shows the early sign-ups (a fixed list of 104 universities, `L_EARLY` in
  `assets/story-set.js`, read from live on release day), not the board's signatures so far (`?v=17`).

- 2026-12-09 April (applied to live): the confirmation-code and sign-in-code emails use the site's blue `#4A72C8` for the
  label and the code instead of dark red (`20261209230000_code_emails_blue.sql`). The faculty code, reminder and
  invite emails still use the red. No test email was sent.
- 2026-12-09 April: the text under the ticked organizer box is one paragraph: "Thank you. Your name will be marked as a
  campus organizer on the public list. We'll be in touch through Discord, where you'll meet campus organizers at other
  universities!" (the separate "Next step: join our Discord server" paragraph is gone).

- 2026-12-09 April (applied to live): reach counts start from the release. `reach_start()` returns 3 PM Eastern on
  2026-12-09, and `entry_json` (joined from your link, downstream, chain), `link_downstream` (link milestones) and
  `uni_top_sharers` count only sign-ups confirmed at or after it (`20261209233000_reach_from_launch.sql`). Nothing was
  erased: `signups.ref_by` is untouched. Link milestones someone already reached before the release will not be sent
  to them a second time.
- 2026-12-10 David: link milestone DMs fire again for reach counted since the release, even for someone who crossed
  the same threshold in the interest phase (that note just above is superseded). `link_milestones` rows carry
  `since_release` and the key is (signup_id, n, since_release), so earlier rows no longer block
  (`20261210191500_link_milestones_since_release.sql`). Only future milestones: thresholds already passed since the
  release that were held back are recorded as skipped, never sent. The DM now reads "... keep sending it to your
  friends and communities. To see your exact reach, see here: <link with s=d>. Thank you again for your time and
  energy!" (`MESSAGES.link` in `discord-milestones`). Live 2026-12-10 2:13 PM ET (migration applied, `discord-milestones` v5).
- 2026-12-09 April: all text in the "Join the community" box (tick-box label, thank-you, Discord sentence, member
  counts) has one size, line height and colour (rule on `#bandDsc …` just before `#qrDlg`).
- 2026-12-09 April: "The letter" story's first slide says "Join students at universities nationwide and sign our open
  letter on safer AI." in place of the 700+/100+ sentence (`L_FACT`, `?v=18`).
- Story window tidy (David, 2026-12-09, after launch): the two-or-three-slides choice is the site's own tick row
  (`button.opt.pick#storyThree` with `aria-pressed`, like "Mention my name in the email") without the filled box; it was a
  native checkbox in a bordered grey box and looked out of place. Pitfall: the site's global `.opt` rule gives anything
  with class `opt` a filled box, so the first version picked that up by accident. On slide 3 the reason and its accent-colour bar
  are centred as a block between "WHY I SIGNED" and the link line.
- Story default reason (David, 2026-12-09): "I signed because I believe students deserve a say in how AI is developed. If you’re concerned too, read the letter and add your name!" (STORY_QUOTE in assets/story.js and its fallback in assets/story-set.js).
- 2026-12-09 April: the "Join students at universities nationwide…" sentence above was taken back out the same hour
  at April's word; slide 1 says the 700+/100+ sentence again (`?v=20`). Pitfall hit while doing it: a push built from
  stale scratch files (commit f955149) briefly undid 8baca46 and 6aaa924 on `main` for `index.html`,
  `assets/story-set.js` and this file; the next commit restored them exactly.
- 2026-12-09 April: "The letter" story redrawn (`assets/story-set.js`, `?v=21`). Slide 1: "SIGN OUR STUDENT OPEN LETTER",
  the early sign-up map, and "Unconstrained powerful AI casts a shadow on our future by threatening catastrophe and
  human disempowerment." with gold quote marks at its sides (`L_FACT`; `|` forces a line break, `{…}` is bold).
  Slide 2: the demand on the site's blue, first sentence large (`L_D1`, `L_D2`); it carries the tap line when there
  are two slides. Every slide has OURFUTURESFIRST.ORG and its count (1/3, 2/2 …) at the foot (`letterFoot`). The tap
  line sits 70px higher and the reason on slide 3 sits higher.
- 2026-12-09 April: the redrawn "The letter" story above was taken back off the site at April's word ("unpush for
  now"); the story is as it was before it (`?v=22`). The redrawn version is kept in `_mock/story-set-try.js` on April's
  machine and in commit 91fdadb.
- 2026-12-09 April: the redrawn "The letter" story is back on the site (`assets/story-set.js`). Slide 1: "SIGN OUR
  STUDENT OPEN LETTER" (no star), the early sign-up map at 90%, "Students from 100+ universities helped to shape this
  letter:" (`LDT`), then the sentence in gold quote marks (`L_FACT`; `|` forces a line break, `{…}` is bold). Slide 2:
  the demand on the site's blue (`L_D1`, `L_D2`), with the tap line when there are two slides. Every slide has
  OURFUTURESFIRST.ORG and its count at the foot (`letterFoot`). The tap line and slide 3's reason sit higher.
- 2026-12-09 April: the three-slide story posted to Instagram as 2/3, 3/3, 1/3. The Share button had been handing the
  files over reversed; it now hands them over as 2,1,3 (`storyOrder` in `index.html`), which fits both orders seen on a
  phone ([1,2] posted as 2,1; [3,2,1] posted as 2,3,1). Not yet confirmed on a phone with three slides.

- 2026-12-09 April: the 2,1,3 hand-over did not fix the story order (it posted 3,2,1). Three trials now show the
  hand-over order does not decide it; slide 1 (the heaviest picture) came last each time. `tools/story-order-test.html`
  is a phone test page (four buttons, plain numbered pictures) to find the rule. Delete it once the order is settled.

- 2026-12-09 April: the test page moved to `assets/story-order-test.html`: the site serves only its own pages and
  `assets/` (`functions/_middleware.js`), so a page under `tools/` answers 404 on the live site.
- 2026-12-09 April: in the story window the slides are fanned like a hand of cards (slide 1 in front at the left), not
  side by side; the one under the pointer comes forward (CSS on `#story .frame.two/.three`, just before `#qrDlg`).
- 2026-12-09 April: "Save images" in the story window was reported not to work on a phone. On touch screens it now
  opens the share sheet with every slide (which has Save Images), or, where the browser cannot share pictures (the
  browsers inside Instagram, LinkedIn, Slack), a window with the slides large to press and hold (`storySaveSheet`).
  Computers still download the files. Not yet tried on a phone.
- 2026-12-09 April: the admin page now matches the main site: always the light theme (`data-theme="light"` on
  `<html>`), cream background, blue accent, Source Serif 4 and Public Sans, the site's chart colours. The dark
  values are still in `:root` but nothing switches to them.
- 2026-12-10 April: the Earthrise poster is no longer offered in the "Campus poster" window: it is taken out of
  `POSTER_DESIGNS` in `assets/poster.js` (now Megaphone, Stars, The letter; `?v=9`). Its picture and its entry in
  `DESIGNS` are still there, so `tools/poster.html?design=earth` still draws it and it can be put back in one line.
- 2026-12-10 April: the poster window lays its designs out in three columns (`#poster .pair`), one per design,
  now that there are three. If a design is added or removed, change the column count to match.
- 2026-12-10 April: on the page, the "Spread the word" box (`#storyFan`) now fans out the slides of the one
  story (slide 1 in front at the left), a little larger (170px wide), with a thin even border and a soft shadow
  (`.fan.solo`, `img.fx`, end of `paintFan`). With more than one story it falls back to the old fan of stories.
- 2026-12-10 April: the slide fan in "Spread the word" is spread wider (up to 124px between slides, 6 degree
  tilt; still held closer on a narrow phone) so all three slides show, and the front slide is forced to the same
  170px width as the other two (it was coming out 154px).
- 2026-12-10 David: the slide fan in "Spread the word" (`#storyFan`) is clicked through like a carousel: a click on a
  slide behind brings it to the front, a click on the front one brings the next (`STORY.fanAt`; the slides keep their
  places, the front one is lifted a little). The fan always shows the three-slide story, also when the third slide
  is unticked in the story window: the three are then drawn only for the fan (`STORY.fan3`); the tick still decides
  what is shared. Also fixed: `paintFan` stopped with an error on its second run (its first loop ran over the extra
  `img.fx` slides too), so the fan never repainted. Checked headless at 1280 and 390 wide, not on a phone.
- Poll heading count (David, 2026-12-10): after launch the number beside the "Poll" heading on About is the fixed count
  of people who signed up before the release (`EARLY` = 717 in index.html, the same figure as the Timeline text), not
  `board().total`, which counts signatures once launched (it read 981). Before launch it is still the live total. The
  charts themselves still come from `board().answers` (all confirmed sign-ups; on 2026-12-10 only 2 of 692 people with
  answers signed up after the release). Live then had 716 confirmed pre-release sign-ups (one removed since).
- Organizer checkbox (David, 2026-12-10): reads "I'd like to help organize at my university" (no "this").
- 2026-12-11 David: the form field "Someone else who'd sign?" (`#inKnow`, `sendPending`, `send_invites` with `p_src` 'form') is the one invitation path still open after the release (the "Email your friends" boxes were hidden 2026-12-09). It kept sending the PRE-launch email ("… invited you to help write an open letter on AI"); 79 went out between the release and 2026-12-11 04:22 UTC. David chose to keep the field and reword the email: migration `20261211060000_invite_sign_wording.sql` (applied live 2026-12-11 ~05:40 UTC; wording only) makes the subject "… invited you to sign an open letter on AI", the body "have written an open letter … Read the letter and add your name in about a minute.", the button "Read and sign". Pitfall: when a flow's page text is reworded for after the release, check the emails that flow sends from the database too.
- 2026-12-11 David's thread: a Michigan organizer's name
  "kept disappearing" from the People list. Cause: `board()` returns only the newest 500 public names and the page draws
  the newest 200, and the search box and a click on a university only looked through those 500 (811 public names on
  12-11). Fix prepared: migration `20261211050000_all_names.sql` (read-only `all_names()`, every public name, same shape
  as board()'s `people`; APPLIED TO LIVE 2026-12-11 04:51 UTC by name `all_names`, on David's go-ahead) and the page asks for it once when someone
  searches or clicks a university (kept 5 minutes; falls back to the newest 500 if the call fails, so the page is safe to
  ship before the migration). The count line said "Newest shown; search to find anyone." until David had it removed (2026-12-11); it is just "N public names" again. Pitfall: do not lift the 500
  cap inside `board()` itself, every visitor reloads it every 30 seconds.
- 2026-12-11 David ("Join the community" box, wording from the Front Page tab of his Postlaunch doc): the thank-you under the
  ticked organizer box is "Thank you. Please join our Discord for communications." (no link to the organizer
  list any more); the Discord sentence starts "Join our Discord to talk with others from your university, ..."; the count
  line reads "N people from X are already in, and N in total." The About page's Discord card keeps its own sentence.
  Also 12-11 David: the small line under the heading ("Meet the students behind the letter.") is removed.
- 2026-12-11 David ("statement" instead of "letter", pushed on his word): the page's wording says "statement" wherever it
  said "letter" or "open letter": title and description tags, the "Statement" tab, the headline ("signing a statement
  for safer AI"), "Sign the statement" on every button and prompt, About, Privacy, the faculty text, the share messages,
  and the story slides drawn in `assets/story-set.js` / `story.js` ("SIGN OUR STUDENT STATEMENT"). Names in the code and
  the links are unchanged (`#letter`, `#draft`, `sign_letter`, `signups.letter`, the `letter` switch), so old links work.
  NOT changed yet, still "letter": `og.png` and the preview text in `functions/_middleware.js`, `poster-letter.webp`
  (the words are in the picture), the older story designs that are not offered, the emails sent from the database
  and the pasted Supabase templates, the Discord bot and server text, admin.html and tools/.
- 2026-12-11 David: the Statement tab's address is `#statement` (the tab, the logo link, and where the page goes after
  signing from another tab). `#letter`, `#draft`, `#interest` and the bare address still open the same tab
  (`letterTab()`), so links already sent out keep working. The section's id in the page is still `letter`.
- 2026-12-11 David: the signing window says "For students at U.S. universities." under its heading ("Sign the
  statement"), in the same grey line the faculty window has (`.signtop .muted`), above "Already signed? Sign in".
- 2026-12-14 David: the signing window also has "Faculty? Endorse us" side by side with "Already signed? Sign in" (a `.signrow`, as under the big button)
  (`#supportLine2`, `#btnSupport2`). It opens the same faculty window as the link under the big button (`openSupport`,
  which closes the signing window first) and shows on the same rule (`paintSupporters`: `supOn()` and not signed in).
- 2026-12-14 David: the faculty window's form has no line under "Endorse us" any more ("Add your name to the public
  list of faculty who endorse the students' statement." removed; `#supSub` is hidden on the form step and still carries
  the "Check your email" and "Thank you!" text), and the note above "Send me a code" reads "Your name, title, department
  and university are shown publicly once we've manually verified your details." (was "…once we've checked.").
- 2026-12-11 David: endorsements are for faculty only, not staff. The line reads "Faculty? Endorse us", the window says
  "Add your name to the public list of faculty who endorse the students' statement." (2026-12-13 David: the opening
  "For faculty at U.S. universities." was removed, in the page and in `supStep`; he is thinking about opening
  endorsements to faculty outside the U.S. Copy only: the email check is unchanged and still turns away addresses that
  are not U.S. university ones, with the `not_university` message),
  the public card's heading is "Faculty", About says "faculty endorsements", and the admin switch and section are
  "Faculty: endorse the letter" / "Faculty". The code email says "list you with the faculty who endorse the letter"
  (migration `faculty_only_email`). Nothing in the form stops staff from applying: admins just don't approve them
  (the admin note says so). Staff who applied before this stay in `supporters`, unapproved; no rows were deleted.
  The old sign-up role `staff` in `signups` and its labels are untouched.
- 2026-12-11 David ("say statement everywhere on the site and emails"): the rest of the wording is "statement" too.
  Site: the link card picture `og.png?v=9` now reads "Sign the student statement on AI." (same map and university
  strip as v=8; made from `scratch/og-card/card.html`, which is not in the repo) and its tags in `index.html` and
  `functions/_middleware.js`; the campus poster `assets/poster-letter.webp` (from `tools/poster-letter.html`: "A
  statement from students", "Sign the statement"; file name kept); the older story designs in `story-set.js` /
  `story.js`; the admin page's headings and switch names; `supabase/templates/confirm.html`.
  Emails: APPLIED TO LIVE `statement_wording_emails` (recorded as 20261211200646; repo file
  `20261211201000_statement_wording_emails.sql`): faculty code email ("faculty who endorse the statement"), launch
  email (subject "[STATEMENT RELEASE] Confirm your signature!", "interest in our statement", "the final statement"),
  and the test link subject. Pitfall: that migration rewrites the three functions in place from their live definition
  (`pg_get_functiondef` + `replace`), so the full text of `deliver_support_code`, `launch_email` and `send_test_link`
  in older migration files still says "letter". Copy from live, not from those files, when changing them next.
  Still "letter": the Dec 8 `reminder_email` (about the release, already sent, left as history), the Discord bot
  (`supabase/functions/discord/messages.json`, `#letter-suggestions`), the Confirm signup template in the Supabase
  dashboard if it is ever used again (sign-ups get a code email now), `tools/`, and names in the code and database.
- 2026-12-11 David: link card is `og.png?v=10`: the headline breaks as "Sign the student / statement on AI." and the
  strip ends "and 120+ more universities" (133 on the site that day). Its title (og + twitter, in `index.html` and
  `functions/_middleware.js`) is "Students at 130+ universities are calling for AI that puts our futures first. Add
  your name."
- 2026-12-11 David: no shadow behind the three story slides in "Spread the word" (`.fan.solo`): `box-shadow:none`,
  the thin border stays. The click-through of 2026-12-10 is taken out: the three slides are fixed (slide 1 in
  front at the left), all the same size, nothing is selected or clickable. The fan still always shows three
  slides (`STORY.fan3`). Preview on localhost first; not pushed until he says.
- 2026-12-11 David: the Discord has a "Discussion" category (id 1581091854382792895), right under Community, LIVE and
  empty. Only the core team sees it for now (@everyone denied View, Core team allowed, bot let in), like the Core
  Team category. Its channels will be parts of AI safety (ai-news, alignment, policy, security, ...); David is
  picking the names, none are made yet. `discord/setup.mjs` makes the category. Made with a one-off function
  `discord-discussion-category` (now a 410, safe to delete). Live category names differ from `messages.json`: the
  team category is "Core Team" and there is a "Voice Channels" category, so a full setup run would make a second
  "Team" category. Check before running it.
- 2026-12-11 David: the #tickets message opens "**Have questions, comments, or suggestions?**" (was "questions or
  comments"). LIVE (the bot's post was edited in place) and in `messages.json` (`tickets.intro`).
- 2026-12-11 David: Discussion has six channels, LIVE, empty, core team only (same rules as the category), in this
  order: #ai-news, #alignment, #security, #evals, #policy, #jobs-and-economy. Plain text channels, 5 s slowmode,
  threads stay a week; topics are in `discord/setup.mjs`. Forum channels are not possible: the server is not a
  Community server (its only feature is AUTO_MODERATION). Open question for David: leave as open chat, make the
  topic channels thread-only (deny Send, allow threads, like #polls), or turn on Community and remake them as Forums.
  To open the category to members later, remove the @everyone View deny on the category and on each channel.
- 2026-12-12 (00:05 UTC) David: the server is now a Community server (he turned it on by hand; the bot gets 403, it
  is not an Administrator). Rules channel #start-here, community updates channel #mod-log, Onboarding off.
  Verification level, content filter and notifications did not change; @everyone lost Create Expressions and Create
  Events. Visibility of #start-here, #announcements, #polls unchanged. With that, #alignment, #security, #evals,
  #policy and #jobs-and-economy were remade as Forum channels (type 15; topic = post guidelines, 5 s slowmode in
  posts, a week before posts archive); #ai-news stays a text channel. All still core team only and empty. This
  replaces the open question in the entry above. `discord/setup.mjs` matches.
- 2026-12-12 (00:08 UTC) David: the formats are swapped, LIVE. #ai-news is the Forum (default reaction 👀; optional
  tags Research, Policy, Industry, Incidents, Opinion, Jobs, Campus; tags are not required, so sharing a link stays
  quick). #alignment, #security, #evals, #policy, #jobs-and-economy are plain text channels again (5 s slowmode).
  Same order, still core team only and empty. `discord/setup.mjs` matches; it sets the forum's tags and reaction
  only when it makes the forum, so later edits in Discord are kept.
- 2026-12-12 (00:09 UTC) David: #ai-news has no tags at all (he tried optional, then required lowercase, then "get
  rid of tags"); 👀 stays its default reaction (the reaction is only set when the forum is made). #jobs-and-economy
  is renamed #economy, same topic. LIVE; `discord/setup.mjs` matches.
- 2026-12-12 (00:10 UTC) David: none of the six Discussion channels has a description (topics cleared, and #ai-news
  has no post guidelines). His #test-forum in the Core Team category was open to @everyone; it is core team only
  now (not deleted, not in `setup.mjs`). LIVE; `discord/setup.mjs` sets no topics there.
- 2026-12-12 (00:13 UTC) pitfall: #ai-news was found open to @everyone (View + Send) a few minutes after it was made
  private; the change came from Discord's own settings screen (Private Channel switched off), not from the bot. It
  is core team only again and nothing was posted meanwhile. Channels are being edited by hand in Discord at the
  same time, so read the live permission rules before saying a channel is private; do not rely on what a script set.
- 2026-12-12 (02:10 UTC) April: branch `april/pen-design` holds the hand-drawn ("pen") try-out of the statement page:
  `index.html` plus drawings in `_mock/pen/`. It is a design try-out, NOT for merging as it is: it still has the
  font and star pickers and the local test buttons, and it has not been checked at phone widths. Nothing is live.
- 2026-12-12 (02:20 UTC) April: on `april/pen-design` the old night-sky banner is removed completely: the
  `.hero-art` strip, its style rules, and `assets/banner-{dark,light,sky,stars}.jpg`. This is on that branch only.
- 2026-12-12 (04:25 UTC) April: the hand-drawn ("pen") design of the statement page is LIVE on main (she said "push to
  main"). `index.html` is main's page with the pen styles layered on top (blocks `penTry`, `split6b`, `tweaks1211`,
  `slideIn1211`, `swap1211`, `s2band`, `rough1211`); its drawings are in `assets/pen/` (pitfall: the live host does not serve folders whose name starts with `_`, so `_mock/pen/` gave 404s for a few minutes after the first push).
  The old night-sky banner and `assets/banner-*.jpg` are gone. The font picker, the read-only data shim and the test
  pills only run on localhost. Visitors get IM Fell French Canon (titles, statement) with Source Serif 4.
  Checked at 1400 wide and at 375 wide (opening view, lists, sign-up popup); the signed view on a phone was NOT seen.
  To undo: `git revert` the merge range `7b53893..HEAD` for `index.html`, `assets/pen/` and the banner images.
- 2026-12-12 (April): after signing, the blue band and the Thanks popup show a Discord blurb with counts (from `discord_counts`, the same numbers as `#dProof`) and an "I'd like to help organize at my university" tick box. The tick box presses the page's original organizer option (`#spread>.opt`, kept in the page out of sight), so saving is unchanged. Wide screens: tick box above "Edit or remove your signature"; phones: directly under "No. N from University". The Thanks popup no longer shows the Instagram story cards (`#thShare` hidden). Not yet tested with a real signed-in account.
- 2026-12-12 (April): WashU (`wustl.edu`) and Dallas County Community College (`dcccd.edu`) had no `mx`/`my` in `uni_domains`, so they had signatures but no star. Migration `map_positions_washu_dallas` sets them (applied live). Still without a star, on purpose: `mahidol.edu` (Thailand) and `ncssm.edu` (a high school); both signed before `listed_unis_only`, are not in `uni_domains`, and are still counted in "U.S. universities".
- 2026-12-12 (April): the poll results are one stacked bar per question, one question a row at every width (`DEF` in `assets/design/results-tuner.js`: `style:"stacked",cols:1`; was rings, three across). The ring keys had broken because the poll sits inside About and `.wrap.about li` (19.5px) hit them; the key's own size is set in `index.html` under `#resGrid`. Also: two places may now ease despite the "nothing moves" rule: sharing-symbol hover (.22s) and the sign-up form folding into "Check your email" (.42s). The real sign-up flow was not exercised with the new fold.
- 2026-12-12 (April): the "+N in the last X hours" lines under the two big numbers are switched off (`paintRecent` in `index.html` returns early; the code below it is kept so it can be turned back on).
- 2026-12-11 David: the friend invitation email says "statement" (subject "… invited you to sign a statement on AI", "have written a statement on slowing the AI race", "Read the statement and add your name in about a minute.") and its last line now ends at "We will not email you again unless you sign yourself." Migration `20261211191500_invite_statement_wording.sql` (applied live 2026-12-11 19:16 UTC; wording only). On the form, the hint under "Someone else who'd sign?" reads "We'll email them. Separate addresses with commas." (his wording).
- 2026-12-13 David: capital U looked bold in the statement ("Unconstrained", "U.S."). Cause: IM Fell French Canon
  itself draws its capital U heavy, in the shape of a small u; no other letter is affected and it is not a CSS
  weight problem. Fix: a second `@font-face` for the same family name near the top of `index.html`, limited to the
  letter U (`unicode-range:U+55`), loads `assets/fonts/fell-cap-u.woff2` (the capital U of IM Fell Double Pica, 1 KB,
  cut out with `pyftsubset`, `size-adjust:97%` to match the cap height). It applies wherever that font is used
  (title, statement). Pitfall: if the statement font changes, delete that rule; the italic U was not touched.
- 2026-12-13 David: faculty at any university in the world can endorse (endorsements only; student sign-ups and
  signing still need a listed U.S. address). Migration `20261213201500_faculty_any_university.sql` (applied live and
  the page change pushed 2026-12-13, on David's go). `support_start` takes a listed address as before; for any
  other address it wants `university` in the row and answers `need_uni` without it, and the Endorse window then shows a
  "University" field. Personal mail providers (gmail, outlook and so on) and test domains still get `not_university`,
  whose message is now "Please use your university email address, not a personal one." For an unlisted university
  `supporters.dom` is the address's own domain and `uni` is what the person typed, so admins should check the
  university name too before approving. `tools/faculty-demo.py` walks the whole endorse flow against the local
  database (code email kept in a local inbox at /demo/inbox).
  Same day: the thank-you step after the code reads "Your email is confirmed. We'll manually verify your details and
  publish your name shortly." and has a line "Follow our progress on X: @ourfuturesfirst" (https://x.com/ourfuturesfirst)
  above Close.
- 2026-12-14 David: the faculty card on the statement page is headed "Faculty Endorsements" and the line under it is
  just the count ("17 endorsements"); the "from N universities (each confirmed by core team)" part is gone.
  People who endorse by replying to an outreach email are added to `supporters` by hand, only on David's or
  April's word.
- 2026-12-14 pitfall + fix (David asked why a faculty endorser got no code): the bot check had one box, `#cap`,
  inside the sign-up window. Endorse us and Sign in are other windows, so when Cloudflare wanted a tap there the box
  was out of sight and the button stayed on "Sending" for good (logs: `support_start` ran from Firefox on Android,
  `send-code` was never called, the row has no code). Now `captcha(sel)` draws the check in the open window's own box
  (`#supCap`, `#inCap`, default `#cap`). A row in `supporters` with no `verified_at` and no row in `support_codes`
  is this failure, not a lost email. Not testable locally (no bot check in dev mode).
- 2026-12-15 David: `ourfuturesfirst.org/#endorsements` opens the statement page at the Faculty Endorsements card (`#supporters`), using the same repeated scroll as `#people` (`toList()`). While no faculty is approved the card is hidden and the link lands on the People and Universities lists. The card is last on the page, so on tall screens it sits partway down rather than at the very top.
- 2026-12-15 Pitfall: an address ending the page doesn't list in `letterTab()` gets the old Interest-tab layout (`body.inttab`), which after launch has no statement (David saw only the map on `#endorsements`). `#people` and `#endorsements` are now in `letterTab()`. Any new spot on the statement page needs adding there too.
- 2026-12-16 April: the sign-up "I am" menu ends with "faculty" (professors said the list stopped at postdoc). It is a menu item only, not a role in `ROLES`: picking it opens Endorse us (`openSupport()`) and leaves `S.role` unset. Staff is deliberately not listed.
- 2026-12-17 David ("get rid of the loading into the letter page entirely... just load into side by side view with the map"):
  on computers the statement page opens straight in the side-by-side layout (statement left, navy map right). April's
  scroll-in (`slideIn1211` script: navy/centred statement on load, map sliding in over a 30vh scroll run) is switched off by
  holding its progress `p` at 1 and never adding the `.slin` spacer; the rest of that script still runs (map clipping,
  vertical centring). The "See the N who signed" scroll label added earlier the same day is removed again (no longer needed).
  Phones are unchanged. To bring the scroll-in back, restore the two lines marked "David, 2026-12-17" in that script.
- 2026-12-17 April (after David's side-by-side change above): the "See the N who signed" label is back, at her request after seeing the side-by-side view: centred under the paper half only (`left:25%` from 900px), and a click jumps straight to the People list with no glide (re-checked a few times in the first second because the page settles). On phones (760px and under) the Signatures and U.S. universities counts sit above the map (`#tally` order -1).
- 2026-12-17 April: the footnote "1" (superscript, no brackets) after the demand links to the About answer `#pacing`. The "Already signed? / Faculty?" line is 17px (was 15px).
- 2026-12-17 April: Faculty Endorsements fill row by row in priority order (1 left, 2 right, 3 left...) using a 2-column grid; it was CSS `columns:2`, which filled the left column first. One column under 921px as before.
- 2026-12-20 David ("get rid of the see the ... who signed"): the "See the N who signed" cue on the statement page (`#scrollCue`, its CSS, its script and the `scrollN` count) is removed for good, overriding April's 12-17 return of it. Please do not bring it back without asking David.
- 2026-12-20 David (after the cue removal above): on computers (921px and wider) a row along the bottom of the navy map half reads "Signatures ⌄  Universities ⌄  Faculty endorsements ⌄" (`#jumpRow`, gold arrows, no "Further down" label). Each jumps straight to its spot (#pPeople, #pUnis, #supporters; the address becomes #people or #endorsements). Shown only on the statement while `body.attop`, hidden once you scroll, on phones, and when it would touch the map counts (`#tally`); the endorsements link hides while that card is hidden. Mockups he chose from: project files previews/statement-scroll-cue-v2 (option E).
- 2026-12-20 David ("get rid of glitchiness"; jump row fixes): (1) `#jumpRow` now fades the moment the page scrolls at all (`scrollY<=2`), and its links land with the heading 24px under the sticky top bar (scrollTo with the bar height, instant, no glide). (2) Load hopping: for ~0.5 s after opening, the statement, map and counts were placed in several steps (the map briefly sat 600px off screen on computers). `html.ofsettle` (set in <head>) keeps `.banner>.wrap` at opacity 0 until `#sigLetter/#usMap/#tally/#voiceSlot` hold still for 15 frames (1.6 s cap, 2 s failsafe), then fades in over .3 s. Pitfall: SVG elements have no offsetParent, so test their size, not offsetParent. (3) The slideIn1211 script now also re-lays out as soon as anything in `.banner` changes class/hidden. Checked with Playwright: no layout shifts while scrolling or on the 30 s refresh.
