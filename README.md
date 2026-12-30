# Finanfluencer

Paste a YouTube video and get an English summary, the 5 main points and the speaker's view
on the topics you follow.

    mix setup
    mix phx.server

Then open <http://localhost:4000>. For a summary in the terminal: `mix summarize <url>`.

It needs [`uv`](https://docs.astral.sh/uv/), which runs `yt-dlp`, and `claude`, signed in.

Change the topics in `config/config.exs`.

## Data

Everything is in `finanfluencer_dev.db`, transcripts included. `mix backup` copies it to
`backups/`, and `mix backup <folder>` to another folder or disk. To restore, stop the app,
delete `finanfluencer_dev.db-wal` and `finanfluencer_dev.db-shm`, and copy the backup over
`finanfluencer_dev.db`.
