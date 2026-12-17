#!/usr/bin/env python3
"""Reads a text or Markdown file, or the clipboard, aloud.
Used by /narrator:file, /narrator:clip, /narrator:pause and /narrator:continue.

Usage: read-file.py <path> [--print]
       read-file.py --clipboard [--print]
       read-file.py --pause      pause the current reading (keeps the place)
       read-file.py --resume     continue the last reading where it stopped
  --print  print the paragraphs that would be spoken, one per line, and exit (for tests)

The whole content is read: the user asked for it explicitly, so max_chars
(which limits automatic summaries) does not apply. --all is accepted and ignored.

Markdown (.md, .markdown, .mdx) is cleaned for speech: front matter, code
blocks, HTML and formatting marks are dropped; headings, list items and table
rows become their own phrases. Each paragraph is sent as its own utterance by
a background feeder, so speech starts at once and the command returns at once.

The feeder waits while the speech queue is full, and stops when the daemon
records a hush (hushed-at), when the daemon is stopped or replaced, or when a
newer read starts. Any hush (typing, /narrator:pause) keeps the place:
paragraphs carry an id ("<read>:<n>") that the daemon echoes in "playing",
so --resume restarts at the interrupted paragraph. Only a status line is
printed, never the file contents.
Speaks even when narrator is disabled (on-demand, like /narrator:speak).
"""

import json
import os
import re
import signal
import subprocess
import sys
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
NARRATOR_DIR = os.path.expanduser('~/.claude-code-narrator')
READER_PID = os.path.join(NARRATOR_DIR, 'reader.pid')
DAEMON_PID = os.path.join(NARRATOR_DIR, 'daemon.pid')
HUSHED_AT = os.path.join(NARRATOR_DIR, 'hushed-at')
READING = os.path.join(NARRATOR_DIR, 'reading.json')
PLAYING = os.path.join(NARRATOR_DIR, 'playing')
MARKDOWN_SUFFIXES = ('.md', '.markdown', '.mdx')


# ── text preparation ──

TERMINAL = ('.', '!', '?', ':', ';', ',')


def phrase(text):
    """A heading, list item or table row: end it with a period so speech pauses."""
    text = text.strip()
    if text and not text.endswith(TERMINAL):
        text += '.'
    return text


def inline(text):
    text = re.sub(r'<!--.*?-->', '', text)
    text = re.sub(r'!\[([^\]]*)\]\([^)]*\)', r'\1', text)      # images → alt text
    text = re.sub(r'\[([^\]]+)\]\([^)]*\)', r'\1', text)       # links → link text
    text = re.sub(r'\[([^\]]+)\]\[[^\]]*\]', r'\1', text)      # reference links
    text = re.sub(r'<[^>]+>', '', text)                         # HTML tags
    text = re.sub(r'`([^`]*)`', r'\1', text)
    text = re.sub(r'(\*\*|__)(.+?)\1', r'\2', text)
    text = re.sub(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])', r'\1', text)
    text = re.sub(r'(?<!\w)_(?!\s)(.+?)(?<!\s)_(?!\w)', r'\1', text)
    text = re.sub(r'~~(.+?)~~', r'\1', text)
    return text


def markdown_paragraphs(source):
    lines = source.splitlines()
    # Front matter
    if lines and lines[0].strip() == '---':
        for i in range(1, len(lines)):
            if lines[i].strip() in ('---', '...'):
                lines = lines[i + 1:]
                break

    paragraphs, current = [], []
    in_fence = None
    in_comment = False

    def flush():
        if current:
            text = ' '.join(s for s in current if s)
            text = re.sub(r'\s+', ' ', text).strip()
            if text:
                paragraphs.append(text)
            current.clear()

    for raw in lines:
        stripped = re.sub(r'^(>\s?)+', '', raw.strip()).strip()   # blockquote markers

        fence = re.match(r'^(```+|~~~+)', stripped)
        if in_fence:
            if fence and stripped.startswith(in_fence):
                in_fence = None
            continue
        if fence:
            flush()
            in_fence = fence.group(1)
            continue

        if in_comment:
            if '-->' in stripped:
                in_comment = False
            continue
        if stripped.startswith('<!--') and '-->' not in stripped:
            in_comment = True
            continue

        if not stripped or re.match(r'^(-{3,}|\*{3,}|_{3,})$', stripped):
            flush()
            continue

        heading = re.match(r'^#{1,6}\s+(.*?)\s*#*$', stripped)
        if heading:
            flush()
            title = inline(heading.group(1)).strip()
            if title:
                paragraphs.append(phrase(title))
            continue

        if stripped.startswith('|'):
            if re.match(r'^\|?[\s:|-]+\|?$', stripped):       # table separator row
                continue
            row_text = stripped.strip('|').replace('\\|', '\0')     # keep escaped pipes
            cells = [inline(c.replace('\0', '|')).strip() for c in row_text.split('|')]
            row = ', '.join(c for c in cells if c)
            if row:
                current.append(phrase(row))
            continue

        item = re.match(r'^([-*+]|\d+[.)])\s+(\[[ xX]\]\s+)?(.*)$', stripped)
        if item:
            text = inline(item.group(3))
            if text.strip():
                current.append(phrase(text))
            continue

        current.append(inline(stripped))

    flush()
    return paragraphs


