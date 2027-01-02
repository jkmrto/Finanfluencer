# Finanfluencer

Paste a YouTube video and get a summary in Spanish, the 5 main points and the speaker's view
on the topics you follow.

    mix setup
    mix phx.server

Then open <http://localhost:4000>. For a summary in the terminal: `mix summarize <url>`.

It needs [`uv`](https://docs.astral.sh/uv/), which runs `yt-dlp`, and `claude`, signed in.

Change the topics in `config/config.exs`, and the channels in the Canales tab of `/admin`.

`/` is the public table. Adding, retrying and deleting videos is under `/admin`.

## Data

Everything is in `finanfluencer_dev.db`, transcripts included. `mix backup` copies it to
`backups/`, and `mix backup <folder>` to another folder or disk. To restore, stop the app,
delete `finanfluencer_dev.db-wal` and `finanfluencer_dev.db-shm`, and copy the backup over
`finanfluencer_dev.db`.

## Languages

The pages are in Spanish and English, and so is the headline of each opinion. Summaries are only
in Spanish. Headlines saved before they had an English version are translated with
`Finanfluencer.Videos.translate_headlines()`, which uses the Claude plan. On Fly.io:

    fly ssh console -u app -C "/app/bin/finanfluencer rpc 'IO.inspect(Finanfluencer.Videos.translate_headlines())'"

## Predictions

Opinions and exact prices are checked against the market in `/predictions` and `/ranking`. After
changing what Claude looks for, `Finanfluencer.Videos.redo_all()` summarizes every video again.
It uses a good part of the Claude plan, so it stops at 70% of the week and carries on in the next one.

## Fly.io

Merging into `main` publishes the app once the checks pass. This uses the secret `FLY_API_TOKEN` of
the `production` environment on GitHub, which comes from `fly tokens create deploy`.

`fly deploy` publishes it by hand. The app needs a volume called `data` and the secret
`SECRET_KEY_BASE`. These secrets are optional:

- `AUTH_USERNAME` and `AUTH_PASSWORD` are the login of `/admin`, which is closed without them.
- `CLAUDE_CODE_OAUTH_TOKEN`, from `claude setup-token`, turns on processing. It lasts a year.

The app runs as the user `app` (1000), not as root. A new volume belongs to root, so run
`chown -R 1000:1000 /data` on the machine once.

With Claude set up, the channels are checked for new videos every 6 hours. When Claude or YouTube reach a
limit, the queue waits and tries again every 30 minutes. It also stops at 75% of the plan's
5-hour window, which leaves the rest for other uses. The admin panel changes that limit.
