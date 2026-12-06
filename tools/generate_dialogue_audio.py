"""Generate REMNANT dialogue typing audio with Ticktone.

Offline tool: reads tools/dialogue_lines.json, renders one horror typing clip
per fixed line, computes the per-character timeline Ticktone used, and writes
Scripts/dialogue_data.gd. Never runs inside the game.

Each JSON entry is either "text" or {"text": ..., "speed_factor": 1.0}; the
factor defaults to 1.0 and scales that line's timing speed.

Usage (from the project root, with Ticktone installed):
    python tools/generate_dialogue_audio.py
"""

from __future__ import annotations

import hashlib
import json
import shutil
import subprocess
import sys
import wave
from dataclasses import replace
from pathlib import Path

import numpy as np

from ticktone import AudioConfig, CharacterMapper, Ticktone
from ticktone.core.timing import apply_timing
from ticktone.profiles import DEFAULT_PROFILES, validate_profiles
from ticktone.themes import RetroHorror

# --- tuning ---------------------------------------------------------------
INTENSITY = "moderate"
SPEED = 1.0  # generate() pacing; real speed comes from TIMING_SPEED below

# The old typewriter used CHAR_DELAY = 0.05 s in intro_controller.gd,
# ending_mary.gd and player_controller.gd, i.e. 20 characters per second.
TARGET_CHARS_PER_SECOND = 20.0
# Calibrated: at TimingConfig.speed 1.0 the fixed lines average 4.15 chars/s,
# so 4.8 lands on ~20 chars/s (the old rate). TimingConfig.speed scales both
# event durations and gaps, unlike generate(speed=...), which caps at 2.0.
TIMING_SPEED = 4.8
MIN_CLIP_SECONDS = 0.6

TARGET_RMS = 0.05          # quiet, close to the old -12 dB tick
PEAK_LIMIT = 0.708        # -3 dBFS
GENERIC_DURATIONS = (1.0, 2.0, 3.0, 4.0)

ROOT = Path(__file__).resolve().parent.parent
LINES_JSON = ROOT / "tools" / "dialogue_lines.json"
OUTPUT_DIR = ROOT / "Sounds" / "Dialogue"
DATA_SCRIPT = ROOT / "Scripts" / "dialogue_data.gd"

# --- helpers --------------------------------------------------------------


def line_seed(line_id: str) -> int:
    """Deterministic per-line noise seed so every line sounds repeatable."""
    digest = hashlib.sha1(line_id.encode("utf-8")).hexdigest()
    return int(digest[:8], 16) % (2**31)


def gd_literal(text: str) -> str:
    """Return a GDScript string literal (JSON escaping is compatible)."""
    return json.dumps(text, ensure_ascii=False)


def normalize(samples: np.ndarray) -> np.ndarray:
    """Match every clip to the same RMS with a hard peak ceiling."""
    audio = np.asarray(samples, dtype=np.float64)
    rms = float(np.sqrt(np.mean(audio**2))) if audio.size else 0.0
    gain = (TARGET_RMS / rms) if rms > 1e-9 else 1.0
    audio = audio * gain
    peak = float(np.max(np.abs(audio))) if audio.size else 0.0
    if peak > PEAK_LIMIT:
        audio *= PEAK_LIMIT / peak
    return audio


def write_wav(path: Path, samples: np.ndarray, sample_rate: int) -> None:
    """Write 16-bit mono PCM."""
    pcm = np.rint(np.clip(samples, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(sample_rate)
        handle.writeframes(pcm.tobytes())


def convert_ogg(wav_path: Path, ogg_path: Path) -> bool:
    """Convert WAV to OGG Vorbis q6 when ffmpeg is available."""
    if shutil.which("ffmpeg") is None:
        return False
    result = subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav_path),
         "-c:a", "libvorbis", "-q:a", "6", str(ogg_path)],
        check=False,
    )
    return result.returncode == 0 and ogg_path.exists()


def mirror_timeline(text: str, timing) -> tuple[list[float], float]:
    """Rebuild the exact per-character timeline Ticktone's engine uses."""
    theme = RetroHorror(intensity=INTENSITY)
    config = theme.config()
    profiles = dict(DEFAULT_PROFILES)
    profiles.update(config.profiles)
    profiles = validate_profiles(profiles)

    mapper = CharacterMapper()
    mapper.validate_profile_names(profiles)
    events = mapper.map(text)
    timed, total = apply_timing(
        events,
        profiles,
        timing,
        config.rhythm,
        speed=SPEED,
        space_profile=mapper.profile.space_profile,
        punctuation_profile=mapper.profile.punctuation_profile,
    )
    starts = [0.0] * len(text)
    for timed_event in timed:
        index = timed_event.event.index
        if 0 <= index < len(starts):
            starts[index] = timed_event.start
    return starts, total


def uniform_times(length: int, duration: float) -> list[float]:
    """Even character spacing used when exact timing cannot be trusted."""
    if length <= 0:
        return []
    step = duration / length
    return [i * step for i in range(length)]


