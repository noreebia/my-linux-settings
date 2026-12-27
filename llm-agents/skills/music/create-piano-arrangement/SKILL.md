---
name: create-piano-arrangement
description: >
  Arranges a full multi-instrument audio or video track into a playable solo piano sheet music PDF
  and MIDI file. Assesses the fullest-arrangement difficulty first, confirms target difficulty with
  the user, and translates melody, harmony, groove, and dynamic contrast onto solo piano.
argument-hint: "[--file-path=<path>] [--difficulty=<level>] [--output=<path>]"
---

# Create Piano Arrangement

Turn a full multi-instrument audio or video recording (vocals, drums, bass, guitars, strings,
synths, piano) into an idiomatic, playable solo piano arrangement delivered as both an A4 PDF score
and a MIDI file. Unlike literal note-for-note transcription (`transcribe-sheet-music`), this skill
translates musical roles and emotional contrast onto two hands so the result captures the spirit of
the song without turning into an unplayable note dump.

## Arguments

- **`--file-path=<path>`** *(optional)*: Source audio or video file. Otherwise, use the attachment
  or media identified in the conversation.
- **`--difficulty=<level>`** *(optional)*: Target difficulty (`full`, `virtuoso`, `advanced`,
  `intermediate`, or `beginner`). When omitted, assess the piece first and ask the user before
  arranging.
- **`--output=<path>`** *(optional)*: Base path or directory for the delivered `.pdf` and `.mid`
  files. Defaults to descriptive filenames alongside the source (or in the working directory for
  attachments).

Examples:

```text
/create-piano-arrangement --file-path="song.mp4"
/create-piano-arrangement --file-path="ost-track.wav" --difficulty=intermediate
$create-piano-arrangement --file-path="theme.mp3" --output="./scores/Theme - Piano"
```

## Phase 1: Inspect, Listen, and Assess Fullest Difficulty

1. Inspect media metadata (`ffprobe`: duration, sample rate, streams) and extract clean audio into
   a task-specific working directory. Preserve the original input file.
2. Listen to the full track (in windows if needed) to map its musical form (Intro, Verse, Chorus,
   Bridge, Instrumental Solos, Breakdown, Outro), instrumentation, tempo/meter shifts, key changes,
   and dynamic arc.
3. Assess what a **fullest** solo piano arrangement of this track would demand (for example:
   Beginner/Easy, Intermediate, Advanced, or Concert/Virtuoso), citing concrete passages from the
   recording (rapid solos, dense orchestral/rock tuttis, contrapuntal duets, stamina/length, wide
   leaps, or subtle rubato).
4. **Confirm difficulty before arranging:** Unless `--difficulty` was already specified, present
   your concise section breakdown and fullest-difficulty rating, then ask the user whether to
   arrange it to the fullest or target an optional tier (such as Advanced, Intermediate, or
   Beginner/Easy). Wait for their answer before generating the arrangement.

## Phase 2: Separate Stems and Analyze Musical Structure

Never feed a dense full-band mix straight into a single polyphonic piano transcriber. Decompose
the recording into musical roles first:

- **Stem separation:** Separate the extracted audio into instrument stems (for example, 6-stem
  Demucs `htdemucs_6s` for `vocals`, `drums`, `bass`, `guitar`, `piano`, `other`, using GPU when
  available). Reuse the shared Python environment at `~/.local/share/music-tools/venv` when
  present (creating or extending it there rather than creating a new per-task venv) and record any
  packages installed.
- **Tempo, meter, and downbeat grid:** Measure exact tempo and bar periodicity per section (using
  drum/bass onset autocorrelation and harmonic-change periodicity). Check for mid-song meter or
  metric-modulation shifts (such as `4/4` <-> `3/4` <-> `12/8`) and anchor exact bar downbeats so
  phrases align cleanly to measure boundaries.
- **Lead-stem routing per section:** Use per-stem energy to identify which stem carries the lead
  melody in each section (vocals during verses/choruses, `other` for violin/cello/brass solos,
  `guitar` for guitar solos, `piano` for piano breaks).
- **Vocal-first neural melody extraction:** Do not rely on strictly monophonic `pyin` (which drops
  out on vocal duets, choir reverb, and distorted guitars) or raw harmonic-summed CQT (which often
  locks onto subharmonics or lower voices instead of the top singing melody). Use neural vocal
  pitch tracking (such as GPU `torchcrepe` `full` model with Viterbi decoding) on each section's
  isolated lead stem; for multi-voice vocal choruses, apply a gentle high-pass filter (~280-320 Hz)
  to isolate the top lead voice while keeping full-band tracking for solo verses and lower voices.
  Use conservative onset thresholds so sustained vocal vibrato does not fracture into repeated
  notes.
- **Melody-first audition gate:** Before writing left-hand accompaniment, render the extracted lead
  melody alone to MIDI/audio and compare it directly against the isolated `vocals` (or solo) stem.
  If the solo piano melody does not clearly sing the original phrases, refine pitch tracking and
  segmentation before moving on.
