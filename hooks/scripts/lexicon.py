#!/usr/bin/env python3
"""Pronunciation dictionary for narrator (standard library only).

Entries, one per line, in any of the pronunciation files:

    # comment
    Clojure = /klˈOʒəɹ/          exact phonemes (misaki/Kokoro notation)
    nginx = engine x             respelling: the words to say instead

Files, later ones override earlier ones:
    1. <plugin>/hooks/pronunciations          defaults shipped with narrator
    2. ~/.claude-code-narrator/pronunciations   yours, for all projects
    3. <cwd>/.claude-code-narrator/pronunciations   this project only

Words match whole and ignore case; longer entries win (ClojureScript before
Clojure). A phoneme entry becomes misaki's override syntax "[word](/phonemes/)".
"""

import os
import re

PLUGIN_FILE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                           'pronunciations')
USER_FILE = os.path.expanduser('~/.claude-code-narrator/pronunciations')
LOCAL_NAME = os.path.join('.claude-code-narrator', 'pronunciations')


def lexicon_files(cwd=None):
    files = [PLUGIN_FILE, USER_FILE]
    if cwd:
        files.append(os.path.join(cwd, LOCAL_NAME))
    return files


def parse(text):
    """Entries from one file: {lowercase word: (word, pronunciation)}."""
    entries = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        word, pron = (part.strip() for part in line.split('=', 1))
        if word and pron:
            entries[word.lower()] = (word, pron)
    return entries


def load(files):
    entries = {}
    for path in files:
        try:
            with open(path, encoding='utf-8') as f:
                entries.update(parse(f.read()))
        except OSError:
            pass
    return entries


def is_phonemes(pron):
    return len(pron) > 2 and pron.startswith('/') and pron.endswith('/')


def compile_entries(entries):
    """One regex over all words, longest first; None if there are none."""
    if not entries:
        return None
    words = sorted(entries, key=len, reverse=True)
    pattern = r'(?<![\w-])(' + '|'.join(re.escape(w) for w in words) + r')(?![\w-])'
    return re.compile(pattern, re.IGNORECASE)


LINK = re.compile(r'\[[^\]]+\]\([^)]*\)')


def apply(text, entries, regex=None):
    regex = regex or compile_entries(entries)
    if regex is None:
        return text

    def replace(m):
        spoken = m.group(1)
        _, pron = entries[spoken.lower()]
        if is_phonemes(pron):
            return f'[{spoken}]({pron})'
        return pron

    # Leave overrides already in the text ("[word](/phonemes/)") alone.
    out, last = [], 0
    for m in LINK.finditer(text):
        out.append(regex.sub(replace, text[last:m.start()]))
        out.append(m.group(0))
        last = m.end()
    out.append(regex.sub(replace, text[last:]))
    return ''.join(out)


class Lexicon:
    """Loads the files for a cwd and reloads them when they change."""

    def __init__(self):
        self._cache = {}

    def _stamp(self, files):
        stamp = []
        for path in files:
            try:
                stamp.append(os.stat(path).st_mtime_ns)
            except OSError:
                stamp.append(None)
        return tuple(stamp)

    def apply(self, text, cwd=None):
        files = lexicon_files(cwd)
        stamp = self._stamp(files)
        cached = self._cache.get(cwd)
        if not cached or cached[0] != stamp:
            entries = load(files)
            cached = (stamp, entries, compile_entries(entries))
            self._cache[cwd] = cached
        _, entries, regex = cached
        return apply(text, entries, regex)