# Per-line TimingConfig: the calibrated speed times the optional JSON
# speed_factor, capped so no clip is shorter than MIN_CLIP_SECONDS.
def timing_for_line(text: str, speed_factor: float):
    base = RetroHorror(intensity=INTENSITY).config().timing
    _, base_total = mirror_timeline(text, base)
    desired = max(TIMING_SPEED * speed_factor, 0.01)
    if base_total > 0.0:
        desired = min(desired, base_total / MIN_CLIP_SECONDS)
    return replace(base, speed=max(desired, 0.01))


def parse_line_entry(entry) -> tuple[str, float]:
    """Accept either "text" or {"text": ..., "speed_factor": ...} in JSON."""
    if isinstance(entry, str):
        return entry, 1.0
    if isinstance(entry, dict):
        return str(entry.get("text", "")), float(entry.get("speed_factor", 1.0))
    return "", 1.0


def render_line(text: str, line_id: str, speed_factor: float = 1.0) -> tuple[Path, float, list[float]]:
    """Render one line, normalize, convert, and return its data."""
    timing = timing_for_line(text, speed_factor)
    engine = Ticktone(
        theme=RetroHorror(intensity=INTENSITY),
        timing=timing,
        audio=AudioConfig(seed=line_seed(line_id)),
    )
    buffer = engine.generate(text, speed=SPEED)
    starts, mirrored_total = mirror_timeline(text, timing)
    if abs(mirrored_total - buffer.duration_seconds) > 0.010:
        print(f"WARNING: {line_id}: timeline mismatch "
              f"({mirrored_total:.3f}s vs {buffer.duration_seconds:.3f}s); "
              f"falling back to uniform timing.")
        starts = uniform_times(len(text), buffer.duration_seconds)

    samples = normalize(buffer.samples)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    wav_path = OUTPUT_DIR / f"{line_id}.wav"
    write_wav(wav_path, samples, buffer.sample_rate)
    ogg_path = OUTPUT_DIR / f"{line_id}.ogg"
    if convert_ogg(wav_path, ogg_path):
        wav_path.unlink()
        audio_path = ogg_path
    else:
        audio_path = wav_path
    return audio_path, buffer.duration_seconds, starts


def render_generic(index: int, duration: float) -> tuple[Path, float]:
    """Render a generic loopable-ish clip of roughly ``duration`` seconds."""
    base = RetroHorror(intensity=INTENSITY).config().timing
    engine = Ticktone(
        theme=RetroHorror(intensity=INTENSITY),
        timing=replace(base, speed=TIMING_SPEED),
        audio=AudioConfig(seed=line_seed(f"generic_{index}")),
    )
    text = "tick tock " * 18
    buffer = engine.generate(text, speed=SPEED)
    samples = np.asarray(buffer.samples, dtype=np.float64)
    want = int(round(duration * buffer.sample_rate))
    if samples.size < want:
        samples = np.pad(samples, (0, want - samples.size))
    else:
        samples = samples[:want].copy()
        fade = min(int(0.02 * buffer.sample_rate), samples.size)
        if fade:
            samples[-fade:] *= np.linspace(1.0, 0.0, fade)
    samples = normalize(samples)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    wav_path = OUTPUT_DIR / f"generic_{index}.wav"
    write_wav(wav_path, samples, buffer.sample_rate)
    ogg_path = OUTPUT_DIR / f"generic_{index}.ogg"
    if convert_ogg(wav_path, ogg_path):
        wav_path.unlink()
        audio_path = ogg_path
    else:
        audio_path = wav_path
    return audio_path, duration


def res_path(path: Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def main() -> int:
    lines: dict[str, object] = json.loads(LINES_JSON.read_text(encoding="utf-8"))
    entries: list[str] = []
    for line_id, entry in lines.items():
        text, speed_factor = parse_line_entry(entry)
        if not text:
            print(f"WARNING: {line_id}: empty text, skipped.")
            continue
        audio_path, duration, starts = render_line(text, line_id, speed_factor)
        times = ", ".join(f"{value:.5f}" for value in starts)
        entries.append(
            "\t" + gd_literal(text) + ": {\"id\": "
            + gd_literal(line_id)
            + ", \"audio\": preload(\"" + res_path(audio_path) + "\")"
            + f", \"duration\": {duration:.5f}"
            + f", \"char_times\": [{times}]" + "},",
        )
        print(f"{line_id}: {duration:.3f}s, {len(text)} chars -> {audio_path.name}")

    generic_entries: list[str] = []
    for index, duration in enumerate(GENERIC_DURATIONS, start=1):
        audio_path, actual = render_generic(index, duration)
        generic_entries.append(
            "\t{\"audio\": preload(\"" + res_path(audio_path) + "\")"
            + f", \"duration\": {actual:.5f}" + "},"
        )

    body = "\n".join(entries)
    generic_body = "\n".join(generic_entries)
    DATA_SCRIPT.write_text(
        "# Generated by tools/generate_dialogue_audio.py - do not edit by hand.\n"
        "# Regenerate with: python tools/generate_dialogue_audio.py\n\n"
        "const LINES := {\n" + body + "\n}\n\n"
        "const GENERIC := [\n" + generic_body + "\n]\n",
        encoding="utf-8",
    )
    print(f"Wrote {DATA_SCRIPT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
