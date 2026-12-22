"""Optional local PTY timings. This is not a CI speed threshold."""
import fcntl
import os
from pathlib import Path
import pty
import select
import shutil
import signal
import statistics
import struct
import tempfile
import termios
import time

BASH = shutil.which('bash')
SCRIPT = Path(__file__).resolve().parents[1] / 'mochi.sh'
PLAIN = b'BENCH> '
DOCK = '╰─'.encode() + b'\x1b[0m '


def measure(layout):
    with tempfile.TemporaryDirectory() as home:
        save = Path(home) / 'save'
        save.write_text(f'{int(time.time()) - 45} 60 80 0 0 0 idle\n')
        pid, fd = pty.fork()
        if pid == 0:
            fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack('HHHH', 24, 80, 0, 0))
            os.chdir(home)
            os.execve(BASH, ['bash', '--noprofile', '--norc', '-i'], dict(
                HOME=home, PATH='/usr/bin:/bin', USER='tester', PS1=PLAIN.decode(),
                HISTFILE='/dev/null', INPUTRC='/dev/null', TERM='xterm-256color',
                LC_ALL='en_US.UTF-8', BASHBUDDY_FILE=str(save),
                BASHBUDDY_DOCK=layout, BUDDY_SCRIPT=str(SCRIPT)))

        def step(line, marker):
            data = bytearray()
            start = time.perf_counter_ns()
            if line:
                os.write(fd, line + b'\r')
            while not data.endswith(marker):
                if not select.select([fd], [], [], 5)[0]:
                    raise TimeoutError(data[-160:])
                chunk = os.read(fd, 16384)
                if not chunk:
                    raise EOFError(data[-160:])
                data.extend(chunk)
            return (time.perf_counter_ns() - start) / 1e6, len(data)

        try:
            step(b'', PLAIN)
            step(b"bind 'set enable-bracketed-paste off'", PLAIN)
            marker = PLAIN if layout == 'plain' else DOCK
            if layout != 'plain':
                step(b'source "$BUDDY_SCRIPT"', marker)
            for _ in range(10):
                step(b':', marker)
            return [step(b':', marker) for _ in range(200)]
        finally:
            os.close(fd)
            try:
                os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            os.waitpid(pid, 0)


if __name__ == '__main__':
    print(f'{BASH} | 80x24 | 1000 warm command-to-prompt round trips per layout')
    for layout in ('plain', 'auto', 'right'):
        samples = [sample for _ in range(5) for sample in measure(layout)]
        times, sizes = zip(*samples)
        median = statistics.median(times)
        p95 = statistics.quantiles(times, n=100)[94]
        print(f'{layout:5}  median {median:.3f} ms  p95 {p95:.3f} ms  '
              f'{statistics.mean(sizes):.0f} bytes/round trip')
