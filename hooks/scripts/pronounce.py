#!/usr/bin/env python3
"""Show and set narrator pronunciations. Used by /narrator:pronounce.

Usage:
  pronounce.py show <word>                      what Kokoro says now (phonemes), with and without the dictionary
  pronounce.py set <word> <pronunciation> [--local]
                                                save "<word> = <pronunciation>" in your file (or the project's)
  pronounce.py remove <word> [--local]          delete your entry for <word>
  pronounce.py list                             all entries in effect, and where they come from

<pronunciation> is either /phonemes/ (misaki notation, e.g. /klˈOʒəɹ/) or a
respelling (plain words, e.g. "engine x").
"show" needs misaki, so run this with the narrator venv python
(~/.claude-narrator-venv/bin/python3); the other actions need only the standard library.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lexicon  # noqa: E402


def target_file(local):
    if local:
        cwd = os.environ.get('NARRATOR_CWD') or os.getcwd()
        return os.path.join(cwd, lexicon.LOCAL_NAME)
    return lexicon.USER_FILE


def read_lines(path):
    try:
        with open(path, encoding='utf-8') as f:
            return f.read().splitlines()
    except OSError:
        return []


def write_lines(path, lines):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines).rstrip('\n') + '\n')


def entry_word(line):
    line = line.strip()
    if not line or line.startswith('#') or '=' not in line:
        return None
    return line.split('=', 1)[0].strip().lower()


def cmd_set(word, pron, local):
    path = target_file(local)
    lines = [l for l in read_lines(path) if entry_word(l) != word.lower()]
    if not lines:
        lines = ['# Your narrator pronunciations: word = /phonemes/ or word = respelling']
    lines.append(f'{word} = {pron}')
    write_lines(path, lines)
    print(f'Saved "{word} = {pron}" in {path}')
    return 0


def cmd_remove(word, local):
    path = target_file(local)
    lines = read_lines(path)
    kept = [l for l in lines if entry_word(l) != word.lower()]
    if len(kept) == len(lines):
        print(f'No entry for "{word}" in {path}')
        return 1
    write_lines(path, kept)
    print(f'Removed "{word}" from {path}')
    return 0


def cmd_list():
    cwd = os.environ.get('NARRATOR_CWD') or os.getcwd()
    seen = {}
    for path in lexicon.lexicon_files(cwd):
        try:
            with open(path, encoding='utf-8') as f:
                for key, (word, pron) in lexicon.parse(f.read()).items():
                    seen[key] = (word, pron, path)
        except OSError:
            pass
    if not seen:
        print('No pronunciations defined.')
    for word, pron, path in sorted(seen.values(), key=lambda e: e[0].lower()):
        print(f'{word} = {pron}    ({path})')
    return 0


def cmd_show(word):
    try:
        from misaki import en
    except ImportError:
        print('show needs misaki: run with ~/.claude-narrator-venv/bin/python3')
        return 2
    g2p = en.G2P(trf=False, british=False, fallback=None)
    cwd = os.environ.get('NARRATOR_CWD') or os.getcwd()
    raw, _ = g2p(word)
    fixed_text = lexicon.apply(word, lexicon.load(lexicon.lexicon_files(cwd)))
    fixed, _ = g2p(fixed_text)
    print(f'Kokoro by default: {raw}')
    if fixed_text != word:
        print(f'With dictionary:   {fixed}   (entry: {fixed_text})')
    else:
        print('No dictionary entry.')
    return 0


def main():
    args = [a for a in sys.argv[1:] if a != '--local']
    local = '--local' in sys.argv[1:]
    if len(args) == 2 and args[0] == 'show':
        return cmd_show(args[1])
    if len(args) >= 3 and args[0] == 'set':
        return cmd_set(args[1], ' '.join(args[2:]), local)
    if len(args) == 2 and args[0] == 'remove':
        return cmd_remove(args[1], local)
    if args == ['list']:
        return cmd_list()
    print(__doc__.strip())
    return 2


if __name__ == '__main__':
    sys.exit(main())
