# Melcolm Content Engine

A small robot that finds what goes viral, writes 5 videos a week for the core Mac user, and fills a 5-day schedule.

**It never posts anywhere.** It only reads and writes files in this folder. You (or a scheduler tool you pick later) do the posting.

## The loop

| Step | Command | What it does | Output |
|---|---|---|---|
| 1. Daily | `python3 scripts/engine.py daily` | Spies on competitors, finds 5 to 10 viral examples that fit the Mac user | rows in `data/daily_research.csv`, new names in `data/watchlist.csv`, a report in `data/reports/DATE.md` |
| 2. Weekly | `python3 scripts/engine.py weekly` | Reads 7 days, writes ~15 ideas, scores them, keeps the top 5 | `data/ideas/WEEK.md` and `.json` |
| 3. Videos | `python3 scripts/engine.py videos` | Writes 5 video scripts and fills the schedule | `data/videos/WEEK/*.json`, rows in `data/schedule.csv` (status `Awaiting Approval`) |
| Check | `python3 scripts/engine.py check` | Checks the files and lists what is blocking a live run | printed |

Add `--dry-run` to any step to see the exact prompt without calling anything.

## Before the first live run (the owner must do these)

1. Read `config/audience.md`. It is a DRAFT written by Claude from the app's code. Correct anything wrong. If you ever put the word UNCONFIRMED back in it, the engine refuses to run live.
2. Check `config/competitors.csv`. Only WhichSpace comes from the code. The other names are unverified guesses for the agent to confirm.
3. Create the repo secret `ANTHROPIC_API_KEY` (Settings, Secrets and variables, Actions).
4. Optional: put your buy-link in `config/engine.json` as `tracking_link_base` so each video gets its own tracking link.
5. Turn the schedule on: set the repo variable `CONTENT_ENGINE_ENABLED` to `true`.

## Turning it on

`.github/workflows/content-engine.yaml` runs the daily step every day and the weekly and videos steps every Sunday. It is off until step 5 above. Results are pushed to the branch `content-engine-data`, not to `main`, so you can read them first.

## Approving posts

Open `data/schedule.csv`. Change a row's `status` from `Awaiting Approval` to `Approved` when you are happy with it. Nothing reads that status yet. The posting step is not built because the scheduler tool and the accounts are not chosen.

## Known limits

- Web search sees public pages only. View counts are often hidden, so those cells say "not visible".
- The live AI calls (`daily`, `weekly`, `videos` with a real key) are untested. The tests use a fake model reply. Do one live daily run by hand first and read the result.
- `engine.json` holds the model name and the web-search tool version. Change them there if the API changes.
- Video files are not made here. `data/videos/` holds scripts and shot lists. A video tool is still to be chosen.

## Tests

```bash
python3 -I -m unittest discover -s tests -v
```
