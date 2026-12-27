---
name: create-piano-arrangement
description: >
  Arranges a supplied recording for solo piano at a chosen difficulty, preserving vocal
  phrasing and instrumental leads in an A4 score and expressive MIDI performance.
argument-hint: "[--file-path=<path>] [--difficulty=<level>] [--output=<path>]"
---

# Create Piano Arrangement

Make the lead sing on its own. Preserve its entrances, interval direction, sustained notes,
repeated syllables and breaths while adapting the rest of the recording to two hands.

## Arguments

- **`--file-path=<path>`** selects the source audio or video. Otherwise use the recording
  supplied in the conversation.
- **`--difficulty=<level>`** accepts `beginner`, `intermediate`, `advanced`, `virtuoso` or
  `full`. If omitted, assess the piece and confirm the target before arranging.
- **`--output=<path>`** sets the destination directory or base name for the PDF and MIDI.
  Default to descriptive names beside the source, or the working directory for attachments.

## Examples

```text
/create-piano-arrangement --file-path="song.mp4"
/create-piano-arrangement --file-path="track.wav" --difficulty=intermediate
$create-piano-arrangement --file-path="theme.mp3" --difficulty=full --output="./scores/Theme - Piano"
```

## Map the performance

Inspect the streams and duration with ffprobe. Keep the original intact. Decode audio and
keep all stems, drafts, diagnostics and previews in a task-specific working directory.
Map the full recording by source timestamp. Identify pickups, downbeats, meter, local tempo,
key changes, climaxes and endings. Check beat anchors against drums, bass and harmonic
changes, especially after breaks. Account for silence, partial bars and tempo drift.

Describe the demands of a full arrangement using specific passages, including independent
voices, leaps, fast runs and stamina. When the target is unspecified, present a short form
and difficulty assessment, ask which tier to arrange, and wait for the answer.

## Recover the lead in source time

Separate dense mixes into aligned stems, for example with Demucs `htdemucs_6s`. Reuse stems
only after checking their source and synchronization. Trace who carries each phrase in
the mix, including changes within a bar. Mark backing vocals, choir, instrumental answers
and genuine rests. Energy alone cannot identify the lead. During instrumental passages
follow the relevant solo stem and leave intentional space where there is no lead.

Use the bundled scripts from this skill's directory. Reuse or create
`~/.local/share/music-tools/venv` and install missing dependencies there as needed.
The scripts use NumPy, SciPy, librosa, SoundFile, PyTorch, torchcrepe and pretty_midi.
Previews use FluidSynth and a GM piano soundfont (override with `--soundfont`).
Record new installs and downloads. In the examples, set `work` to the absolute working
directory. All times refer to seconds on the original recording.

```sh
py="$HOME/.local/share/music-tools/venv/bin/python"
"$py" -B scripts/extract_melody.py "$work/vocals.wav" --output="$work/draft.json"
```

The script tracks one predominant line over a broad range, comparing CREPE with YIN
and checking octave alternatives against nearby stable pitches. It uses CUDA when available.
Use `--start`, `--end` and `--voice` for focused passes with overlap around handoffs.
Preserve the broad pass. Only narrow `--fmin` and `--fmax` after checking the actual register.
An unexpectedly empty phrase warrants inspecting low fundamentals, weak attacks, stem
leakage and competing voices against the mix.

For overlapping singers, retain separate candidate files. Use distinct stems when available,
or try register-specific passes informed by the spectrogram. Both trackers follow one pitch
at a time. A high-pass filter can leave harmonics of the lower singer. Follow each voice
across the overlap using entrances, continuity, harmonic support and repeated motifs.
Choose the principal voice by phrase and bring out a second line separately where playable.
Flag unresolved choices with timestamps.

## Verify the melody before accompaniment

Copy the draft to `reviewed.json`. Keep the original draft as evidence. Assemble a single
ordered lead without overlaps, preserving source times and unique phrase IDs across passes.
Inspect `review_gaps`, the note-level `review` flags and `alternatives`, plus each exposed
entry, sustained climax, handoff and quiet return. Check the mix even where both trackers
agree. A missing voice can disappear from both estimates.

- Each note has absolute `start` and `end`, sounding `midi` pitch, `phrase`, `voice`,
  `articulation` and tracker `confidence`. Correct these against the recording. Phrase
  boundaries and reattacks are initial estimates. Preserve uncertainty where appropriate.
- Collapse vibrato and passing slides around one intended pitch. Preserve distinct syllable
  attacks, melodic turns and syncopations. Bridge a dropout only when the voice continues.
  Keep a sustained note as a single event across barlines.