def text_paragraphs(source):
    paragraphs = []
    for block in re.split(r'\n\s*\n', source):
        text = re.sub(r'\s+', ' ', block).strip()
        if text:
            paragraphs.append(text)
    return paragraphs


SPLIT_AT = 600


def split_long(paragraphs, limit=SPLIT_AT):
    """Split paragraphs longer than limit at sentence ends, so speech starts
    quickly and pause/continue lands close to where it stopped."""
    out = []
    for p in paragraphs:
        if len(p) <= limit:
            out.append(p)
            continue
        chunk = ''
        for sentence in re.split(r'(?<=[.!?])\s+', p):
            if chunk and len(chunk) + 1 + len(sentence) > limit:
                out.append(chunk)
                chunk = sentence
            else:
                chunk = f'{chunk} {sentence}' if chunk else sentence
        if chunk:
            out.append(chunk)
    return out


# ── feeding ──

def read_float(path):
    try:
        with open(path) as f:
            return float(f.read().strip() or 0)
    except (OSError, ValueError):
        return 0.0


def read_pid(path):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def alive(pid):
    if not pid:
        return False
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def stop_previous_reader():
    pid = read_pid(READER_PID)
    if pid and pid != os.getpid() and alive(pid):
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass


def feed(read_id, paragraphs, first, started):
    """Runs in the background: one utterance per paragraph, from index first."""
    with open(READER_PID, 'w') as f:
        f.write(str(os.getpid()))
    daemon = None
    try:
        for i in range(first, len(paragraphs)):
            if read_float(HUSHED_AT) > started:
                break                       # paused: typing, /narrator:pause
            current = read_pid(DAEMON_PID)
            if daemon is not None and current != daemon:
                break                       # daemon stopped (/narrator:hush) or replaced
            if read_pid(READER_PID) != os.getpid():
                break                       # a newer read took over
            env = dict(os.environ, NARRATOR_WRITE_TIMEOUT='600',
                       NARRATOR_UTTERANCE_ID=f'{read_id}:{i}')
            subprocess.run(['bash', os.path.join(SCRIPT_DIR, 'speak.sh'), '--force'],
                           input=paragraphs[i], text=True, env=env,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if daemon is None:
                daemon = read_pid(DAEMON_PID)
    finally:
        if read_pid(READER_PID) == os.getpid():
            try:
                os.unlink(READER_PID)
            except OSError:
                pass


def start_feeder(read_id, paragraphs, first):
    os.makedirs(NARRATOR_DIR, exist_ok=True)
    stop_previous_reader()
    started = time.time()
    if os.fork() == 0:
        # Background feeder: detach from the terminal and the hook/tool call.
        os.setsid()
        devnull = os.open(os.devnull, os.O_RDWR)
        for fd in (0, 1, 2):
            os.dup2(devnull, fd)
        try:
            feed(read_id, paragraphs, first, started)
        finally:
            os._exit(0)


def load_reading():
    try:
        with open(READING) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def position(reading):
    """Index of the next paragraph to speak, from what the daemon last reported."""
    try:
        with open(PLAYING) as f:
            utterance, status = f.read().split()
        read_id, index = utterance.rsplit(':', 1)
        index = int(index)
    except (OSError, ValueError):
        return reading.get('first', 0)
    if read_id != reading['id']:
        return reading.get('first', 0)
    return index + 1 if status == 'done' else index


def minutes(chars):
    return max(1, round(chars / 900))


def pause():
    reading = load_reading()
    if not reading:
        print('Nothing is being read.')
        return 0
    pid = read_pid(DAEMON_PID)
    if alive(read_pid(READER_PID)) or alive(pid):
        if alive(pid):
            os.kill(pid, signal.SIGUSR1)    # daemon stops audio and writes hushed-at
        time.sleep(0.3)
    total = len(reading['paragraphs'])
    n = position(reading)
    if n >= total:
        print(f"Finished {reading['name']}; nothing to pause.")
    else:
        print(f"Paused {reading['name']} at paragraph {n + 1} of {total}. /narrator:continue to resume.")
    return 0


def resume():
    reading = load_reading()
    if not reading:
        print('Nothing to continue; start with /narrator:file <path>.')
        return 0
    if alive(read_pid(READER_PID)):
        print(f"Already reading {reading['name']}.")
        return 0
    paragraphs = reading['paragraphs']
    first = position(reading)
    if first >= len(paragraphs):
        print(f"Finished {reading['name']}; nothing left to continue.")
        return 0
    left = sum(len(p) for p in paragraphs[first:])
    start_feeder(reading['id'], paragraphs, first)
    print(f"Continuing {reading['name']} at paragraph {first + 1} of {len(paragraphs)}, "
          f"about {minutes(left)} min left.")
    return 0


def read_clipboard():
    """Clipboard text, or None if no clipboard tool is available."""
    for cmd in (['pbpaste'], ['wl-paste', '--no-newline'],
                ['xclip', '-selection', 'clipboard', '-o'], ['xsel', '--clipboard', '--output']):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, errors='replace').stdout
        except FileNotFoundError:
            continue
    return None


