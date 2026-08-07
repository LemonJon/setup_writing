#!/usr/bin/env bash
# ============================================================
#  CLI Writing Environment  —  cross-platform installer / updater
# ------------------------------------------------------------
#  Builds ~/writing and its commands. Re-run any time to UPDATE:
#  the commands and shared configs are refreshed to this version,
#  while your personal settings (config/writing.conf) and your
#  projects/ are left untouched. Any local edit to a managed file
#  is backed up under .backups/ before it's replaced, so nothing
#  is ever silently lost.
#
#  Skip dependency install with:  SKIP_DEPS=1 ./setup-writing.sh
# ============================================================
set -euo pipefail
ROOT="${WRITING_ROOT:-$HOME/writing}"

# Install vs update — decided by whether a previous install is present.
if [ -e "$ROOT/bin/write" ]; then MODE="update"; else MODE="install"; fi

# --- 1. Dependencies (only what your config uses) -----------
[ -f "$ROOT/config/writing.conf" ] && . "$ROOT/config/writing.conf"
EDITOR_CMD="${EDITOR_CMD:-nvim}"; AI_CMD="${AI_CMD:-claude}"; SYNC_METHOD="${SYNC_METHOD:-git}"
if [ -z "${SKIP_DEPS:-${SKIP_APT:-}}" ]; then
  PKGS="tmux pandoc git neovim"
  [ "$EDITOR_CMD" = "vim" ] && PKGS="$PKGS vim"
  case "$SYNC_METHOD" in *rclone*|both) PKGS="$PKGS rclone" ;; esac
  [ "$AI_CMD" = "llm" ] && PKGS="$PKGS pipx"
  if command -v apt-get >/dev/null 2>&1; then
    echo "==> Installing via apt: $PKGS"
    sudo apt-get update -qq
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y $PKGS
  elif command -v brew >/dev/null 2>&1; then
    echo "==> Installing via Homebrew: $PKGS"
    brew install $PKGS
  else
    echo "!! Neither apt-get nor Homebrew found. Install manually: $PKGS"
  fi
  if [ "$AI_CMD" = "llm" ]; then
    echo "==> Installing the 'llm' AI CLI…"
    pipx install llm >/dev/null 2>&1 || pipx upgrade llm || true
    pipx ensurepath >/dev/null 2>&1 || true
  fi
fi

# --- 2. Directory skeleton ----------------------------------
echo "==> ${MODE} in $ROOT"
mkdir -p "$ROOT"/{config,bin}
mkdir -p "$ROOT"/projects/sample-novel/{manuscript,notes,compiled}

# Backups for this run live outside the flow until something actually changes.
STAMP="$(date '+%Y%m%d-%H%M%S')"
BACKUP_DIR="$ROOT/.backups/$STAMP"
_backed_up=0

# install_file — MANAGED application files (commands + shared configs).
# Overwrites on update so fixes reach you, but backs up any locally-changed
# copy first. Unchanged files are left alone (and reported as such).
install_file() {
  local dest="$1" new rel
  new="$(cat)"
  if [ -e "$dest" ]; then
    if [ "$(cat "$dest")" = "$new" ]; then
      echo "    unchanged $dest"; return
    fi
    rel="${dest#$ROOT/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp "$dest" "$BACKUP_DIR/$rel"
    _backed_up=1
    printf '%s\n' "$new" > "$dest"
    echo "    updated   $dest"
  else
    printf '%s\n' "$new" > "$dest"
    echo "    installed $dest"
  fi
}

# write_if_absent — YOUR files (personal settings, your writing). Never clobbered.
write_if_absent() {
  if [ -e "$1" ]; then echo "    kept      $1"; cat >/dev/null
  else cat > "$1"; echo "    created   $1"; fi
}

# --- 3. Managed: commands + shared configs (updated on re-run) ----
install_file "$ROOT/config/editor.vim" <<'__WF_config_editor_vim__'
" Writing-focused editor config — works in BOTH Vim and Neovim.
" Loaded via `vim -u <this file>` or `nvim -u <this file>` by the `write`
" command, so it never touches your normal editor setup.

