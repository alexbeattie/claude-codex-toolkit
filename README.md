# claude-codex-toolkit

Terminal tooling for running **Codex** and **Claude Code** side by side without
burning money or plan quota blindly: auth switching, live usage/cost meters,
and a two-model dispatch harness that routes each task to the cheapest model
that can handle it.

Everything is plain zsh/bash + python3 stdlib — no dependencies to install
beyond the two CLIs themselves (`codex`, `claude`) and `tmux` for the harness.

## The mental model: three different meters

You are metered in **three separate ways**, and each tool answers a different
question:

| Meter | Applies when | Tool | The question it answers |
|---|---|---|---|
| **Plan limits** | Codex in **ChatGPT mode** | `codex-plan` | "How much of my subscription is left before I'm cut off?" |
| **API dollars** | Codex in **API mode** | `codex-usage` | "How much money is this session spending?" |
| **Context window** | both tools, always | `codex-usage` / `claude-usage` | "Am I about to run out of room in this conversation?" |

- **Plan limits** are a *cap that resets* — you don't pay per token, you just
  get throttled at 100% until the window rolls over.
- **API dollars** are *real spend* — every token costs money, no cap.
- **Context window** is *per-conversation* — unrelated to billing; hitting it
  forces a new thread.

## Install

```bash
git clone https://github.com/alexbeattie/claude-codex-toolkit.git
cd claude-codex-toolkit
./install.sh          # copies bin/ to ~/.codex/bin and adds it to your PATH
```

Or manually: copy `bin/*` anywhere on your `PATH`. The scripts locate each
other relative to their own directory, so keep them together.

## The commands

### Usage & cost monitoring

| Command | What it does |
|---|---|
| `ai-usage [--watch]` | Everything in one view: Codex plan + Codex session + Claude session |
| `codex-plan` | ChatGPT-plan usage — % of your limits used, when they reset |
| `codex-usage [--watch]` | Codex session token + cost monitor |
| `claude-usage [--watch]` | Claude session token + cost monitor |

`--watch` (or `-w`) refreshes every 5s; Ctrl-C to stop.

`codex-plan` reads **OpenAI's own accounting** from the `rate_limits` events
in `~/.codex/sessions/` — not an estimate. Catch: it only updates while
actively using Codex in ChatGPT mode; the output prints how old the reading is.

`codex-usage` / `claude-usage` follow the most recent session file
(`~/.codex/sessions/`, `~/.claude/projects/`). Token counts are exact; dollar
figures are estimates at configurable per-1M rates:

```sh
# defaults are set at the top of each script; override per-run:
CODEX_PRICE_IN=10 CODEX_PRICE_CACHED=1 CODEX_PRICE_OUT=45 codex-usage
CLAUDE_PRICE_IN=3 CLAUDE_PRICE_OUT=15 claude-usage
```

Check current rates against the OpenAI and Anthropic pricing pages and edit
the defaults at the top of each script to match your models.

### Auth switching (Codex)

| Command | What it does |
|---|---|
| `codex-which` | Show current Codex auth mode + model |
| `codex-api` | Switch Codex → API billing (reads `OPENAI_API_KEY` from `~/.zshrc`) |
| `codex-chatgpt [--browser]` | Switch Codex → ChatGPT subscription (device-code login) |

The efficient-operator loop:

1. `codex-plan` — check headroom before a big session.
2. Plenty left → work normally on the subscription (no per-token cost).
3. Near 100% → either wait for the reset, or `codex-api` to keep going
   pay-as-you-go (watch spend with `codex-usage`).
4. After the reset → `codex-chatgpt` to stop spending API dollars.

Notes:

- The Codex desktop app and CLI **share** `~/.codex/config.toml` and
  `~/.codex/auth.json`. Fully quit and relaunch the desktop app after an
  auth switch — it caches state at launch.
- `codex-chatgpt` uses device-code login by default because the
  localhost-callback browser flow can hang; `--browser` forces the old flow.

### The two-model harness (`hx`)

Route each task to the cheapest model that can handle it. The premise: Codex
on a subscription has **zero marginal cost** (it draws plan quota), while
Claude on API costs **real dollars per token** — so volume work should default
to Codex and only escalate when the task genuinely needs it.

| Command | What it does |
|---|---|
| `hx "task"` | Classify the task (free, via Codex), route it to codex or claude, log to a ledger |
| `hx -c "task"` | Classify only — print the verdict, don't run |
| `hx -m codex\|claude "task"` | Force a model, skip the classifier |
| `hx ledger` | Show dispatch history: how many free vs paid runs |
| `hx-scout "task"` | Scout-then-finish chain: Codex (free) reads the repo and writes an implementation brief → you approve → Claude implements from the brief |
| `hx-tmux [dir]` | Build the tmux cockpit: two executor panes + dispatcher + live `ai-usage --watch` |

```text
┌─────────────────────┬─────────────────────┐
│  CODEX (executor)   │  CLAUDE (executor)  │
├─────────────────────┴─────────────────────┤
│  DISPATCHER  (type: hx "task")            │
├───────────────────────────────────────────┤
│  ai-usage --watch                         │
└───────────────────────────────────────────┘
```

The classifier prompt and output schema live in `bin/_classify_prompt.txt`
and `bin/_classify_schema.json` — edit the prompt to change the routing
policy (which tasks deserve the expensive model, how strict to get as plan
quota runs low, etc.). Classification itself runs on Codex, so it's free.

**Caveats before relying on `hx`:**

- The scripts reference specific models in comments/labels (e.g. gpt-5.5,
  Opus 4.8). Routing logic doesn't depend on them, but update
  `_classify_prompt.txt` and the pane labels to match your actual setup.
- `hx` passes `--effort` to `claude -p`; verify that flag matches your
  Claude Code version and adjust `run_claude()` if needed.
- Outside tmux, `hx` runs tasks inline; inside the `hx-tmux` session it
  dispatches to the panes via `send-keys`.

## Where things live

```text
~/.codex/bin/               # these scripts (after install)
~/.codex/config.toml        # Codex model + plugins + hooks (shared app/CLI)
~/.codex/auth.json          # Codex auth mode (shared app/CLI)
~/.codex/sessions/          # Codex session logs — plan + usage data source
~/.codex/harness-ledger.jsonl  # hx dispatch history
~/.claude/projects/         # Claude Code session logs — usage data source
```

## Compatibility

Built on macOS against the Codex CLI/desktop app and Claude Code as of
mid-2026. Both tools evolve quickly; the session-log formats these scripts
parse (`token_count` / `rate_limits` events, `message.usage` fields) may
shift. Everything fails soft — if a parser comes up empty you get "no usage
recorded yet," not a crash. Should work on Linux for the CLI-only parts
(usage meters, `hx`); `codex-plan` window naming and the install script
assume zsh but degrade gracefully.