def main():
    args = sys.argv[1:]
    if args == ['--pause']:
        return pause()
    if args == ['--resume']:
        return resume()
    print_only = '--print' in args
    from_clipboard = '--clipboard' in args
    paths = [a for a in args if a not in ('--all', '--print', '--clipboard')]

    if from_clipboard:
        if paths:
            print('Usage: /narrator:clip')
            return 2
        source = read_clipboard()
        if source is None:
            print('No clipboard tool found (pbpaste, wl-paste, xclip or xsel).')
            return 2
        name, path = 'clipboard', None
        paragraphs = split_long(text_paragraphs(source))
        if not paragraphs:
            print('Clipboard is empty or not text; nothing to read.')
            return 0
    else:
        if len(paths) != 1:
            print('Usage: /narrator:file <path>')
            return 2
        path = os.path.expanduser(paths[0])
        if not os.path.isabs(path):
            path = os.path.join(os.environ.get('NARRATOR_CWD') or os.getcwd(), path)
        name = os.path.basename(path)
        if not os.path.isfile(path):
            print(f'No such file: {paths[0]}')
            return 1
        with open(path, 'rb') as f:
            data = f.read()
        if b'\0' in data[:8192]:
            print(f'{name} is not a text file; nothing to read.')
            return 1
        source = data.decode('utf-8', errors='replace')
        if path.lower().endswith(MARKDOWN_SUFFIXES):
            paragraphs = markdown_paragraphs(source)
        else:
            paragraphs = text_paragraphs(source)
        paragraphs = split_long(paragraphs)
        if not paragraphs:
            print(f'{name} has no readable text.')
            return 0

    if print_only:
        for p in paragraphs:
            print(p)
        return 0

    total = sum(len(p) for p in paragraphs)
    read_id = format(int(time.time() * 1000), 'x')
    os.makedirs(NARRATOR_DIR, exist_ok=True)
    with open(READING, 'w') as f:
        json.dump({'id': read_id, 'name': name, 'path': path, 'first': 0, 'paragraphs': paragraphs}, f)
    start_feeder(read_id, paragraphs, 0)

    print(f'Reading {name}: {total} characters, {len(paragraphs)} paragraphs, about {minutes(total)} min. '
          f'Type anything or /narrator:pause to pause, /narrator:continue to resume.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
