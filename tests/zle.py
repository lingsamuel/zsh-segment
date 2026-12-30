"""在隔离的运行目录中验证真实按键、ZLE 状态和后台进程的生命周期。"""

from contextlib import contextmanager, ExitStack
import os
from pathlib import Path
import select
import signal
import socket
import statistics
import struct
import sys
from tempfile import TemporaryDirectory
import unittest

import pexpect

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = Path(os.environ.get("ZSH_SEGMENT_TEST_ROOT", ROOT)).resolve()
BIN = PLUGIN / "bin/zsh-segment"
SUGGEST = Path(os.environ.get("ZSH_AUTOSUGGESTIONS", Path.home() /
               ".oh-my-zsh/custom/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"))

LEFT, RIGHT = "\x1b[1;5D", "\x1b[1;5C"
BACK, DELETE = "\x08", "\x1b[3;5~"
UNDO, YANK = "\x18\x15", "\x19"


def endpoint(runtime):
    return runtime / "zsh-segment/v1.sock"


def worker_pid(runtime):
    with socket.socket(socket.AF_UNIX) as client:
        client.connect(str(endpoint(runtime)))
        peer = client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12)
        return struct.unpack("3i", peer)[0]


def stop_worker(runtime):
    """只关闭本组测试在私有目录中启动的进程。"""
    pid = worker_pid(runtime)
    if not BIN.samefile(f"/proc/{pid}/exe"):
        raise RuntimeError("unexpected test server")
    fd = os.pidfd_open(pid)
    try:
        signal.pidfd_send_signal(fd, signal.SIGTERM)
        if not select.select([fd], [], [], 3)[0]:
            raise TimeoutError("test worker did not exit")
    finally:
        os.close(fd)


@contextmanager
def sandbox():
    with TemporaryDirectory(dir=ROOT / "target") as path:
        runtime = Path(path)
        try:
            yield runtime
        finally:
            if endpoint(runtime).is_socket():
                try:
                    stop_worker(runtime)
                except ConnectionRefusedError:
                    pass  # 本例已显式杀掉服务或关闭了用于模拟故障的套接字。


@contextmanager
def open_editor(runtime, line, *, words="", suggestion="", bench=False):
    """输入输出用 │ 标明光标。每个 shell 有独立的 HOME，同组共享运行目录。"""
    left, _, right = line.partition("│")
    with TemporaryDirectory(dir=runtime) as home:
        env = dict(PATH=os.environ["PATH"], LANG="C.UTF-8", TERM="xterm-256color",
                   HOME=home, XDG_RUNTIME_DIR=str(runtime), TEST_PLUGIN=str(PLUGIN),
                   TEST_LEFT=left, TEST_RIGHT=right,
                   TEST_WORDCHARS=words, TEST_SUGGESTION=suggestion,
                   TEST_SUGGEST_PLUGIN=str(SUGGEST) if suggestion else "",
                   TEST_BENCH="1" if bench else "")
        child = pexpect.spawn("zsh", ["-dfi", "tests/editor.zsh"], cwd=ROOT, env=env,
                              encoding="utf-8", timeout=15 if bench else 4, dimensions=(32, 160))
        child.delaybeforesend = 0
        try:
            child.expect_exact("ZLE-READY> ")
            yield child
        finally:
            child.close()


def send_keys(child, keys):
    child.send("\x18\x09" + keys + "\x18\x12")


def result(child):
    child.expect(pexpect.EOF)
    if child.wait() != 0:
        raise RuntimeError(f"ZLE exited {child.exitstatus}: {child.before[-400:]!r}")
    home = Path(child.env["HOME"])
    if child.env["TEST_BENCH"]:
        return (home / "times").read_text().splitlines()
    left, right, cut, post, _ = (home / "result").read_text().split("\0")
    return left + "│" + right, cut, post


def editor(runtime, line, keys, **kwargs):
    with open_editor(runtime, line, **kwargs) as child:
        send_keys(child, keys)
        return result(child)