- Choose a comfortable register for an entire phrase. For example, `"phrase_octaves": {"3": 1}`
  raises phrase 3 by one octave in the piano reference while preserving its source pitches.
  Keep connected phrases consistent. Check the interval into and out of every shift.

Render short synchronized comparisons for every distinct lead texture and questionable passage.
Choose actual window bounds within the file. Each WAV plays stem, dry piano, then both together.

```sh
"$py" -B scripts/render_comparison.py "$work/vocals.wav" "$work/reviewed.json" \
  --start=12 --end=24 --output="$work/phrase.wav" --guide-midi="$work/phrase.mid"
```

Check that the piano enters with the singer, follows the same turns, holds through the
same vowels and releases into the same breaths. Check the melody alone for extra attacks,
missing phrases and changes of singer. Revise and repeat before writing accompaniment.
If playback is unavailable, inspect aligned pitch, attack and energy evidence, keep
the preview available for the user and disclose the listening limitation.

## Arrange around the reviewed lead

Keep a dedicated lead instrument in the MIDI, separated from accompaniment and doublings.
Preserve the reviewed line as the reference through all later edits. Infer harmony from
bass movement, harmonic stems, key changes and the lead. Allow changes within a measure,
pedal bass and non-chord melody tones. Resolve clashes by revisiting the harmony.

Shape accompaniment to the phrasing. Leave room around intricate vocal runs, use moving
inner voices under long holds, and place instrumental replies in vocal gaps. Translate
the groove into bass and chord accents. Build climaxes through dynamics, register and
texture. Keep low chords open, check hand crossings and voicing, and let the lead project.

Simplify decoration, inner voices, rhythmic density and chord spans before touching vocal
ornaments. Preserve identifying melodic intervals, pickups and phrase rhythm at every tier.

- **Beginner** uses comfortable positions, single melody notes and simple bass or shells.
- **Intermediate** keeps simultaneous hand spans within an octave, with steady left-hand
  patterns, selective thirds or sixths, and playable reductions of solos and duets.
- **Advanced** adds octave reinforcement, counterpoint and adapted runs within practical reach.
- **Full / virtuoso** retains as much independent motion, speed and range as two hands can play.

## Export and check both versions

Derive notation and performance from the same reviewed events. Use the measured beat map
for the score. Choose readable subdivisions, tuplets, rests and ties across beats and
barlines. Preserve expressive timing in MIDI. Avoid a second automatic onset snap.
Use one MIDI attack per continuous hold. Shape velocities and apply CC64 to every
piano channel, clearing the pedal through harmonic changes and at the end.

Read back the actual exported MIDI. Select its lead by zero-based pretty_midi instrument
index. Use the same alignment for the diagnostics and the final dry comparison.

```sh
"$py" -B scripts/evaluate_melody.py "$work/reviewed.json" "$work/piano.mid" \
  --instrument=0 --offset=0 > "$work/check.json"
"$py" -B scripts/render_comparison.py "$work/vocals.wav" "$work/reviewed.json" \
  --midi="$work/piano.mid" --instrument=0 --offset=0 --start=12 --end=24 \
  --output="$work/export-check.wav"
```

`--offset` adds seconds to the MIDI timeline. For a guide clip beginning at source time
12, use `--offset=12`. For changing offsets, check locally aligned sections against
their own reference windows and fix unintended drift in the tempo map.

Read the timestamped issues. Coverage, pitch and octave-independent chroma use all
sounding reference time as their denominator. Compare matched attacks and contour
directions, then check missing spans, filled breaths, shifted attacks, rearticulated
holds and octave discrepancies. Simultaneous notes use the highest pitch. The checker
ignores pedal and uses timing tolerances for triage. It measures export fidelity to the
reviewed notes. Verify the reference itself against the recording separately.
Resolve unexplained changes, rerun the checks and audition the complete piano mix
through exposed vocals, dense passages, transitions and the ending.

Engrave an A4 portrait score from LilyPond or MusicXML with accurate credits, rehearsal
marks, tempo, dynamics, keys, meters and practical clefs. Resolve bar and layout warnings.
Use pdfinfo and pdftoppm to inspect the first page, dense systems, transitions and last page.
Compare printed attacks, ties and rests with the verified line.

## Delivery

Link the A4 PDF and MIDI, plus editable notation or a comparison clip when useful.
Summarize form, keys, tempo, meter, bars, pages, duration and difficulty. Identify material
adaptations, unresolved passages, verification performed and any tools installed.
