# CLI Writing Environment

A terminal-based, Scrivener-ish writing setup: a project is a folder of
Markdown files (your "binder"), edited in Neovim or Vim, stitched into a
Word/EPUB document by pandoc, and saved to GitHub and/or a cloud backup. A
side pane holds Claude Code — or a plain terminal, if you'd rather not use AI.

Everything is self-contained under `~/writing` and does **not** touch your
existing Neovim or tmux configs. It runs on both Linux/WSL and macOS (the
installer auto-detects apt vs Homebrew), and all the personal choices live in
one file — `config/writing.conf` — so the same setup fits different people
without editing any scripts.

## Install

In your terminal (WSL Ubuntu or macOS):

```bash
bash setup-writing.sh          # installs tools + builds ~/writing
source ~/.bashrc               # (or ~/.zshrc on macOS) to pick up the commands
writing-config                 # choose editor, side pane, sync, languages, author
```

`setup-writing.sh` only installs what your settings actually use — the
defaults (Neovim + Claude Code + GitHub) keep it lean; it adds `vim`, `rclone`,
or the `llm` CLI only if you ask for them in `writing-config`.

## Updating

To move to a newer version, just re-run the installer — no manual file copying:

```bash
bash setup-writing.sh          # detects the existing install and updates it
```

On a re-run it refreshes the **managed** files (every command in `bin/`, plus
the shared `config/editor.vim`, `config/tmux.conf`, and `config/writing.conf.example`)
to the new version, while leaving **your** files untouched: `config/writing.conf`
and everything under `projects/`. If you'd locally edited a managed file, your
version is copied into `.backups/<timestamp>/` before it's replaced, so nothing
is ever lost — you can diff and re-apply any tweak. Files that haven't changed
are skipped. (`.backups/` is git-ignored, so updates never sync or clutter
history.) If an update adds new settings, they show up in
`writing.conf.example`; copy the lines you want into your own `writing.conf`.

Then connect to GitHub once, if your sync uses it, so your writing travels
across devices:

```bash
writing-git-init               # creates/links a PRIVATE repo and pushes
```

`writing-git-init` uses the GitHub CLI if you have it (`gh auth login` first).
Or create an empty private repo on github.com yourself and pass its URL:
`writing-git-init https://github.com/you/writing.git`. Each device
authenticates to GitHub once.

For the AI side pane, install Node.js and Claude Code, then log in once on your
Claude subscription:

```bash
claude                         # first run: log in with your Pro/Max plan
```

Important: do **not** set an `ANTHROPIC_API_KEY` environment variable — if you
do, Claude Code bills the pay-as-you-go API instead of your subscription.
(Prefer no AI at all? Set `AI_CMD=shell` and the side pane is just a terminal.)

## Configuration

All personal settings live in `config/writing.conf`. Run `writing-config` to
fill it in with prompts, or edit it by hand — every command reads it, and any
value you leave out falls back to a safe default. The file is git-ignored, so
each device can differ; the tracked `writing.conf.example` documents every key.

| Setting         | What it controls                                             | Default                    |
|-----------------|--------------------------------------------------------------|----------------------------|
| `EDITOR_CMD`    | `nvim` or `vim` — both read the same `config/editor.vim`      | `nvim`                     |
| `AI_CMD`        | side pane: `claude`, `shell` (plain terminal), or any CLI (`llm`, `aichat`) | `claude`     |
| `SYNC_METHOD`   | how `sync` saves: `git`, `rclone`, or `both`                 | `git`                      |
| `RCLONE_REMOTE` | rclone remote name (for `rclone`/`both`)                     | `writing-cloud`            |
| `RCLONE_PATH`   | path within that remote                                      | `writing-backup/projects`  |
| `SPELL_LANGS`   | editor spell languages, e.g. `en_us` or `en,sv` (adds Swedish) | `en_us`                  |
| `AUTHOR_NAME`   | author stamped into new projects by `new-project`            | `Author Name`              |
| `PANE_SPLIT`    | width of the side pane                                       | `38%`                      |

Because the editor and sync are just settings, switching from Neovim to Vim,
or turning off the AI pane, or backing up to two places at once, is a one-line
change — no forked configs.

## Daily use

