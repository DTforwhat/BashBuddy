"""Exercise real interactive Bash + Readline without relying on a login profile."""
import fcntl
import os
import pty
import re
import select
import signal
import struct
import tempfile
import termios
import time

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

DEFAULT = b'TEST> '
DOCK = '╰─'.encode() + b'\x1b[0m '
ERASE = b'\x1b[r\x1b8'

def run(array):
    with tempfile.TemporaryDirectory() as home:
        pid, fd = pty.fork()
        if pid == 0:
            os.environ.update(HOME=home, TERM='xterm-256color', LC_ALL='C.UTF-8',
                              PS1='BOOT> ', USER='tester', HISTFILE='/dev/null')
            for name in ['NO_COLOR', 'PROMPT_COMMAND', 'BASHBUDDY_MODE', 'BASHBUDDY_FILE',
                         'BASHBUDDY_DOCK', 'TERM_PROGRAM', 'VTE_VERSION', 'XTERM_VERSION']:
                os.environ.pop(name, None)
            if os.getenv('TEST_BASH42'):
                os.execvp('docker', ['docker', 'run', '--rm', '-it', '--network=none',
                    '-v', os.getcwd()+':/work:ro', '-w', '/work', '-e', 'HOME=/tmp',
                    '-e', 'USER', '-e', 'PS1', '-e', 'TERM', '-e', 'LC_ALL', '-e', 'HISTFILE',
                    'bash:4.2', 'timeout', '-s', 'KILL', '35', 'bash', '--noprofile', '--norc', '-i'])
            os.execlp('bash', 'bash', '--noprofile', '--norc', '-i')

        def send(data):
            os.write(fd, data.encode())

        prompt = DEFAULT
        def until(target=None):
            target = target or prompt
            buf = b''
            deadline = time.monotonic() + 12
            while time.monotonic() < deadline:
                if select.select([fd], [], [], 0.2)[0]:
                    chunk = os.read(fd, 65536)
                    assert chunk, repr(buf[-500:])
                    buf += chunk
                    if target in buf:
                        return buf
            raise AssertionError((target, buf[-1600:]))

        def command(line):
            send(line+'\n')
            return until()

        def size(cols, rows=28):
            fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', rows, cols, 0, 0))

        def resize(cols, rows=28):
            size(cols, rows)
            if os.getenv('TEST_BASH42'):
                time.sleep(0.3)  # Docker relays the size to the inner PTY.
            # SIGWINCH may redisplay the old Readline prompt. Synchronize with
            # a marker absent from echoed input before reading the next command.
            send(r"printf '\136SYNC\136\n'" + '\n')
            until_marker = b'^SYNC^'
            data = until(until_marker)
            if prompt not in data.split(until_marker, 1)[1]:
                until()

        try:
            size(78)
            # Some entrypoints clear the inherited PS1. Use a split literal
            # so the echoed command cannot be mistaken for a new prompt.
            send("PS1='TE''ST> '\n")
            until()
            hook = 'PROMPT_COMMAND=(true)' if array else "PROMPT_COMMAND='true'"
            command(hook)
            if array:
                command('alias mochi="echo previous-mochi"')
            # Default to the right-side dock on a recognized terminal.
            prompt = DOCK
            out = command('TERM_PROGRAM=ghostty; source ./mochi.sh')
            assert out.count(b'\x1b[66G') == 6, repr(out)
            margin = b'\x1b7\x1b[?69h\x1b[1;64s\x1b8'
            reset = b'\x1b7\x1b[?69l\x1b8'
            out = command('printf "attached\\n"')
            assert out.count(b'\x1b[66G\x1b[K') == 5
            assert margin + b'attached\r\n' + reset in out, repr(out)
            assert b'\r\n\x1b[27;28r' in out
            # On 4.2 the one-shot trap may fire on PROMPT_COMMAND itself.
            empty = command('')
            assert empty.count(margin) == empty.count(reset), repr(empty[:300])
            out = command('bashbuddy dock top')
            assert reset in out
            out = command('echo wide')
            assert margin not in out and b'\n'*6 + b'\x1b[27;28r' in out.replace(b'\r', b''), repr(out[:300])
            command('unset TERM_PROGRAM; bashbuddy dock right')
            assert margin in command('echo manual')
            prompt = DEFAULT
            out = command('bashbuddy inline')
            assert reset in out and out.count('▟'.encode()) == 1, repr(out)
            out = command('source ./mochi.sh')
            assert out.count('▟'.encode()) == 1, repr(out)
            command('false')
            out = command('printf "status=%s" "$?"')
            assert b'status=1' in out, repr(out)
            # Wrap the line, edit it, recall it, then interrupt.
            send('printf "value=%s" ' + ('x' * 125) + 'a\x7fb\n')
            out = until()
            assert b'value=' + b'x'*125 + b'b' in out, repr(out)
            send('\x1b[A\n')
            out = until()
            assert b'value=' + b'x'*125 + b'b' in out, repr(out)
            send('aborted\x03')
            until()
            if array:
                assert b'previous-mochi' in command('mochi')
            assert b'Bond +3' in command('bashbuddy pet')
            resize(24)
            assert '▟'.encode() not in command('true')
            resize(78)
            out = command('bashbuddy mini')
            assert b'\x1b[65G' in out, repr(out)
            assert out.count(b'\x1b[65G') == 3
            assert b'\x1b[5;38;5;' in out
            out = command('bashbuddy side')
            assert out.count(b'\x1b[65G') == 6, repr(out)
            assert b'5;79' not in out
            out = command('printf "NO_NEWLINE"')
            assert b'NO_NEWLINE\r' in out and out.count(b'\x1b[65G') == 6, repr(out)
            assert b'\x1b[5;38;5;' not in command('bashbuddy sleep')
            command('bashbuddy wake')
            resize(38)
            out = command('true')
            assert b'\x1b[65G' not in out and '▟'.encode() in out, repr(out)
            resize(78)
            out = command('bashbuddy sill')
            assert out.count(b'\x1b[65G') == 6, repr(out)
            out = command('BASHBUDDY_TAIL=off')
            assert b'\x1b[5;38;5;' not in out
            legacy = b'legacy=1' in command('printf "legacy=%d" "$((1-__bb_has_ps0))"')
            if os.getenv('TEST_BASH42'):
                assert legacy
            before = b'' if legacy else b'PRE:'
            prompt = DOCK
            out = command('cd "$HOME"; mkdir -p BashBuddy; cd BashBuddy; PS0="PRE:"; bashbuddy dock')
            assert b'\x1b[27;28r\x1b[22;1H' in out, repr(out)
            assert out.count(b'\x1b[66G') == 6
            assert out.count('╭'.encode()) == 1
            assert '╮'.encode() not in out and '╯'.encode() not in out
            header, lower = out.split(b'\x1b[0;2;4;38;5;79m')
            assert b'tester' in header and b'BashBuddy' in header
            assert re.search(rb'\d\d:\d\d:\d\d', header)
            assert DEFAULT not in lower and b' ' * 78 in lower
            assert b'tester' not in lower and b'BashBuddy' not in lower
            out = command('printf "END_OF_OUTPUT"')
            assert ERASE+b'\r\x1b[J'+before+b'END_OF_OUTPUT' in out, repr(out)
            assert b'\x1b[J'+before+b'fail' in command('echo fail >&2')
            out = command('printf ONE; printf TWO')
            assert out.count(ERASE) == 1 and b'ONETWO' in out, repr(out)
            command('false')
            assert b'code=1' in command('printf "code=%s" "$?"')
            assert ERASE in command('')
            assert b'PRE:' not in command('')
            # Readline can echo PS1 again during SIGINT handling. Wait for
            # the typed text, then for cleanup followed by the new prompt.
            send('aborted')
            until(b'aborted')
            send('\x03')
            out = until(ERASE)
            if DOCK not in out.split(ERASE, 1)[1]:
                out += until()
            assert out.index(ERASE) < out.rindex(DOCK), repr(out)
            send('printf "dock=%s" ' + 'x'*125 + 'a\x7fb\n')
            assert b'dock=' + b'x'*125 + b'b' in until()
            send('\x1b[A\n')
            assert b'dock=' + b'x'*125 + b'b' in until()
            out = command('cd "$HOME"; mkdir -p "目录/项目"; cd "目录/项目"')
            assert '~/目录/项目'.encode() in out
            resize(42, 8)
            assert b'\x1b[7;8r' in command('true')
            prompt = DEFAULT
            resize(38)
            assert b'\x1b[27;28r' not in command('true')
            prompt = DOCK
            resize(78)
            assert b'\x1b[27;28r' in command('true')
            send('bashbuddy play\n')
            assert until(b'[Q]uit').count(b'\x1b[15G') >= 6
            send('q')
            until()
            prompt = DEFAULT
            out = command('bashbuddy off')
            assert b'\x1b[27;28r' not in out and DOCK not in out
            assert b'old=PRE:' in command('printf "old=%s" "$PS0"')
            if legacy:
                assert b'__bb_close' not in command('trap -p DEBUG')
                out = command("trap ':' DEBUG; bashbuddy dock")
                assert '▟'.encode() in out and DOCK not in out, repr(out)
                command('bashbuddy off')
                assert b"trap -- ':' DEBUG" in command('trap -p DEBUG')
                command('trap - DEBUG')
            else:
                assert b'PRE:original' in command('echo original')
            assert b'__bb_close' not in command('trap -p EXIT')
            out = command('declare -p PROMPT_COMMAND')
            assert b'true' in out and b'__bb_prompt' not in out, repr(out)
        finally:
            # An interactive PID 1 can ignore HUP. Explicitly leave the
            # disposable test shell and bound cleanup even on an assertion.
            try:
                send('exit\n')
                for _ in range(30):
                    if os.waitpid(pid, os.WNOHANG)[0]:
                        break
                    time.sleep(.05)
                else:
                    os.kill(pid, signal.SIGKILL)
                    os.waitpid(pid, 0)
            except (ChildProcessError, OSError):
                pass
            finally:
                os.close(fd)

run(False)
if not os.getenv('TEST_BASH42'):
    run(True)
print('Readline, status, interrupt, resize, play and hook cleanup passed.')