set nocompatible
let mapleader = " "

" Mouse (works in Windows Terminal / WSL / most terminals)
silent! set mouse=a

" Prose-friendly display -------------------------------------
set wrap
set linebreak
silent! set breakindent
set nonumber
set norelativenumber
silent! set signcolumn=no
set cursorline
set scrolloff=6
" hide the ~ on empty lines (newer Vim / Neovim; harmless if unsupported)
silent! set fillchars=eob:\ 

" Spell check. The `write` command passes your languages in WRITING_SPELLLANGS
" (set SPELL_LANGS in config/writing.conf, e.g. en,sv for Swedish). Default en_us.
set spell
if !empty($WRITING_SPELLLANGS)
  let &spelllang = $WRITING_SPELLLANGS
else
  set spelllang=en_us
endif

" Persistent undo, no swap clutter
set noswapfile
set undofile
set updatetime=1000

" Move by visual lines so j/k feel natural on wrapped prose
nnoremap j gj
nnoremap k gk
xnoremap j gj
xnoremap k gk

" Built-in file tree (netrw) as a lightweight binder
let g:netrw_banner = 0
let g:netrw_liststyle = 3
let g:netrw_winsize = 22
nnoremap <silent> <leader>b :Lexplore<CR>

" Word count:  <space>w
nnoremap <silent> <leader>w :echo 'words: ' . wordcount().words<CR>

" Near-autosave: write named files shortly after you pause or leave insert mode
augroup writing_autosave
  autocmd!
  autocmd InsertLeave,TextChanged,FocusLost *
        \ if expand('%') !=# '' && &modifiable && &buftype ==# '' && !&readonly |
        \   silent! write |
        \ endif
augroup END

" Markdown niceties
augroup writing_markdown
  autocmd!
  autocmd FileType markdown setlocal conceallevel=0 spell
augroup END
__WF_config_editor_vim__

install_file "$ROOT/config/tmux.conf" <<'__WF_config_tmux_conf__'
# Writing-session tmux config (loaded via `tmux -f <this file>`).
set -g mouse on                 # click panes, scroll, resize by drag
set -g history-limit 20000
set -g base-index 1
setw -g pane-base-index 1
set -g escape-time 10
setw -g mode-keys vi
set -g status-style "bg=default fg=default"
set -g status-justify centre
set -g status-left  "  writing · #S "
set -g status-right " Alt-t: shell   %a %d %b  %H:%M "

# Quick-command shell: Alt-t floats a terminal in the current project folder.
# Run compile / sync / git etc., then Ctrl-D (or `exit`) to dismiss it.
# To rebind, change M-t below (e.g. M-g). Prefix not required (-n).
bind -n M-t display-popup -E -w 80% -h 70% -d "#{pane_current_path}"

# Tip: hold SHIFT while selecting to use the terminal's own copy/paste.
__WF_config_tmux_conf__

install_file "$ROOT/config/writing.conf.example" <<'__WF_config_writing_conf_example__'
# Personal settings for the writing environment.
# Copy this to  writing.conf  and edit — every command reads it. Anything you
# leave out falls back to a safe default, so you only set what you care about.
# (writing.conf is git-ignored, so each device can differ; this .example is tracked.)
# Keep the quotes — values may contain spaces.

# Editor: nvim (default) or vim. Both read the same config/editor.vim.
EDITOR_CMD="nvim"

# Right-hand pane:
#   claude  – Claude Code (needs Node.js + Claude Code; runs on your plan)
#   shell   – a plain terminal, no AI
#   <cmd>   – any other CLI, e.g.  llm  or  aichat
AI_CMD="claude"

# How `sync` saves your work:
#   git     – commit + push to GitHub (multi-device, conflict-safe)   [default]
#   rclone  – one-way copy to a cloud remote (backup only, no merge)
#   both    – git AND an rclone backup copy (save in two places)
SYNC_METHOD="git"

