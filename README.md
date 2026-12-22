<p align="center">
  <img src="assets/mochi.gif" width="980" alt="BashBuddy — Mochi, an orange kitten, blinks and offers a high five from the dock">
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

In an interactive **Bash 4.2+** shell, run

```bash
git clone https://github.com/DTforwhat/BashBuddy.git "$HOME/BashBuddy"
source "$HOME/BashBuddy/mochi.sh"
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
| `bashbuddy dock` | The default. Show the user, directory and time on the top edge. Type on the second line. |
| `bashbuddy dock right` | Force a 14-column margin for Mochi at the far right. Requires terminal support for left/right margins. |
| `bashbuddy dock top` | Keep full-width output above the five rows of cat art. |
| `bashbuddy side` or `bashbuddy sill` | Show Mochi on the right in six rows above your usual prompt. |
| `bashbuddy mini` | Draw a smaller, three-row kitten on the right. |
| `bashbuddy inline` or `bashbuddy on` | Put a tiny face beside your usual prompt. |
| `bashbuddy show` | Print a portrait and current stats once. |
| `bashbuddy play` | Animate the resting kitten in dock and side modes, or the portrait in other modes. Press **Q** to return. |
| `bashbuddy off` | Remove the prompt hook in this shell. Your save remains. |

### How the dock works

Mochi sits against the right edge. The heart and sparkle hover one pixel above her forehead. The dock extends to the last column and leaves the entire input line available for editing. Long paths keep their last components, and the clock updates at each prompt.

**Output beside Mochi** is the default on recognized terminals with [left and right margins](https://ghostty.org/docs/vt/csi/decslrm). The cat takes 13 columns plus one blank column. In an 80-column window, output wraps at 66 columns and runs down to the top edge of the dock. BashBuddy restores full width for Readline.

BashBuddy uses terminal identifiers for Ghostty, iTerm2, XTerm and VTE 0.84+. With an unknown terminal, including a generic `xterm-256color` over SSH, it keeps five rows above the dock clear to protect output. If your terminal supports margins, use `bashbuddy dock right`. Set `BASHBUDDY_DOCK=right` or `BASHBUDDY_DOCK=top` before sourcing to choose a persistent layout. Use `bashbuddy dock auto` for automatic selection.

**Long logs or full-screen programs?** Use `bashbuddy dock top` for full-width output. Some terminals drop lines from scrollback when scrolling a partial-width region. Programs that position the cursor themselves may also ignore the right margin.

**Press Enter** and Bash clears the dock and the typed line before running the command. The next prompt draws a single fresh dock. Use **↑** to recall a command or **Ctrl+C** to cancel input. BashBuddy uses Bash builtins and terminal escape sequences, with no output capture, key bindings or background process.

Mochi changes pose between commands. Set `BASHBUDDY_TAIL=off` to disable tail blinking in mini and inline modes. Full animation runs only in `bashbuddy play`, which takes keyboard input until you quit.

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

Shells using the same home directory share `~/.bashbuddy-mochi-v1`. The first care action creates a one-line snapshot of Mochi's food, energy, bond, sleep state, timers and current reaction. Each action replaces that line. Other windows catch up at the next prompt or about once per second in play mode.

Writers coordinate through a sibling `.lock` file on the same local filesystem. It holds a pending snapshot during a write so another shell can recover an interrupted save. It is empty after a successful write. Ordinary prompts only read the save.

When upgrading, reload BashBuddy in all open shells before interacting. BashBuddy can read the old action journal and replaces it with one snapshot on your next care action. Older versions cannot read the new format. The original six-field `~/.mochi-kitten/save` is still imported when starting fresh and stays untouched.

- To keep a separate kitten, set `BASHBUDDY_FILE="$HOME/.mochi-work"` before sourcing. Pick a new path in a private, writable directory.
- BashBuddy keeps no interaction history, never reads shell history and uses no network connection.
- To uninstall, run `bashbuddy off` and remove the BashBuddy lines from `~/.bashrc`. Existing saves stay in place.

## Troubleshooting

- **No kitten?** Check `echo "$BASH_VERSION"` and source the file in Bash, not `sh`. Put the source line after any theme that replaces `PROMPT_COMMAND`.
- **Small window?** Dock needs at least 42 columns and 8 rows. Side and mini need 42 × 16. Smaller windows fall back to inline. The prompt pet hides below 28 columns. Play mode needs at least 42 × 12.
- **Usual prompt missing?** Dock temporarily replaces `PS1`. Run `bashbuddy off` to restore your prompt.
- **Dock shows a tiny face?** Bash 4.2 and 4.3 use a one-shot `DEBUG` trap to clear the frame. If you already have a `DEBUG` trap, BashBuddy leaves it in place and switches to inline. Bash 4.4+ uses `PS0` and requires `promptvars` (on by default).
- **Window resized?** The dock redraws at the next prompt. Press Enter once after resizing. A drastic reduction in window size can push parts of the old frame beyond the visible screen before Bash can erase them.
- **Misaligned pixels?** Use a UTF-8 locale, a 256-color terminal and a monospace font with single-cell block characters. Set `NO_COLOR=1` for plain-text prompts. Dock then falls back to inline.
- **Save error?** Check ownership of the save and its `.lock` file, and make sure their directory is writable for care actions. BashBuddy refuses symbolic links and never executes save data.

## Development

```bash
bash -n mochi.sh
bash tests/state.sh
python3 tests/terminal.py
python3 tests/benchmark.py
```

Python is used only by the test harness. The pseudo-terminal checks cover line wrapping, editing, history recall, Ctrl+C, window resizing, prompt hooks and returning from play mode. See [GitHub Actions](https://github.com/DTforwhat/BashBuddy/actions) for the Bash version checks.

The optional benchmark uses the first Bash on `PATH` and an isolated save. It times a `:` command through receipt of the next prompt, including terminal I/O. Compare the plain Bash baseline to both dock layouts. Startup, terminal painting and network latency are outside this measurement.
