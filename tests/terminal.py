"""Exercise real interactive Bash + Readline without relying on a login profile."""
import fcntl
import os
import pty
import select
import signal
import struct
import tempfile
import termios
import time

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

def run(array):
    with tempfile.TemporaryDirectory() as home:
        pid, fd = pty.fork()
        if pid == 0:
            os.environ.update(HOME=home, TERM='xterm-256color', LC_ALL='C.UTF-8',
                              PS1='BOOT> ', HISTFILE='/dev/null')
            for name in ['NO_COLOR', 'PROMPT_COMMAND', 'BASHBUDDY_MODE', 'BASHBUDDY_FILE']:
                os.environ.pop(name, None)
            if os.getenv('TEST_BASH42'):
                os.execvp('docker', ['docker', 'run', '--rm', '-it', '--network=none',
                    '-v', os.getcwd()+':/work:ro', '-w', '/work', '-e', 'HOME=/tmp',
                    '-e', 'PS1', '-e', 'TERM', '-e', 'LC_ALL', '-e', 'HISTFILE',
                    'bash:4.2', 'timeout', '-s', 'KILL', '35', 'bash', '--noprofile', '--norc', '-i'])
            os.execlp('bash', 'bash', '--noprofile', '--norc', '-i')

        def send(data):
            os.write(fd, data.encode())

        def until(target=b'TEST> '):
            buf = b''
            deadline = time.monotonic() + 12
            while time.monotonic() < deadline:
                if select.select([fd], [], [], 0.2)[0]:
                    buf += os.read(fd, 65536)
                    if target in buf:
                        return buf
            raise AssertionError((target, buf[-1600:]))

        def command(line):
            send(line+'\n')
            return until()

        def size(cols):
            fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 28, cols, 0, 0))

        def resize(cols):
            size(cols)
            if os.getenv('TEST_BASH42'):
                time.sleep(0.3)  # Docker relays the size to the inner PTY.
            # SIGWINCH may redisplay the old Readline prompt. Synchronize with
            # a marker absent from echoed input before reading the next command.
            send(r"printf '\136SYNC\136\n'" + '\n')
            until_marker = b'^SYNC^'
            data = until(until_marker)
            if b'TEST> ' not in data.split(until_marker, 1)[1]:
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
            out = command('source ./mochi.sh')
            assert out.count('▟'.encode()) == 1, repr(out)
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
            assert out.count(b'\x1b[49G') == 6, repr(out)
            assert b'\x1b[5;38;5;230;49m' in out
            out = command('printf "NO_NEWLINE"')
            assert b'NO_NEWLINE\r' in out and out.count(b'\x1b[49G') == 6, repr(out)
            assert b'\x1b[5;38;5;' not in command('bashbuddy sleep')
            command('bashbuddy wake')
            resize(38)
            out = command('true')
            assert b'\x1b[49G' not in out and '▟'.encode() in out, repr(out)
            resize(78)
            out = command('bashbuddy sill')
            assert out.count(b'\x1b[49G') == 6, repr(out)
            out = command('BASHBUDDY_TAIL=off')
            assert b'\x1b[5;38;5;' not in out
            out = command('bashbuddy dock')
            assert b'\x1b[999B\x1b[6A\r' in out, repr(out)
            assert out.count(b'\x1b[47G') == 5, repr(out)
            assert '╭'.encode() in out and '──╮'.encode() in out
            assert '╯'.encode() in out and '╰─'.encode() in out
            out = command('printf "END_OF_OUTPUT"')
            assert b'END_OF_OUTPUT\r' in out
            send('printf "dock=%s" ' + 'x'*125 + 'a\x7fb\n')
            assert b'dock=' + b'x'*125 + b'b' in until()
            send('\x1b[A\n')
            assert b'dock=' + b'x'*125 + b'b' in until()
            resize(38)
            assert b'\x1b[999B' not in command('true')
            resize(78)
            assert b'\x1b[999B' in command('true')
            send('bashbuddy play\n')
            assert until(b'[Q]uit').count(b'\x1b[7G') >= 6
            send('q')
            until()
            out = command('bashbuddy off')
            assert b'\x1b[999B' not in out and b'\x1b[47G' not in out
            assert '▟'.encode() not in out and b'\x1b[65G' not in out and b'\x1b[49G' not in out, repr(out)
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
