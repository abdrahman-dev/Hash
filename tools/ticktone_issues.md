# Ticktone issues from a real Godot integration

Written after integrating Ticktone into REMNANT (Godot 4.7) for typing-synced
dialogue. `gh` was unavailable in that environment, so these are ready to paste.

---

## 1. Expose the per-character timeline used by generate()

**Problem (experienced)**
I needed each character's start time to reveal dialogue text in sync with the
clip. The engine computes that timeline internally but `generate()` only
returns an `AudioBuffer`. To get it I had to mirror the engine internals:
`theme.config()`, merge `DEFAULT_PROFILES` with `config.profiles`,
`validate_profiles()`, `CharacterMapper().map(text)`, then
`apply_timing(..., mapper.profile.space_profile, mapper.profile.punctuation_profile)`.
That is brittle across versions and easy to get subtly wrong.

**Proposal**
```python
audio, timeline = engine.generate_with_timeline("My head hurts...")
for ev in timeline:          # TimedEvent: ev.event.index, ev.start, ev.duration
    ...

# or, without rendering:
timeline, total = engine.timeline("My head hurts...", speed=1.0)
```

**Acceptance criteria**
- A public method returns the `TimedEvent` list and total duration.
- Its total matches `AudioBuffer.duration_seconds` within one sample.
- `generate()` is unchanged.
- The README has a short example (ideally the Godot typewriter case).

---

## 2. Make high-speed typing beyond `generate(speed=2.0)` a documented, supported path

**Problem (experienced)**
The old typewriter in the game typed at 0.05 s/char (20 chars/s). Retro Horror
averaged 4.15 chars/s at speed 1.0, and `generate(speed=...)` caps at 2.0
(~8.3 chars/s), so the clips were still far too slow. The only way to reach the
target was a custom timing object passed to the constructor:

```python
from dataclasses import replace
from ticktone import AudioConfig, Ticktone
from ticktone.themes import RetroHorror

theme = RetroHorror(intensity="moderate")
timing = replace(theme.config().timing, speed=4.8)
engine = Ticktone(theme=theme, timing=timing, audio=AudioConfig(seed=1))
```

This is undocumented, and the two speed knobs behave differently: the README
says `generate(speed=...)` scales gaps and boundary silence, while
`TimingConfig.speed` shortens event durations as well.

**Proposal**
Document `TimingConfig.speed` as the uncapped knob for fast UI text (with the
snippet above), or add a single explicit `speed` argument to the constructor /
raise the `generate()` cap. Keep one recommended path.

**Acceptance criteria**
- README explains both knobs and when to use each.
- A user can reach 20 chars/s with a documented API.
- Out-of-range values still raise a clear `ValueError`.

---

## 3. Add RMS and loudness normalization helpers to AudioBuffer

**Problem (experienced)**
I generated 17 clips and had to keep them at the same loudness. `AudioBuffer`
exposes `peak` but not RMS, so I computed RMS by hand in NumPy and scaled each
clip to a target RMS with a -3 dBFS ceiling before writing it.

**Proposal**
```python
buffer.rms                                   # float
quiet = buffer.normalized(target_rms=0.05, peak_limit=0.708)
# optionally: AudioConfig(loudness_target=0.05)
```

**Acceptance criteria**
- `rms` and `normalized()` are public and documented.
- Normalization never exceeds `peak_limit`.
- Empty or silent buffers are handled without dividing by zero.

---

## 4. Support compressed export (OGG Vorbis) in addition to WAV

**Problem (experienced)**
`engine.export()` writes 16-bit mono WAV only. Godot games ship OGG, and the
WAV set was many times larger, so I had to shell out to
`ffmpeg -c:a libvorbis -q:a 6` for every clip.

**Proposal**
`engine.export(audio, "line.ogg")` (dispatched on suffix, using an optional
encoder dependency), and `--format ogg` on the Godot CLI. If no encoder is
bundled, document the exact ffmpeg recipe.

**Acceptance criteria**
- Export by file extension works for WAV and OGG (or a clear
  "unsupported format" error naming available formats).
- The README documents formats and dependencies.
- The existing WAV path is unchanged.

---

## 5. Batch generation from a JSON manifest with optional timeline output

**Problem (experienced)**
I had 17 fixed lines plus generic clips. The Godot CLI takes one `--text` per
invocation and prints no timeline, so I wrote a custom generator that parsed a
JSON file, looped, normalized, converted and emitted a GDScript data table.

**Proposal**
```bash
python integrations/godot/generate_audio.py \
  --manifest tools/dialogue_lines.json \
  --out-dir Sounds/Dialogue \
  --theme retro_horror --speed 1.0 --format ogg \
  --timeline-json Sounds/Dialogue/timeline.json
```

Manifest supports `{"intro_01": "Where am I...?"}` and per-entry options:
`{"intro_01": {"text": "Where am I...?", "speed_factor": 1.0}}`.

**Acceptance criteria**
- One invocation renders every entry with a deterministic per-entry seed.
- `--timeline-json` contains each entry's character start times and duration.
- Invalid or empty entries are reported and skipped, not fatal.

---

## 6. Document a game dialogue/typewriter recipe in the README

**Problem (experienced)**
The README covers themes and configuration, but nothing told me how to pace
in-game text, obtain character timings, normalize loudness or pick an export
format. I had to read `engine.py` and `timing.py` to discover the timing object
and the `apply_timing` pieces.

**Proposal**
A short "In-game dialogue" section: recommended `TimingConfig.speed` for
typewriter pacing, the timeline API from issue 1, a normalization example, and
OGG export guidance. One complete, copyable example beats more prose.

**Acceptance criteria**
- A developer can go from text to a game-ready clip + char timings using only
  the README.
- The example is checked against the public API of the current release.