# Used when SYNC_METHOD is rclone or both. Set up the remote once: rclone config
RCLONE_REMOTE="writing-cloud"
RCLONE_PATH="writing-backup/projects"

# Editor spell-check languages, e.g.  en_us  or  en,sv  (English + Swedish).
SPELL_LANGS="en_us"

# Default author name stamped into new projects by `new-project`.
AUTHOR_NAME="Author Name"

# Width of the right-hand pane.
PANE_SPLIT="38%"
__WF_config_writing_conf_example__

install_file "$ROOT/bin/write" <<'__WF_bin_write__'
#!/usr/bin/env bash
# Open a writing session: your editor on the manuscript (left) + a chosen
# right pane. What appears is set in config/writing.conf.
# Usage:  write [project]   (default: sample-novel)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$ROOT/config/writing.conf" ] && . "$ROOT/config/writing.conf"
EDITOR_CMD="${EDITOR_CMD:-nvim}"
AI_CMD="${AI_CMD:-claude}"
SPELL_LANGS="${SPELL_LANGS:-en_us}"
PANE_SPLIT="${PANE_SPLIT:-38%}"

PROJECT="${1:-sample-novel}"
PDIR="$ROOT/projects/$PROJECT"
[ -d "$PDIR" ] || { echo "No project '$PROJECT' in $ROOT/projects"; exit 1; }
SESSION="write-$PROJECT"
CONF="$ROOT/config/tmux.conf"
EDITOR_CFG="$ROOT/config/editor.vim"

FIRST="$(ls "$PDIR"/manuscript/*.md 2>/dev/null | sort | head -1 || true)"
OPEN="${FIRST:-$PDIR/manuscript}"

# Right-pane command from AI_CMD:
#   shell -> plain terminal | claude -> Claude Code (fallback to shell) | other -> run it, then shell
case "$AI_CMD" in
  shell|"") RIGHT='exec "$SHELL"' ;;
  claude)   RIGHT='command -v claude >/dev/null 2>&1 && claude; exec "$SHELL"' ;;
  *)        RIGHT="$AI_CMD"'; exec "$SHELL"' ;;
esac

if tmux -f "$CONF" has-session -t "$SESSION" 2>/dev/null; then
  exec tmux -f "$CONF" attach -t "$SESSION"
fi

tmux -f "$CONF" new-session -d -s "$SESSION" -c "$PDIR" \
  "WRITING_SPELLLANGS='$SPELL_LANGS' $EDITOR_CMD -u '$EDITOR_CFG' '$OPEN'"
tmux split-window -h -l "$PANE_SPLIT" -t "$SESSION" -c "$PDIR" "$RIGHT"
tmux select-pane -t "$SESSION".1
exec tmux -f "$CONF" attach -t "$SESSION"
__WF_bin_write__

install_file "$ROOT/bin/compile" <<'__WF_bin_compile__'
#!/usr/bin/env bash
# Stitch manuscript/*.md (in filename order) into one document.
# Usage:  compile [project] [format]   format: docx(default) | epub | html | pdf
# (pdf needs a LaTeX engine: sudo apt-get install texlive-latex-recommended)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="${1:-sample-novel}"
FORMAT="${2:-docx}"
PDIR="$ROOT/projects/$PROJECT"
[ -d "$PDIR" ] || { echo "No project '$PROJECT'"; exit 1; }
mkdir -p "$PDIR/compiled"
ARGS=()
[ -f "$PDIR/metadata.yaml" ] && ARGS+=("$PDIR/metadata.yaml")
# Portable file collection (works on macOS's default bash 3.2). A glob
# expands already sorted, which is the order we want.
FILES=()
for f in "$PDIR"/manuscript/*.md; do [ -e "$f" ] && FILES+=("$f"); done
[ "${#FILES[@]}" -gt 0 ] || { echo "No .md files in $PDIR/manuscript"; exit 1; }
OUT="$PDIR/compiled/$PROJECT.$FORMAT"
pandoc "${ARGS[@]}" "${FILES[@]}" -o "$OUT" --toc
echo "Wrote $OUT"
echo "  from: $(printf '%s ' "${FILES[@]##*/}")"
__WF_bin_compile__

