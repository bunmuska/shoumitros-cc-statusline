# shoumitros-cc-statusline

A powerline-style status line for [Claude Code](https://claude.ai/code) combining:
- **Visual style**: [pyccsl](https://github.com/wolfdenpublishing/pyccsl) default theme (256-color + true-color segments)
- **Details**: [ClaudeCodeStatusLine](https://github.com/daniel3303/ClaudeCodeStatusLine) (model, tokens, effort, rate limits)

## What it shows

```
[Model] [dir@branch] [tokens/total %] [effort] [5h %] [7d %] [extra $]
```

| Segment | Color | Content |
|---|---|---|
| Model | Gray | Current Claude model name |
| Directory | Orange | Folder name @ git branch (+ diff stats if any) |
| Tokens | Purple | Used / total context tokens (%) |
| Effort | Yellow | Reasoning effort level (low / med / high / max) |
| 5h | Red | 5-hour rate limit usage % and reset time |
| 7d | Dark blue | 7-day rate limit usage % and reset date |
| Extra | Green | Extra usage credits spent / limit (if enabled) |

Rate limits use Claude's built-in data when available, otherwise fall back to the OAuth API (cached 60s).

## Requirements

- **macOS or Linux** with bash 3.2+
- **[jq](https://jqlang.org)** — `brew install jq`
- **[A Nerd Font](https://www.nerdfonts.com)** for the powerline arrows — `brew install --cask font-meslo-lg-nerd-font`
- A **Claude Pro/Max** subscription (for rate limit data)

## Installation

### 1. Install dependencies

```bash
brew install jq
brew install --cask font-meslo-lg-nerd-font
```

Then set your terminal font to **MesloLGS Nerd Font** (or another Nerd Font variant):
- **iTerm2**: Preferences → Profiles → Text → Font
- **Terminal.app**: Settings → Profiles → Font
- **VS Code**: `"terminal.integrated.fontFamily": "MesloLGS Nerd Font"`

### 2. Copy the script

```bash
cp statusline.sh ~/.claude/statusline.sh
chmod +x ~/.claude/statusline.sh
```

### 3. Configure Claude Code

Add (or update) the `statusLine` block in `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash /Users/YOUR_USERNAME/.claude/statusline.sh"
  }
}
```

Replace `YOUR_USERNAME` with your macOS username (`whoami`).

### 4. Restart Claude Code

The status line will appear at the bottom of the Claude Code interface.

## Customization

Colors are defined at the top of `statusline.sh`:

```bash
BG_MODEL=240          # gray
BG_FOLDER=208         # orange
BG_GIT=75             # light blue (git diff stats segment)
BG_TOKENS=141         # purple
BG_EFFORT=220         # yellow
BG_5H=196             # red
BG_7D="0;75;251"      # dark blue (RGB)
BG_EXTRA="50;200;50"  # green (RGB)
```

- Single numbers use **256-color** ANSI codes
- `"R;G;B"` strings use **24-bit true-color** (requires a terminal with true-color support)

## Credits

- Segment rendering approach adapted from [pyccsl](https://github.com/wolfdenpublishing/pyccsl) by wolfdenpublishing
- Status line details/logic adapted from [ClaudeCodeStatusLine](https://github.com/daniel3303/ClaudeCodeStatusLine) by daniel3303
