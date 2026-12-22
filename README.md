<p align="center">
  <img src="assets/mochi.gif" width="980" alt="BashBuddy — Mochi, an orange kitten, blinks and offers a high five from the windowsill">
</p>

<h1 align="center">BashBuddy</h1>
<p align="center"><strong>A little orange kitten for your Bash prompt.</strong></p>
<p align="center">Bash 4.2+ · One script · No tmux · No background process</p>
<p align="center">
  <a href="#quick-start">Quick start</a> &nbsp; · &nbsp;
  <a href="#where-mochi-sits">Layouts</a> &nbsp; · &nbsp;
  <a href="#care-for-mochi">Care</a> &nbsp; · &nbsp;
  <a href="#troubleshooting">Troubleshooting</a>
</p>

Mochi is a forever kitten. Share a snack, catch a high five, or keep working while she naps. Her bond with you grows across terminal sessions.

## Quick start

In an interactive **Bash** shell, run

```bash
git clone https://github.com/DTforwhat/BashBuddy.git "$HOME/BashBuddy"
source "$HOME/BashBuddy/mochi.sh"
bashbuddy dock
```

Already cloned the repository? Update and reload it in your current shell.

```bash
git -C "$HOME/BashBuddy" pull --ff-only
source "$HOME/BashBuddy/mochi.sh"
bashbuddy dock
```

Only [`mochi.sh`](mochi.sh) is needed at runtime. **Source the file** in Bash to install the prompt hook. Running `bash mochi.sh` prints a status report.

To start with the dock in every new window, add these lines once at the end of `~/.bashrc`, after your prompt theme.

```bash
BASHBUDDY_MODE=dock
[[ $- == *i* && -r "$HOME/BashBuddy/mochi.sh" ]] && source "$HOME/BashBuddy/mochi.sh"
```

## Where Mochi sits

![Dock mode with Mochi resting her paws on the upper edge of the Bash input line](assets/layouts.svg)

| Command | What happens |
| --- | --- |
| `bashbuddy dock` | Move each new prompt to the bottom of the terminal. Mochi rests her paws on the top edge of the input box. |
| `bashbuddy side` or `bashbuddy sill` | Show the same 28-column, six-row windowsill on the right above the prompt, wherever it appears. |
| `bashbuddy mini` | Draw a smaller, three-row kitten on the right. |
| `bashbuddy inline` or `bashbuddy on` | Put a tiny face beside your usual prompt. This is the default. |
| `bashbuddy show` | Print a portrait and current stats once. |
| `bashbuddy play` | Animate the windowsill in dock and side modes, or the portrait in other modes. Press **Q** to return. |
| `bashbuddy off` | Remove the prompt hook in this shell. Your save remains. |

### How the dock works

BashBuddy draws the frame when Bash asks for the next command. **Readline still handles typing, history and completion.** Long commands wrap normally and may replace the right edge of the frame. Commands and full-screen programs can use the entire terminal. Earlier frames stay in scrollback.

Mochi changes pose between commands. Terminals that support blinking text can blink her tail tip as you type. Set `BASHBUDDY_TAIL=off` to disable this. Full animation runs only in `bashbuddy play`, which takes keyboard input until you quit.

For a different startup layout, set `BASHBUDDY_MODE` to `inline`, `side`, `mini` or `off` before sourcing. Each window can use a different layout.

## Care for Mochi

Use `bashbuddy` or the shorter `mochi` command. If you already have a `mochi` alias or function, it keeps its old meaning. Use `bashbuddy` in that case.

| Command | Play key | Effect |
| --- | :---: | --- |
| `bashbuddy pet` | **P** | +3 bond once a minute. Extra pats still earn a purr. |
| `bashbuddy feed` | **F** | +25 food and +5 bond when food is 85 or lower. |
| `bashbuddy five` | **H** | +4 bond for a high five, or +8 during a raised-paw invitation. Costs 10 energy and 4 food. |
| `bashbuddy sleep` / `bashbuddy wake` | **S** | Toggle sleep in play mode. Sleeping restores energy faster. |
| `bashbuddy status` | — | Show bond, food and energy. |
| `bashbuddy help` | — | List commands. |

**First trick** — try `bashbuddy pet`, `bashbuddy feed`, then `bashbuddy five`. With a fresh save, that's 12 bond — enough for Mochi to start asking for high fives. At 40 she shows affection on her own. At 80 she asks to play more often.

Food drops by one point every ten minutes. Energy returns by one point every two minutes awake or every five seconds asleep. Time away counts. **Bond never decays, and Mochi never ages or dies.**

## Shared saves

Shells using the same home directory share `~/.bashbuddy-mochi-v1`. A new journal is created on the first care action. Each action adds a short timestamped record. Other windows catch up at the next prompt or about once per second in play mode. Use a local filesystem for concurrent sessions.

If you have an older `~/.mochi-kitten/save`, BashBuddy reads its six numeric fields when starting a fresh journal. The old file stays untouched. After the first action, the new journal is independent.

- To keep a separate kitten, set `BASHBUDDY_FILE="$HOME/.mochi-work"` before sourcing. Pick a new path in a private, writable directory.
- Saves contain pet state and actions. BashBuddy does not record your shell commands, read your history or use the network.
- To uninstall, run `bashbuddy off` and remove the BashBuddy lines from `~/.bashrc`. Existing saves stay in place.

## Troubleshooting

- **No kitten?** Check `echo "$BASH_VERSION"` and source the file in Bash, not `sh`. Put the source line after any theme that replaces `PROMPT_COMMAND`.
- **Small window?** Dock, side and mini fall back to inline below 42 columns or 16 rows. The prompt pet hides below 28 columns. Play mode needs at least 42 × 12.
- **Multiline prompt?** Dock temporarily uses a single-line prompt when it detects a newline or a literal `\n` in `PS1`. Switch to `bashbuddy side` or `bashbuddy off` to restore the original prompt.
- **Misaligned pixels?** Use a UTF-8 locale, a 256-color terminal and a monospace font with single-cell block characters. Set `NO_COLOR=1` for plain-text prompts. Dock then falls back to inline.
- **Save error?** Check that the journal is a readable regular file owned by your user. BashBuddy refuses symbolic links and does not run save data as code.

## Development

```bash
bash -n mochi.sh
bash tests/state.sh
python3 tests/terminal.py
```

Python is used only by the test harness. The pseudo-terminal checks cover line wrapping, editing, history recall, Ctrl+C, window resizing, prompt hooks and returning from play mode. See [GitHub Actions](https://github.com/DTforwhat/BashBuddy/actions) for the Bash version checks.