install_file "$ROOT/bin/sync" <<'__WF_bin_sync__'
#!/usr/bin/env bash
# Save your work. SYNC_METHOD in config/writing.conf picks how:
#   git    – commit + pull + push to GitHub   (default)
#   rclone – one-way backup copy to a cloud remote
#   both   – git AND an rclone backup copy
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; cd "$ROOT"
[ -f "$ROOT/config/writing.conf" ] && . "$ROOT/config/writing.conf"
SYNC_METHOD="${SYNC_METHOD:-git}"
RCLONE_REMOTE="${RCLONE_REMOTE:-writing-cloud}"
RCLONE_PATH="${RCLONE_PATH:-writing-backup/projects}"

git_sync() {
  [ -d .git ] || { echo "Not connected to GitHub yet. Run:  writing-git-init"; exit 1; }
  if [ -n "$(git status --porcelain)" ]; then
    git add -A
    git commit -m "writing: $(date '+%Y-%m-%d %H:%M')" >/dev/null
    echo "Committed your changes."
  else
    echo "No local changes to commit."
  fi
  if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
    echo "Syncing with GitHub…"
    if ! git pull --rebase --autostash; then
      echo
      echo "!! Conflict: the same file changed here and on another device."
      echo "   Nothing is lost — git paused so you can choose. Edit the marked"
      echo "   files, then run:   git rebase --continue && sync"
      exit 1
    fi
  fi
  git push
  echo "Pushed to GitHub."
}

rclone_backup() {
  command -v rclone >/dev/null 2>&1 || { echo "rclone not installed (set SYNC_METHOD=git, or install rclone)."; return 1; }
  rclone listremotes | grep -q "^${RCLONE_REMOTE}:" || { echo "No rclone remote '${RCLONE_REMOTE}'. Run:  rclone config"; return 1; }
  rclone copy "$ROOT/projects" "${RCLONE_REMOTE}:${RCLONE_PATH}"
  echo "Backed up to ${RCLONE_REMOTE}:${RCLONE_PATH}"
}

case "$SYNC_METHOD" in
  git)    git_sync ;;
  rclone) rclone_backup ;;
  both)   git_sync; rclone_backup ;;
  *)      echo "Unknown SYNC_METHOD '$SYNC_METHOD' (use git, rclone, or both)"; exit 1 ;;
esac
echo "Synced."
__WF_bin_sync__

install_file "$ROOT/bin/pull" <<'__WF_bin_pull__'
#!/usr/bin/env bash
# Grab the latest before you start (git sync methods only).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; cd "$ROOT"
[ -f "$ROOT/config/writing.conf" ] && . "$ROOT/config/writing.conf"
SYNC_METHOD="${SYNC_METHOD:-git}"
case "$SYNC_METHOD" in
  *git*|both)
    [ -d .git ] || { echo "Not connected to GitHub yet. Run:  writing-git-init"; exit 1; }
    git pull --rebase --autostash
    echo "Up to date." ;;
  rclone)
    echo "SYNC_METHOD=rclone is one-way backup only — nothing to pull." ;;
esac
__WF_bin_pull__

