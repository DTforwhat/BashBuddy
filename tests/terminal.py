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
                              PS1='TEST> ', HISTFILE='/dev/null')
            for name in ['NO_COLOR', 'PROMPT_COMMAND', 'BASHBUDDY_MODE', 'BASHBUDDY_FILE']:
                os.environ.pop(name, None)
            os.execlp('bash', 'bash', '--noprofile', '--norc', '-i')

        def send(data):
            os.write(fd, data.encode())

        def until(target=b'TEST> '):
            buf = b''
            deadline = time.monotonic() + 5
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
            # SIGWINCH may redisplay the old Readline prompt. Synchronize with
            # a marker absent from echoed input before reading the next command.
            send(r"printf '\136SYNC\136\n'" + '\n')
            until_marker = b'^SYNC^'
            data = until(until_marker)
            if b'TEST> ' not in data.split(until_marker, 1)[1]:
                until()

        try:
            size(78)
            until()
            hook = 'PROMPT_COMMAND=(true)' if array else "PROMPT_COMMAND='true'"
            command(hook)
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
            assert b'Bond +3' in command('mochi pet')
            resize(24)
            assert '▟'.encode() not in command('true')
            resize(78)
            out = command('mochi side')
            assert b'\x1b[59G' in out, repr(out)
            send('mochi play\n')
            until(b'[Q]uit')
            send('q')
            until()
            out = command('mochi off')
            assert '▟'.encode() not in out and b'\x1b[59G' not in out, repr(out)
            out = command('declare -p PROMPT_COMMAND')
            assert b'true' in out and b'__bb_prompt' not in out, repr(out)
        finally:
            os.close(fd)
            try:
                os.kill(pid, signal.SIGHUP)
            except ProcessLookupError:
                pass
            os.waitpid(pid, 0)

run(False)
run(True)
print('Readline, status, interrupt, resize, play and hook cleanup passed.')
