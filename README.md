<p align="center">
  <img src="assets/mochi.gif" width="840" alt="BashBuddy — Mochi, an orange pixel kitten with a mint collar, blinks and raises a paw">
</p>

<h1 align="center">BashBuddy</h1>
<p align="center"><strong>A tiny kitten that lives beside your Bash prompt.</strong></p>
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
bashbuddy show
```

The first command downloads the repository. Only [`mochi.sh`](mochi.sh) is needed at runtime. You can also save just that file and source it from its location. Running `bash mochi.sh` on its own prints a status report. **Source the file** to put Mochi in the current prompt.

To start automatically, add this line once at the **end** of `~/.bashrc`, after your prompt theme.

```bash
[[ $- == *i* && -r "$HOME/BashBuddy/mochi.sh" ]] && source "$HOME/BashBuddy/mochi.sh"
```

## Where Mochi sits

![Inline shows a tiny kitten beside the prompt. Side draws three rows of pixel art at the right above the next command.](assets/layouts.svg)

| Command | What happens |
| --- | --- |
| `bashbuddy inline` | Default. A one-line face sits before your existing prompt. |
| `bashbuddy side` | A small pixel kitten appears at the right above each new prompt. This uses scrollback and keeps the input line clear. |
| `bashbuddy show` | Print a full-body portrait and current stats once. |
| `bashbuddy play` | Open the animated interaction view in the current terminal. Press **Q** to return. |
| `bashbuddy off` | Remove the prompt pet in this shell. Your save remains. |
| `bashbuddy on` | Bring back the inline kitten. |

**Why the cat stays out of your typing.** BashBuddy draws when Bash prepares a prompt. Neither layout starts a writer that competes with Readline, your editor, or command output. The terminal itself can blink the tail tip while you type. Some terminals ignore blink. The full animation runs only during `bashbuddy play`, which temporarily takes keyboard input. Side mode is part of the terminal transcript, not a pinned sidebar.

For a permanent preference, put these optional settings **before** the source line in `~/.bashrc`.

```bash
BASHBUDDY_MODE=side    # inline, side or off
BASHBUDDY_TAIL=off     # disable terminal blink
```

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

**First trick:** try `bashbuddy pet`, `bashbuddy feed`, then `bashbuddy five`. With a fresh save, that's 12 bond — enough for Mochi to start asking for high fives. At 40 she shows affection on her own. At 80 she asks to play more often.

Food drops by one point every ten minutes. Energy returns by one point every two minutes awake or every five seconds asleep. Time away counts. **Bond never decays, and Mochi never ages or dies.**

## Shared saves

Shells using the same home directory share `~/.bashbuddy-mochi-v1`. A new journal is created on the first care action. Each action adds a short timestamped record. Other windows catch up at the next prompt or about once per second in play mode. Use a local filesystem for concurrent sessions.

If you have an older `~/.mochi-kitten/save`, BashBuddy reads its six numeric fields when starting a fresh journal. The old file stays untouched. After the first action, the new journal is independent.

- To keep a separate kitten, set `BASHBUDDY_FILE="$HOME/.mochi-work"` before sourcing. Pick a new path in a private, writable directory.
- Saves contain pet state and actions. BashBuddy does not record your shell commands, read your history or use the network.
- To uninstall, run `bashbuddy off` and remove the source line from `~/.bashrc`. Existing saves stay in place.

## Troubleshooting

- **No kitten?** Check `echo "$BASH_VERSION"` and source the file in Bash, not `sh`. Put the source line after any theme that replaces `PROMPT_COMMAND`.
- **Small window?** Side mode falls back to inline below 42 columns or 16 rows. The prompt pet hides below 28 columns. Play mode needs at least 42 × 12.
- **Misaligned pixels?** Use a UTF-8 locale, a 256-color terminal and a monospace font with single-cell block characters. Set `NO_COLOR=1` for plain-text prompts.
- **Save error?** Check that the journal is a readable regular file owned by your user. BashBuddy refuses symbolic links and does not run save data as code.

## Development

```bash
bash -n mochi.sh
bash tests/state.sh
python3 tests/terminal.py
```

Python is used only by the test harness. The pseudo-terminal checks cover line wrapping, editing, history recall, Ctrl+C, window resizing, prompt hooks and returning from play mode. See [GitHub Actions](https://github.com/DTforwhat/BashBuddy/actions) for the Bash version checks.