install_file "$ROOT/bin/backup" <<'__WF_bin_backup__'
#!/usr/bin/env bash
# Extra one-way backup copy of your projects to the rclone cloud remote,
# regardless of SYNC_METHOD. A handy second safety net.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$ROOT/config/writing.conf" ] && . "$ROOT/config/writing.conf"
RCLONE_REMOTE="${RCLONE_REMOTE:-writing-cloud}"
RCLONE_PATH="${RCLONE_PATH:-writing-backup/projects}"
command -v rclone >/dev/null 2>&1 || { echo "rclone not installed."; exit 1; }
rclone listremotes | grep -q "^${RCLONE_REMOTE}:" || { echo "No rclone remote '${RCLONE_REMOTE}'. Run:  rclone config"; exit 1; }
rclone copy "$ROOT/projects" "${RCLONE_REMOTE}:${RCLONE_PATH}" --progress
echo "Backed up to ${RCLONE_REMOTE}:${RCLONE_PATH}"
__WF_bin_backup__

install_file "$ROOT/bin/new-project" <<'__WF_bin_new_project__'
#!/usr/bin/env bash
# Create a new writing project with the standard layout.
#   new-project <slug>                    e.g.  new-project sealed-city
#   new-project <slug> "Title" "Author"   set metadata up front
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$ROOT/config/writing.conf" ] && . "$ROOT/config/writing.conf"
SLUG="${1:-}"
[ -n "$SLUG" ] || { echo "Usage: new-project <slug> [\"Title\"] [\"Author\"]"; exit 1; }
case "$SLUG" in
  *[/\ ]*) echo "Use a folder-friendly name without spaces or slashes, e.g. sealed-city"; exit 1 ;;
esac
PDIR="$ROOT/projects/$SLUG"
[ -e "$PDIR" ] && { echo "Project '$SLUG' already exists at $PDIR"; exit 1; }
TITLE="${2:-Working Title}"
AUTHOR="${3:-${AUTHOR_NAME:-Author Name}}"
mkdir -p "$PDIR/manuscript" "$PDIR/notes" "$PDIR/compiled"
cat > "$PDIR/metadata.yaml" <<META
---
title: "$TITLE"
author: "$AUTHOR"
lang: en
---
META
cat > "$PDIR/manuscript/01-chapter-one.md" <<'CH1'
# Chapter One

Start here. Each chapter or scene lives in its own numbered file, and
`compile` stitches them together in filename order.
CH1
cat > "$PDIR/notes/worldbuilding.md" <<'NOTE'
# Notes

Outlines, characters, worldbuilding — anything that isn't manuscript text.
`compile` ignores this folder, so jot freely.
NOTE
cat > "$PDIR/CLAUDE.md" <<'CLAUDEMD'
# Project context for Claude Code

You are helping me write a novel. The manuscript lives in `manuscript/` as
numbered Markdown files (one chapter or scene each); `notes/` holds material
that is not part of the book. Treat `manuscript/` as the prose and `notes/`
as reference.

## How to help
- Preserve MY voice. Suggest and edit surgically — do not rewrite wholesale
  or smooth my style into something generic.
- When you change a file, make the smallest edit that does the job and show
  me the diff so I can accept or reject it.
- For brainstorming, talk it through first; don't jump to editing files.
- Prefer concrete, specific suggestions over vague praise. Honest notes,
  including what isn't working, are welcome.

## Voice & conventions
- Point of view: <e.g. third limited, past tense>
- Tone / register: <e.g. wry, grounded, sparing with adverbs>
- Spelling: <e.g. British English; the author also writes Swedish>
- Things to avoid: <pet peeves — clichés, em-dash overuse, etc.>

## Story so far
- Logline: <one sentence>
- Setting: <world / time / place>
- POV characters: <names + one line each>

## World rules
<Hard facts of the world that must stay consistent — geography, magic limits,
history, who knows what. Add as you go; point me at notes/ files too.>
CLAUDEMD
echo "Created project '$SLUG' at $PDIR"
echo "  title:  $TITLE"
echo "  author: $AUTHOR"
echo "Next:  write $SLUG     (it'll be saved to GitHub on your next  sync)"
__WF_bin_new_project__

