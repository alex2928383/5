# Fewer Lines

*From the creator of Unsaid Letters.*

One word, described by a stranger, in five lines. Guess early if you dare: every line gives a little more away.

A quiet daily word puzzle in the style of Unsaid. Players solve today's word, browse a mailbox of words left by others, and leave their own after solving one ("read one, leave one").

## Run it

It's a single static page with no build step.

- **Locally:** open `index.html` in a browser.
- **Online (GitHub Pages):** in the repo go to **Settings → Pages**, set *Source* to **Deploy from a branch**, choose `main` and `/ (root)`, and save. After a minute the site is live at `https://<your-username>.github.io/<repo-name>/`.

## How it works today

- Everything runs in the browser. Sample puzzles are built into `index.html`.
- Puzzles you send in, your reactions and which puzzles you've read are saved in your own browser (`localStorage`), so other players can't see them yet.
- Submitted puzzles show to their author as "awaiting approval"; real moderation arrives with the database.

## Next step: make it shared

To let strangers actually play each other's words, connect a database (for example Supabase, which Unsaid already uses):

| Table     | Columns |
|-----------|---------|
| `puzzles` | `id`, `answer`, `alts`, `category`, `clues` (5 lines), `alias`, `status` (pending / approved / rejected), `created_at` |
| `plays`   | `id`, `puzzle_id`, `solved_on` (1–5, or 6 for missed), `reaction` (clever / fair / hard), `created_at` |
| `daily`   | `date`, `puzzle_id` |

Set row-level security so visitors can only insert puzzles as `pending`, can only read `approved` puzzles, and never receive the `answer` before they finish (check guesses with a database function instead).

## Pages

- `#today` – today's word
- `#mailbox` – words left by others
- `#make` – leave one (unlocks after solving one)
- `note.html` – note from the creator
- `privacy.html` – privacy policy
- `terms.html` – terms of service
