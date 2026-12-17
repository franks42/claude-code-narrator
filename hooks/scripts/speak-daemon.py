#!/usr/bin/env python3
"""Speech queue daemon. Keeps the Kokoro TTS pipeline loaded in memory and reads
utterances from a FIFO, speaking them sequentially with no overlap.

Usage: speak-daemon.py <fifo_path>
"""

import sys
import os
import signal
import time
import json

NARRATOR_DIR = os.path.expanduser('~/.claude-code-narrator')
STATE_FILE = os.path.join(NARRATOR_DIR, 'config')
PID_FILE = os.path.join(NARRATOR_DIR, 'daemon.pid')
HUSHED_AT = os.path.join(NARRATOR_DIR, 'hushed-at')
PLAYING = os.path.join(NARRATOR_DIR, 'playing')


def read_state(key, default):
    """Read a value from the state file, with a default."""
    try:
        with open(STATE_FILE, 'r') as f:
            for line in f:
                line = line.strip()
                if line.startswith(key + '='):
                    return line.split('=', 1)[1]
    except FileNotFoundError:
        pass
    return default


def report_playing(utterance_id, status):
    """Record '<id> started|done' for utterances that carry an id (file reader)."""
    if not utterance_id:
        return
    try:
        with open(PLAYING, 'w') as f:
            f.write(f"{utterance_id} {status}\n")
    except OSError:
        pass


def refresh_audio_devices(sd):
    """Re-scan audio devices so playback follows the current default output.

    PortAudio reads the device list once, at initialization, so a long-running
    daemon would keep playing to the output that was the default when it
    started (e.g. speakers after AirPods connect). Re-initializing costs a few
    milliseconds; call it only while no stream is playing.
    """
    try:
        sd._terminate()
        sd._initialize()
    except Exception as e:
        print(f"Audio device refresh failed: {e}", file=sys.stderr)


def main():
    if len(sys.argv) < 2:
        print("Usage: speak-daemon.py <fifo_path>", file=sys.stderr)
        sys.exit(1)

    fifo_path = sys.argv[1]

    import kokoro
    import sounddevice as sd
    import numpy as np

    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import lexicon
    pronunciations = lexicon.Lexicon()

    # Load pipeline once — this is the expensive step (~9s).
    pipeline = kokoro.KPipeline(lang_code='a', repo_id='hexgrad/Kokoro-82M')

    # Open FIFO read-write to prevent EOF when no writers.
    fd = os.open(fifo_path, os.O_RDWR)

    # Write PID file AFTER pipeline is loaded and FIFO is open — this signals
    # to speak.sh that we're ready to accept text.
    with open(PID_FILE, 'w') as f:
        f.write(str(os.getpid()))

    # Timestamp of last SIGUSR1 (hush). Lines received before this are skipped.
    hush_time = 0.0       # monotonic, for lines without a timestamp
    hush_wall = 0.0       # wall clock, compared with each line's "ts"

    def shutdown(signum, frame):
        sd.stop()
        try:
            os.unlink(PID_FILE)
        except OSError:
            pass
        sys.exit(0)

    def hush(signum, frame):
        nonlocal hush_time, hush_wall
        hush_time = time.monotonic()
        hush_wall = time.time()
        sd.stop()
        # Tell a running file reader (read-file.py) to stop feeding.
        try:
            with open(HUSHED_AT, 'w') as f:
                f.write(str(time.time()))
        except OSError:
            pass

    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)
    signal.signal(signal.SIGUSR1, hush)

    buf = b''
    while True:
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        if not data:
            continue

        buf += data
        while b'\n' in buf:
            line_bytes, buf = buf.split(b'\n', 1)
            line = line_bytes.decode('utf-8', errors='replace').strip()

            if line == '__QUIT__':
                try:
                    os.unlink(PID_FILE)
                except OSError:
                    pass
                return

            if not line:
                continue

            # Drop lines queued before the last hush. speak.sh stamps each line
            # with its enqueue time ("ts"), so speech queued right after a hush
            # (e.g. by a command the user just typed) still plays. Lines without
            # "ts" fall back to the old rule: skip anything dequeued within 5 s
            # of a hush.
            enqueued = None
            if line.startswith('{'):
                try:
                    enqueued = float(json.loads(line).get('ts'))
                except (ValueError, TypeError, AttributeError):
                    enqueued = None
            if enqueued is not None:
                if enqueued < hush_wall:
                    continue
            elif time.monotonic() - hush_time < 5.0:
                continue
            dequeued_hush = hush_wall

            try:
                # Parse JSON lines for per-utterance voice/speed.
                # Plain text lines (backward compat) fall back to global state.
                utterance_text = line
                utterance_voice = None
                utterance_speed = None
                utterance_id = None
                utterance_cwd = None
                if line.startswith('{'):
                    try:
                        msg = json.loads(line)
                        utterance_text = msg.get('text', line)
                        utterance_voice = msg.get('voice')
                        utterance_speed = msg.get('speed')
                        utterance_id = msg.get('id')
                        utterance_cwd = msg.get('cwd')
                    except json.JSONDecodeError:
                        pass  # treat as plain text

                if not utterance_text.strip():
                    continue

                voice = utterance_voice or os.environ.get('CLAUDE_VOICE') or read_state('voice', 'af_heart')
                speed = float(utterance_speed if utterance_speed is not None else (os.environ.get('CLAUDE_VOICE_SPEED') or read_state('speed', '1.1')))

                # Pronunciation dictionary: "[word](/phonemes/)" or respellings.
                try:
                    utterance_text = pronunciations.apply(utterance_text, utterance_cwd)
                except Exception as e:
                    print(f"Pronunciation error: {e}", file=sys.stderr)

                audio_chunks = []
                for gs, ps, audio in pipeline(utterance_text, voice=voice, speed=speed):
                    if audio is not None:
                        audio_chunks.append(audio)

                # Check again after synthesis — hush may have arrived mid-TTS.
                if hush_wall != dequeued_hush:
                    continue

                if audio_chunks:
                    full_audio = np.concatenate(audio_chunks)
                    # Follow the current default output (it may have changed since the last utterance).
                    refresh_audio_devices(sd)
                    report_playing(utterance_id, 'started')
                    hush_before = hush_time
                    sd.play(full_audio, samplerate=24000)
                    sd.wait()
                    if hush_time == hush_before:
                        report_playing(utterance_id, 'done')
            except Exception as e:
                print(f"Speech error: {e}", file=sys.stderr)

    # Clean up PID file on normal exit.
    try:
        os.unlink(PID_FILE)
    except OSError:
        pass


if __name__ == '__main__':
    main()