install_file "$ROOT/bin/new-chapter" <<'__WF_bin_new_chapter__'
#!/usr/bin/env bash
# Create a new manuscript chapter file in a project.
# Usage: new-chapter [project] "<chapter name>"
# Defaults to the sample-novel project when no project is given.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Parse inputs: either new-chapter "Chapter One", new-chapter sample-novel "Chapter Two",
# or new-chapter (defaults to sample-novel + fallback naming).
if [ "$#" -eq 0 ]; then
  PROJECT="sample-novel"
  CHAPTER_NAME=""
elif [ "$#" -eq 1 ]; then
  if [ -d "$ROOT/projects/$1" ]; then
    PROJECT="$1"
    CHAPTER_NAME=""
  else
    PROJECT="sample-novel"
    CHAPTER_NAME="$1"
  fi
else
  PROJECT="$1"
  CHAPTER_NAME="$2"
fi

PDIR="$ROOT/projects/$PROJECT"
[ -d "$PDIR" ] || { echo "No project '$PROJECT' in $ROOT/projects"; exit 1; }
MANUSCRIPT_DIR="$PDIR/manuscript"
mkdir -p "$MANUSCRIPT_DIR"

max_num=0
for f in "$MANUSCRIPT_DIR"/[0-9][0-9]-*.md; do
  [ -e "$f" ] || continue
  base="$(basename "$f")"
  num="${base%%-*}"
  if [ "$num" -gt "$max_num" ]; then
    max_num="$num"
  fi
done
next_num="$(printf '%02d' "$((max_num + 1))")"

if [ -n "$CHAPTER_NAME" ]; then
  slug="${CHAPTER_NAME// /_}"
  slug="${slug//\//_}"
  base_name="${slug}"
else
  # Convert the next chapter number to letters: 1 -> A, 2 -> B, ...
  n="$((max_num + 1))"
  letters=""
  while [ "$n" -gt 0 ]; do
    rem=$(( (n - 1) % 26 ))
    letters="$(printf '\\%03o' "$((97 + rem))")$letters"
    n=$(( (n - 1) / 26 ))
done
  base_name="Chapter_${letters}"
fi

target="$MANUSCRIPT_DIR/$next_num-$base_name.md"
if [ -e "$target" ]; then
  echo "Chapter file '$target' already exists."; exit 1
fi
cat > "$target" <<CHAPTER
# ${CHAPTER_NAME:-${base_name}}

Start writing here.
CHAPTER
echo "Created $target"
__WF_bin_new_chapter__

install_file "$ROOT/bin/writing-config" <<'__WF_bin_writing_config__'
#!/usr/bin/env bash
# Create or update your personal settings in config/writing.conf.
# Interactive when run in a terminal; otherwise just seeds from the example.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF="$ROOT/config/writing.conf"
EX="$ROOT/config/writing.conf.example"

if [ ! -t 0 ]; then
  [ -f "$CONF" ] || { cp "$EX" "$CONF" 2>/dev/null && echo "Wrote $CONF from example"; }
  exit 0
fi

[ -f "$CONF" ] && . "$CONF"
EDITOR_CMD="${EDITOR_CMD:-nvim}"; AI_CMD="${AI_CMD:-claude}"
SYNC_METHOD="${SYNC_METHOD:-git}"; SPELL_LANGS="${SPELL_LANGS:-en_us}"
AUTHOR_NAME="${AUTHOR_NAME:-Author Name}"; PANE_SPLIT="${PANE_SPLIT:-38%}"
RCLONE_REMOTE="${RCLONE_REMOTE:-writing-cloud}"; RCLONE_PATH="${RCLONE_PATH:-writing-backup/projects}"

ask() { local a; read -r -p "$1 [$2]: " a; echo "${a:-$2}"; }
echo "Personal settings (press Enter to keep the default)."
EDITOR_CMD="$(ask 'Editor (nvim/vim)' "$EDITOR_CMD")"
AI_CMD="$(ask 'Right pane (claude/shell/other cmd)' "$AI_CMD")"
SYNC_METHOD="$(ask 'Sync (git/rclone/both)' "$SYNC_METHOD")"
SPELL_LANGS="$(ask 'Spell languages (e.g. en_us or en,sv)' "$SPELL_LANGS")"
AUTHOR_NAME="$(ask 'Author name' "$AUTHOR_NAME")"