- **Key and melody-guided functional harmony:** Detect keys per section (including modulations).
  Extract bar-aligned chord progressions using weighted harmonic/bass chroma against a clean
  functional chord vocabulary (major, minor, diminished, dominant/borrowings) with Viterbi
  smoothing, **scoring chords in part by harmonic agreement with the extracted lead melody**. Never
  distort verified vocal melody notes to match a guessed chord; harmonize the left hand to support
  the true melody. Avoid naive unweighted matching that emits noisy `sus2`/`sus4` false positives
  on distorted mixes, and avoid over-weighting a tonic pedal bass when upper voices move.

## Phase 3: Arrange Idiomatically for Solo Piano

Translate the analyzed layers into playable, expressive two-hand writing scaled to the chosen
difficulty tier:

- **Role hierarchy:** Keep the lead melody clearly in the top voice of the right hand. Anchor the
  bass and chord progression in the left hand. Weave signature instrumental riffs and
  countermelodies into vocal phrasing gaps or inner voices rather than cramming every stem on top
  of the melody at once.
- **Mirror the dynamic and textural arc:** Match section-by-section contrast in the original track
  through register, density, and accompaniment patterns:
  - quiet verses/intros/codas -> narrow register, single-note melody, sparse sustained chords or
    delicate middle-register arpeggios (`pp` to `mp`);
  - driving rock/pop grooves -> translate kick and snare into low bass anchors on strong beats and
    crisp mid-register chord hits on backbeats (`mf` to `f`);
  - big choruses/climaxes -> sweeping arpeggios or rhythmic octaves in the left hand with
    reinforced melody in the right hand (`f` to `ff`);
  - waltz/ostinato bridges -> pulsing bass-chord patterns matching the meter;
  - breakdowns/outros -> pull texture back and add *ritardando*/fermata where the track winds down.
- **Difficulty scaling:**
  - *Beginner / Easy (Grade 1-3):* Clean single-note melody, comfortable hand positions, simple
    roots/shells/gentle broken chords, simplified rhythms.
  - *Intermediate (Grade 4-6):* Singing melody with selective 3rd/6th/octave enrichment on strong
    climaxes, steady playable left-hand patterns (max hand span <= octave), simplified playable
    versions of virtuosic solos and duets.
  - *Advanced (Grade 7-8):* Full dramatic weight, octave melodies in major choruses, recognizable
    countermelodies and adapted solo runs while trimming unplayable leaps.
  - *Full / Virtuoso (Grade 8+):* Dense concert-style textures, rapid solo passages, wide
    arpeggios, and three-hand inner-voice counterpoint where physically playable.
- **Piano acoustics and notation hygiene:**
  - Translate vocal consonants into piano legato: extend notes cleanly across tiny consonant gaps
    (<= 1-2 sixteenths) while preserving genuine musical breaths as rests, so the score stays
    singable and sight-readable without cluttered 16th-note rest noise.
  - Never place close-position triads below ~C3 (use open roots, fifths, or octaves in the low
    bass and keep dense chords in the middle register).
  - Maintain clear pitch separation between left and right hands so they do not collide.
  - Group rhythms cleanly around beat and half-bar boundaries; avoid awkward ties across the middle
    of a `4/4` measure.
  - Switch the upper staff temporarily to bass clef when a sustained melody (such as a cello solo)
    sits low enough to require excessive ledger lines.
- **Expressive MIDI export:** Voice the top melody louder than inner harmonies and accompaniment,
  apply section dynamics and natural phrase/ending *ritardando*, and send sustain pedal (`CC64`)
  to **every** piano hand channel (or use a single shared channel), lifting cleanly on chord
  changes so harmonies never blur.

## Phase 4: Audition, Engrave, and Verify

Before delivering the files, verify both sound and sight-readability:

1. **Audio playback audit:** Synthesize the exported MIDI (for example, via FluidSynth + GM
   soundfont) and listen to representative sections (intro/verse, big chorus, instrumental solo,
   key change, bridge, and ending) against the original track. Check for static pedal-point
   chords, accidental chromatic clashes, octave jumps, buried melodies, or dry pedaling, and
   refine the arrangement until it sounds faithful and musical.
2. **A4 PDF engraving:** Engrave from an editable notation source (such as LilyPond or MusicXML)
   on A4 portrait paper (`210 x 297 mm`) with clear title/subtitle/composer/arranger metadata,
   rehearsal marks per section, tempo and dynamic markings, key/time signature changes, and clean
   system spacing. Resolve all bar-check and engraving warnings.
3. **Visual inspection:** Confirm A4 dimensions (`pdfinfo`) and render representative pages
   (`pdftoppm`), including page 1, mid-score modulations/transitions, and the final page, to verify
   margins, clef choices, ledger lines, alignment, and readability.

## Delivery

Deliver clickable links to both the **A4 PDF sheet music** and the **MIDI file** (plus the
editable `.ly`/MusicXML source if useful). Summarize the detected structure (key(s), tempo/meter,
bar count, page count, duration), the difficulty tier arranged, notable adaptations made for
playability, and any tools or packages installed during the run.