| Command            | What it does                                              |
|--------------------|-----------------------------------------------------------|
| `pull`             | Get the latest from GitHub (run before you start)         |
| `write`            | Opens the session: editor left, side pane right           |
| `write my-book`    | Same, for a different project folder                      |
| `compile`          | manuscript/*.md → `compiled/sample-novel.docx`            |
| `compile my-book epub` | …as EPUB instead (also `html`, or `pdf` with LaTeX)   |
| `sync`             | Save your work (git, rclone, or both — per `SYNC_METHOD`) |
| `backup`           | Extra one-way rclone copy, any time, whatever your method |
| `new-project`      | Scaffold a new book                                       |
| `new-chapter`      | Create a numbered manuscript chapter file                |
| `writing-config`   | Change your settings                                      |

The rhythm across devices is **`pull` → `write` → `sync`**: pull when you sit
down, sync when you're done.

### How `sync` saves your work

`SYNC_METHOD` in your config decides what `sync` does:

- **`git`** (default) — commits your changes, pulls in anything from your other
  machines, and pushes to GitHub. If the *same file* was edited in two places,
  git stops and keeps both versions with conflict markers — nothing is silently
  overwritten — then you resolve and run `git rebase --continue && sync`. This
  conflict-safety is why git is the default for multi-device work.
- **`rclone`** — a one-way copy of your projects to a cloud remote. Simple
  backup, no merging; best when you write on one machine.
- **`both`** — does the git flow *and* an rclone copy, so your work lands in two
  independent places. A belt-and-suspenders option when you want extra safety.

`backup` forces an rclone copy regardless of `SYNC_METHOD`, for an on-demand
second safety net. Set the remote up once with `rclone config` and point
`RCLONE_REMOTE`/`RCLONE_PATH` at it.

### In the editor

Inside Neovim/Vim: `<space>b` toggles the file-tree binder, `<space>w` shows a
word count, `j`/`k` move by visual line so wrapped prose feels right, and your
work auto-saves a beat after you stop typing. Spell-check uses `SPELL_LANGS`
(set it to `en,sv` and the editor fetches the Swedish dictionary on first use).

Need a quick command without leaving the session? Press **Alt-t** for a
floating shell in the current project folder — run `compile`, `sync`, `git
status`, whatever — then `Ctrl-D` (or `exit`) to dismiss it. It costs no
permanent screen space, so the editor stays full width. (Rebind by editing the
`M-t` line in `config/tmux.conf`.)

When the side pane is Claude Code, it runs on your subscription and is already
oriented by `CLAUDE.md`. Because it's agentic, it can act on the manuscript
directly — and shows you a diff to accept or reject before anything changes:

```
read chapter three and tighten the dialogue — keep my voice
check chapters one to four for continuity slips in the timeline
draft a one-page synopsis from the manuscript files
```

### How the AI knows your book

Each project has a `CLAUDE.md` file. Claude Code reads it automatically every
time it runs in that folder, so it starts already knowing your voice, POV, and
world rules. The more specific it is, the more it behaves like a partner who's
read your book rather than a generic assistant.

## Make a new project

```bash
new-project sealed-city                       # bare scaffold
new-project sealed-city "The Sealed City"     # with a title (author from config)
```

This creates `projects/sealed-city/` with `manuscript/`, `notes/`, a filled-in
`metadata.yaml` (author defaults to your `AUTHOR_NAME`), a first chapter, and
its own `CLAUDE.md`. Then `write sealed-city` to start.

## Create a new chapter

```bash
new-chapter sealed-city "Chapter One"
```

This creates a file in the project's manuscript folder such as
`projects/sealed-city/manuscript/01-Chapter_One.md`. The number is always the
next two-digit value after the largest existing chapter number, and spaces in
chapter names become underscores.

## Notes

- The editor config is one Vimscript file, `config/editor.vim`, loaded via
  `nvim -u` / `vim -u`, so nothing global is disturbed and either editor
  behaves identically. On a true bare console, classic Vim has sturdier mouse
  support than Neovim.
- `compile` output (`compiled/`, plus `.docx`/`.epub`/`.pdf`) is git-ignored,
  since it's regenerable — your Markdown source is the thing that's tracked.
- Your whole `~/writing` tree is one repo, so scripts, configs, and all
  projects travel together. `config/writing.conf` is the one exception — it's
  git-ignored so each machine keeps its own settings.
- Full history comes free: `git log` to see every saved state, `git diff` to
  compare yesterday's chapter against today's.