cat > "$CONF" <<CONF_BODY
# Personal settings for the writing environment. Safe to edit by hand.
# Keep the quotes — values may contain spaces.
EDITOR_CMD="$EDITOR_CMD"
AI_CMD="$AI_CMD"
SYNC_METHOD="$SYNC_METHOD"
RCLONE_REMOTE="$RCLONE_REMOTE"
RCLONE_PATH="$RCLONE_PATH"
SPELL_LANGS="$SPELL_LANGS"
AUTHOR_NAME="$AUTHOR_NAME"
PANE_SPLIT="$PANE_SPLIT"
CONF_BODY
echo "Wrote $CONF"
__WF_bin_writing_config__

install_file "$ROOT/bin/writing-git-init" <<'__WF_bin_writing_git_init__'
#!/usr/bin/env bash
# One-time: turn ~/writing into a git repo connected to GitHub.
#   writing-git-init                                  # uses GitHub CLI (gh)
#   writing-git-init git@github.com:you/writing.git   # use an existing repo URL
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
if [ ! -d .git ]; then
  git init -b main >/dev/null 2>&1 || { git init >/dev/null; git checkout -b main >/dev/null 2>&1 || true; }
  echo "Initialized git repo in $ROOT"
fi
cat > .gitignore <<'GI'
# generated output (regenerable with `compile`)
compiled/
*.docx
*.epub
*.pdf
# OS / editor noise
.DS_Store
*.swp
# personal settings (per-machine)
config/writing.conf
# update backups made by setup-writing.sh
.backups/
GI
git add -A
git commit -m "writing: initial commit" >/dev/null 2>&1 || echo "  (nothing new to commit)"
git branch -M main 2>/dev/null || true
if git remote get-url origin >/dev/null 2>&1; then
  echo "Remote 'origin' already set: $(git remote get-url origin)"; git push -u origin main
elif [ "${1:-}" != "" ]; then
  git remote add origin "$1"; git push -u origin main; echo "Connected to $1 and pushed."
elif command -v gh >/dev/null 2>&1; then
  gh repo create writing --private --source=. --remote=origin --push
  echo "Created a private GitHub repo 'writing' and pushed."
else
  echo
  echo "Almost there. Finish with either:"
  echo "  A) install GitHub CLI, run 'gh auth login', then re-run writing-git-init"
  echo "  B) make an EMPTY private repo on github.com, then:"
  echo "       git remote add origin git@github.com:<you>/writing.git && git push -u origin main"
fi
__WF_bin_writing_git_init__

# --- 4. Yours: personal config + sample project (created once, then kept) ----
write_if_absent "$ROOT/projects/sample-novel/metadata.yaml" <<'__WF_projects_sample_novel_metadata_yaml__'
---
title: "Working Title"
author: "Author Name"
lang: en
---
__WF_projects_sample_novel_metadata_yaml__

write_if_absent "$ROOT/projects/sample-novel/manuscript/01-chapter-one.md" <<'__WF_projects_sample_novel_manuscript_01_chapter_one_md__'
new words
__WF_projects_sample_novel_manuscript_01_chapter_one_md__

write_if_absent "$ROOT/projects/sample-novel/manuscript/02-chapter-two.md" <<'__WF_projects_sample_novel_manuscript_02_chapter_two_md__'
# Chapter Two

Replace these with your own prose. Drag a new scene into being, split it
off into its own file when it grows, and reorder by renaming. The text is
plain Markdown, so it stays readable and yours forever.
more words
__WF_projects_sample_novel_manuscript_02_chapter_two_md__

write_if_absent "$ROOT/projects/sample-novel/notes/worldbuilding.md" <<'__WF_projects_sample_novel_notes_worldbuilding_md__'
# Notes