class Editing(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.runtime = cls.enterClassContext(sandbox())

    def check(self, line, keys, result, cut="", post="", **kwargs):
        actual = editor(self.runtime, line, keys, **kwargs)
        self.assertEqual(actual, (result, cut, post), (line, keys))

    def test_words_and_interior(self):
        self.check("修复│中文分词问题", RIGHT, "修复中文│分词问题")
        self.check("修复中文分词│问题", LEFT, "修复中文│分词问题")
        self.check("修复中│文分词问题", BACK, "修复│文分词问题", "中")
        self.check("修复中│文分词问题", DELETE, "修复中│分词问题", "文")
        self.check("数据库连│接超时", LEFT, "数据库│连接超时")
        self.check("│数据库连接超时", RIGHT * 2, "数据库连接│超时")
        self.check("│数据库连接超时", LEFT, "│数据库连接超时")
        self.check("数据库连接超时│", DELETE, "数据库连接超时│")

    def test_separators_and_paths(self):
        self.check("│中文，分词", RIGHT, "中文，│分词")
        self.check("│中文，分词", DELETE, "│，分词", "中文")
        self.check("中文│，分词", DELETE, "中文│", "，分词")
        self.check("中文，│分词", BACK, "│分词", "中文，")
        self.check("修复│zsh中文分词问题", RIGHT, "修复zsh│中文分词问题")
        self.check("│src/foo_bar-中文.txt", RIGHT * 2, "src/foo_│bar-中文.txt")
        self.check("│src/foo_bar-中文.txt", RIGHT * 2, "src/foo_bar-│中文.txt", words="_")
        self.check("│a b 中文分词", RIGHT, "a b │中文分词", words=" ")
        self.check("abc│\t中文分词\n测试", DELETE, "abc│分词\n测试", "\t中文")
        self.check("echo 😺𠀀│中文分词", RIGHT, "echo 😺𠀀中文│分词")

    def test_combining_characters(self):
        self.check("中\ufe00文│分词", BACK, "│分词", "中\ufe00文")
        self.check("│中文\U000e0100分词", RIGHT, "中文\U000e0100│分词")
        self.check("│中文\u0301分词", DELETE, "│分词", "中文\u0301")

    def test_kill_ring_and_undo(self):
        self.check("修复中文分词│问题", BACK * 2, "修复│问题", "中文分词")
        self.check("修复│中文分词问题", DELETE * 2, "修复│问题", "中文分词")
        self.check("修复│中文分词问题", DELETE * 2 + YANK, "修复中文分词│问题", "中文分词")
        self.check("修复中文分词│问题", BACK + UNDO, "修复中文分词│问题", "分词")
        self.check("│中文分词", DELETE + DELETE, "│", "中文分词")
        self.check("│中文分词", "\x1b2" + RIGHT, "中文分词│")
        self.check("中文分词│", "\x1b2" + BACK, "│", "中文分词")

    def test_unmodified_keys(self):
        self.check("中文分词│", "\x7f", "中文分│")
        self.check("│中文分词", "\x1b[3~", "│文分词")
        self.check("中文分词│", "\x17", "│", "中文分词")
        self.check("│中文分词", "\x1bf", "中文分词│")

    @unittest.skipUnless(SUGGEST.is_file(), "zsh-autosuggestions is not installed")
    def test_autosuggestions(self):
        self.check("echo 修复│", RIGHT, "echo 修复中文│", post="分词问题", suggestion="中文分词问题")
        self.check("echo 修复│", RIGHT * 2, "echo 修复中文分词│", post="问题", suggestion="中文分词问题")
        self.check("echo 修复│", DELETE, "echo 修复│", post="中文分词问题", suggestion="中文分词问题")

    def test_multiread(self):
        prefix = "中文分词，" * 600
        self.check(prefix + "修复中文分词│", LEFT, prefix + "修复中文│分词")


class Service(unittest.TestCase):
    def test_native_without_startup(self):
        with sandbox() as runtime:
            for keys, expected in [(RIGHT, "src/foo_│bar.txt"), (LEFT, "│src/foo_bar.txt"),
                                   (DELETE, "src/│_bar.txt"), (BACK, "│foo_bar.txt")]:
                result, _, _ = editor(runtime, "src/│foo_bar.txt", keys)
                self.assertEqual(result, expected)
            self.assertFalse(endpoint(runtime).exists())

    def test_concurrent_start_and_restart(self):
        with sandbox() as runtime, ExitStack() as stack:
            shells = [stack.enter_context(open_editor(runtime, "│中文分词")) for _ in range(3)]
            for shell in shells:
                send_keys(shell, RIGHT)
            for shell in shells:
                self.assertEqual(result(shell)[0], "中文│分词")
            self.assertEqual(endpoint(runtime).parent.stat().st_mode & 0o077, 0)
            pid = worker_pid(runtime)
            self.assertEqual(editor(runtime, "中文分词│", BACK)[0], "中文│")
            self.assertEqual(worker_pid(runtime), pid)
            stop_worker(runtime)
            self.assertEqual(editor(runtime, "│中文分词", DELETE)[0], "│分词")
            self.assertNotEqual(worker_pid(runtime), pid)

    def test_cache_and_mask(self):
        with sandbox() as runtime, socket.socket(socket.AF_UNIX) as server:
            endpoint(runtime).parent.mkdir(mode=0o700)
            server.bind(str(endpoint(runtime)))
            server.listen()
            server.settimeout(3)
            with open_editor(runtime, "foo │中文分词") as child:
                send_keys(child, RIGHT + LEFT + "x" + RIGHT)
                for expected, reply in [("...\0中文分词", b"8:0 4 6 :3 6 8 \n"),
                                        ("...\0.中文分词", b"9:0 4 5 7 :3 5 7 9 \n")]:
                    with server.accept()[0] as conn:
                        with conn.makefile("rb") as stream:
                            self.assertEqual(stream.readline(), expected.encode() + b"\n")
                        conn.sendall(reply)
                self.assertEqual(result(child)[0], "foo x中文│分词")

    def test_unresponsive_server(self):
        with sandbox() as runtime, socket.socket(socket.AF_UNIX) as server:
            endpoint(runtime).parent.mkdir(mode=0o700)
            server.bind(str(endpoint(runtime)))
            server.listen()
            self.assertEqual(editor(runtime, "│中文分词", RIGHT)[0], "中文分词│")
            self.assertEqual(editor(runtime, "│中文分词", DELETE)[:2], ("│中文分词", ""))
            self.assertEqual(editor(runtime, "中文分词│", BACK)[:2], ("中文分词│", ""))
            self.assertEqual(editor(runtime, "│foo 中文分词", DELETE)[:2], ("│ 中文分词", "foo"))


def benchmark():
    with sandbox() as runtime, open_editor(runtime, "", bench=True) as child:
        child.send("\x18\x02")
        rows = result(child)
    if len(rows) != 8:
        raise RuntimeError("benchmark did not reach the expected cursor positions")
    for i, row in enumerate(rows):
        size, kind, *samples = row.split()
        first, *times = map(float, samples)
        if not i:
            print(f"First use including service startup: {first / 1000:.2f} ms")
        print(f"{size:>4} {kind:4}   median {statistics.median(times):8.1f} µs   "
              f"p95 {sorted(times)[int(len(times)*0.95)-1]:8.1f} µs")


if __name__ == "__main__":
    if sys.argv[1:] == ["--bench"]:
        benchmark()
    else:
        unittest.main(verbosity=2)
