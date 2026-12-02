# Fewer Lines

*From the creator of Unsaid Letters.*

One word, described by a stranger, in five lines. Guess early if you dare: every line gives a little more away.

A quiet daily word puzzle in the style of Unsaid. Players solve today's word, browse a mailbox of words left by others, and leave their own after solving one ("read one, leave one").

## Run it

It's a single static page with no build step.

- **Locally:** open `index.html` in a browser.
- **Online (GitHub Pages):** in the repo go to **Settings → Pages**, set *Source* to **Deploy from a branch**, choose `main` and `/ (root)`, and save. After a minute the site is live at `https://<your-username>.github.io/<repo-name>/`.

## How it works

- The page talks to a Supabase database (`supabase.sql` has the full setup and later updates).
- A new word appears every midnight, Central Time. If no word is scheduled for a date, the next approved word in the queue is used.
- Every finished game and reaction is recorded, so the stats players see are real.
- Approved puzzles join the queue and become daily words in turn. Puzzles people leave arrive as *pending*; approve them in Supabase (see the cheat sheet at the bottom of the first part of `supabase.sql`).
- The editor’s desk at `/admin.html` (passphrase-protected, not linked or indexed) lists pending puzzles: pick one for a date, approve to the mailbox, or reject.
- Makers can leave an optional email to hear if their puzzle is picked; anyone can join the updates list. Emails live in private tables the site can't read. Picking a puzzle on the desk shows the maker’s “you were picked” email, ready to send by hand; “Mark as sent” records it. (Automatic sending through Resend is built in and switches on if a RESEND_API_KEY secret is ever added.)
- Makers must confirm the five lines are their own words; puzzles that seem AI-written aren't approved.
- This browser only remembers which words you've finished, your reactions, and puzzles you've sent that are still awaiting approval.

## Pages

- `#today` – today's word
- `#make` – leave one (unlocks after solving one)
- `#past` – past words, all playable; `#yesterday` opens yesterday’s word
- `note.html` – note from the creator
- `cookies.html` – cookie policy (no cookies; local storage only)
- `choices.html` – your privacy choices (unsubscribe, clear browser data, deletion requests)
- `privacy.html` – privacy policy
- `terms.html` – terms of service