Anything that isn't manuscript text — outlines, characters, worldbuilding.
These files are ignored by `compile`, so jot freely.
__WF_projects_sample_novel_notes_worldbuilding_md__

write_if_absent "$ROOT/projects/sample-novel/CLAUDE.md" <<'__WF_projects_sample_novel_CLAUDE_md__'
# Project context for Claude Code

You are helping me write a novel. The manuscript lives in `manuscript/` as
numbered Markdown files (one chapter or scene each); `notes/` holds material
that is not part of the book. Treat `manuscript/` as the prose and `notes/`
as reference.

## How to help
- Preserve MY voice. Suggest and edit surgically — do not rewrite wholesale
  or smooth my style into something generic.
- When you change a file, make the smallest edit that does the job and show
  me the diff so I can accept or reject it.
- For brainstorming, talk it through first; don't jump to editing files.
- Prefer concrete, specific suggestions over vague praise. Honest notes,
  including what isn't working, are welcome.

## Voice & conventions
- Point of view: <e.g. third limited, past tense>
- Tone / register: <e.g. wry, grounded, sparing with adverbs>
- Spelling: <e.g. British English; the author also writes Swedish>
- Things to avoid: <pet peeves — clichés, em-dash overuse, etc.>

## Story so far
- Logline: <one sentence>
- Setting: <world / time / place>
- POV characters: <names + one line each>

## World rules
<Hard facts of the world that must stay consistent — geography, magic limits,
history, who knows what. Add as you go; point me at notes/ files too.>
__WF_projects_sample_novel_CLAUDE_md__

# Personal settings: seed from the example on first run, keep yours thereafter.
write_if_absent "$ROOT/config/writing.conf" < "$ROOT/config/writing.conf.example"

# Make sure update backups are never committed/synced, even before git-init.
GI="$ROOT/.gitignore"
if ! { [ -f "$GI" ] && grep -qxF '.backups/' "$GI"; }; then
  echo '.backups/' >> "$GI"
fi

chmod +x "$ROOT"/bin/*

# --- 5. PATH (bash + zsh / macOS default shell) -------------
if ! echo ":$PATH:" | grep -q ":$ROOT/bin:"; then
  LINE="export PATH=\"$ROOT/bin:\$PATH\""
  RCS=()
  [ -e "$HOME/.bashrc" ] && RCS+=("$HOME/.bashrc")
  [ -e "$HOME/.zshrc" ]  && RCS+=("$HOME/.zshrc")
  [ "${#RCS[@]}" -eq 0 ] && RCS+=("$HOME/.profile")
  for rc in "${RCS[@]}"; do
    grep -qxF "$LINE" "$rc" 2>/dev/null || echo "$LINE" >> "$rc"
    echo "    added $ROOT/bin to PATH in $rc"
  done
fi

echo
if [ "$MODE" = "update" ]; then
  echo "============================================================"
  echo " Updated. Your writing.conf and projects were left as-is."
  [ "$_backed_up" = "1" ] && echo " Replaced files were backed up in: $BACKUP_DIR"
  echo " New settings (if any) appear in config/writing.conf.example;"
  echo " add the lines you want to your config/writing.conf."
  echo "============================================================"
else
  cat <<DONE
============================================================
 Done. Next steps:
   1. Reload your shell:   source your shell rc (or open a new terminal)
   2. Personalize:         writing-config    (editor, AI/terminal, sync, langs, author)
   3. Connect to GitHub:   writing-git-init  (if your sync uses git)
   4. AI side pane:        install Node.js + Claude Code, then 'claude' to log in
                           (skip if you set AI_CMD=shell for a plain terminal)
   5. Each session:        pull -> write -> sync
       new-project  start a book        compile  manuscript -> .docx
       backup       extra rclone copy    writing-config  change settings

 To update later: just re-run this script. Commands and shared configs
 refresh to the new version; your settings and projects stay put.
============================================================
DONE
fi