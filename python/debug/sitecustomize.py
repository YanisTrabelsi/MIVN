"""MIVN Python debugger: tells Neovim when the program waits for standard input.

Put on PYTHONPATH by mivn/debugger.lua only. Before every read on an interactive
stdin (input(), sys.stdin.readline(), read(), iteration) it writes an invisible
terminal sequence, OSC 1337;MivnStdin;<base64 prompt>, that MIVN turns into a
small input window. Any other sitecustomize found on sys.path still runs.
"""
import base64
import builtins
import os
import sys


def _notify(prompt=""):
    try:
        data = base64.b64encode(str(prompt).encode("utf-8", "replace")).decode("ascii")
        out = sys.__stdout__
        if out is None:
            return
        out.write("\x1b]1337;MivnStdin;" + data + "\x07")
        out.flush()
    except Exception:
        pass


class _Stdin:
    """Proxy of the real stdin that announces each read."""

    def __init__(self, raw):
        self._raw = raw

    def __getattr__(self, name):
        return getattr(self._raw, name)

    def readline(self, *args):
        _notify()
        return self._raw.readline(*args)

    def read(self, *args):
        _notify()
        return self._raw.read(*args)

    def readlines(self, *args):
        _notify()
        return self._raw.readlines(*args)

    def __iter__(self):
        return self

    def __next__(self):
        line = self.readline()
        if not line:
            raise StopIteration
        return line


def _install():
    raw = sys.stdin
    try:
        interactive = raw is not None and raw.isatty()
    except Exception:
        interactive = False
    if not interactive:
        return

    assert raw is not None

    def mivn_input(prompt=""):
        if prompt:
            sys.stdout.write(str(prompt))
        sys.stdout.flush()
        _notify(prompt)
        line = raw.readline()
        if not line:
            raise EOFError
        return line.rstrip("\r\n")

    builtins.input = mivn_input
    sys.stdin = _Stdin(raw)


def _chain():
    """Runs the next sitecustomize on sys.path (Homebrew ships one)."""
    import importlib.machinery
    import importlib.util

    here = os.path.dirname(os.path.abspath(__file__))
    path = [entry for entry in sys.path if os.path.abspath(entry or ".") != here]
    spec = importlib.machinery.PathFinder.find_spec("sitecustomize", path)
    if spec is None or spec.loader is None:
        return
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)


try:
    _install()
except Exception:
    pass
try:
    _chain()
except Exception:
    pass
