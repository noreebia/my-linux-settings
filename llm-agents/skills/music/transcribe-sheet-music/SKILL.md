---
name: transcribe-sheet-music
description: >
  Transcribes musical performances from video or audio into playable, print-ready sheet music.
  Combines available visual and acoustic evidence, reconstructs musical notation, and exports a
  verified score.
argument-hint: "[--file-path=<path>] [--output=<path>]"
---

# Transcribe Sheet Music

Produce a faithful, musically readable transcription of the supplied performance. By default,
transcribe the entire performance and deliver a PDF score. Respect requests for particular
instruments, sections, difficulty levels, or notation formats. Use A4 for PDF scores.

## Arguments

- **`--file-path=<path>`** *(optional)*: Source audio or video file. Otherwise, use the attachment
  or media identified in the conversation.
- **`--output=<path>`** *(optional)*: Destination score path (PDF by default). Use a descriptive filename
  alongside the source, or in the working/output directory for attachments.

## Examples

```text
/transcribe-sheet-music
/transcribe-sheet-music --file-path="performance.mp4"
$transcribe-sheet-music --file-path="piano-recording.wav"
/transcribe-sheet-music --file-path="recital.mov" --output="Recital - Sheet Music.pdf"
```

## Inspect the Source and Choose an Approach

Inspect media metadata (duration, streams, timestamps, sample rate, frame rate) and representative
sections to establish the instrument(s), musical structure, visual cues, and recording quality.
Identify the intended scope before transcribing. For a recording with multiple instruments,
determine whether the user wants a particular part, a full score, or an arrangement. Clarify only
if the distinction is material and cannot be inferred.

Use the evidence available in the source. A piano-roll visualization, illuminated keys, visible
notation, or a clear view of the player can make video much more informative than audio alone.
Audio-only recordings and video without usable note visualization require acoustic transcription.
Use both modalities when they provide complementary evidence.

Check for existing tools first. FFmpeg/ffprobe or PyAV can decode media, NumPy/SciPy and OpenCV or
Pillow can support analysis, and LilyPond or MuseScore can engrave the score. Select libraries and
transcription models appropriate to the recording. When installing Python dependencies is
permitted, check for and reuse the shared environment at `~/.local/share/music-tools/venv`
(creating or extending it there rather than creating a fresh per-task venv), or use standalone
binaries where practical. Keep intermediate audio, frames, scripts, event data, and model outputs
in a task-specific working directory. Preserve the input media and record which packages, models,
or binaries were downloaded.

## Recover the Performed Notes

Maintain a representation of detected notes independent of the engraved score. Record the sounding
pitch (e.g. MIDI note number), onset and release in seconds, and instrument/voice where identifiable.
Retain confidence or provenance for uncertain detections. Preserve accurate performance timing
before deciding how to quantize it.

### Video with usable note visualization

- Calibrate the image to actual pitches. For a keyboard, locate the white and black keys and
  establish their absolute pitches using visible labels, keyboard geometry, and/or audio
  fundamentals. Black-key centers require their own mapping.
- With falling note bars, find the strike line and estimate the scroll direction and speed from
  the footage. Track each bar's leading and trailing edges to obtain the times at which the note
  begins and ends at the strike line. A fixed line across frames can recover note events even when
  the keyboard itself is obscured by hands.
- For effects-heavy piano rolls, a robust approach is to sample several horizontal bands in the
  falling-note region and shift their time series by the travel time to the strike line. For
  vertical motion at constant signed speed `v` in pixels/second, a bar observed at coordinate
  `y` and time `t` reaches strike line `y_hit` at `t + (y_hit - y) / v`. Combine the aligned
  samples by averaging or robust aggregation into a time-by-key intensity map. This reinforces
  moving note bars while suppressing unrelated glows, particles, and stationary backgrounds.
  Estimate travel times and intensity/color thresholds from the actual footage. Recalibrate at
  cuts or speed changes.
- Segment the resulting per-key signals into note events. Inspect merged adjacent bars, chords,
  rapid repeated notes on one key, short notes, and long holds. Separate touching bars using the
  calibrated key columns, temporal gaps or audio attacks.
- If sheet music is shown directly, recover visible notation using frame inspection or optical
  music recognition and reconcile overlapping or skipped sections. Visible hands and illuminated
  keys can corroborate pitches, timing, and hand assignment, even without falling bars.

Compute event times from actual media timestamps, including variable frame rates. Align the
visual events to the soundtrack by checking attacks in several sections. Account for a constant
audio/video offset and timing drift if present.

### Audio transcription and cross-checks

- For a single melodic line, use pitch tracking and onset detection. For polyphony, use a
  suitable automatic music transcription (AMT) model or harmonic analysis that can distinguish
  simultaneous fundamentals. Independent spectral peaks alone are insufficient for chords,
  where overtones can be mistaken for additional notes or octaves.
- For solo piano, consider a specialized model such as
  [piano_transcription_inference](https://github.com/qiuqiangkong/piano_transcription_inference).
  [Basic Pitch](https://github.com/spotify/basic-pitch) is another option for an isolated pitched
  instrument, including polyphonic playing. Check the model's current dependencies, capabilities,
  and input requirements. For mixed recordings, consider source separation and instrument-specific
  transcribers when useful, accounting for separation artifacts.
- Compare candidate pitch onsets against local spectrograms or harmonic energy and attack changes.
  Check tuning, octave errors, harmonics, overlapping sustains, short notes, and repeated attacks.
  Where visual data is precise, use it to constrain the acoustic candidates and use audio to
  confirm pitch calibration and resolve ambiguities.
- Distinguish physical note release from the sounding tail produced by sustain pedal, reverberation,
  or instrument decay. Infer pedal events, velocity, and articulation only to the extent supported
  by the evidence. A common audio-only failure is to engrave pedal-induced ringing as held notes.

Reconcile the modalities into a single event list. Review representative passages across the whole
performance, paying particular attention to disagreements and technically difficult sections.
For inaccessible or ambiguous musical information, disclose the limitation and deliver the
best-supported transcription within the requested scope.

## Reconstruct Musical Notation

Convert recovered events into a score that a musician can actually read and play. A raw
audio-to-MIDI conversion captures approximate performance timing and usually needs substantial
musical interpretation before engraving.

- Determine key, meter, phrase boundaries, beat positions, and tempo changes from the music.
  Estimate a beat grid locally where rubato, fermatas, or tempo changes make a constant tempo
  unsuitable. Use sensible subdivisions, dotted rhythms, tuplets, pickups, ties, and rests.
- Quantize note starts and durations to the inferred beat grid. Preserve expressive arpeggiation,
  syncopation, ornaments, chords, and repeated articulations. Avoid creating unnecessarily
  complicated rhythms merely to represent small deviations in performed timing.
- Assign pitches to playable parts and independent voices. For piano, use a grand staff with
  treble/bass clefs, changing clefs or octave indications where appropriate. Assign hands based
  on melodic continuity, accompaniment patterns, spacing, and the visual performance when
  available. A fixed pitch split can put notes in the wrong hand.
- Spell accidentals according to the local harmony. Preserve key or meter changes and use
  appropriate ties, beams, rests, and simultaneous voices so that all measures have valid
  durations.
- Add tempo, dynamics, articulation, and pedal markings where musically appropriate. Identify
  editorial estimates as such in the delivery. If the user asks for a simplified arrangement,
  make deliberate musical reductions consistent with their intended difficulty.

Use an editable representation such as LilyPond source or MusicXML through the chosen
notation engine. Generate a MIDI rendition when useful for verifying the score against the input
and provide it if requested or helpful.

## Engrave and Label the Score

- Prefer the actual song title, work or soundtrack name, and verified composer/arranger credits.
  Use the user's information, embedded media metadata, and trustworthy sources where available.
  Distinguish the original composition, the arrangement or performance being transcribed, and
  the transcription credit. Avoid attributing an unknown performance to a named musician without
  evidence. If the title is unknown, use a descriptive source-based title.
- Use A4 paper (210 x 297 mm in portrait orientation) with practical printer margins and legible
  staves. Plan a clear hierarchy for the title, subtitle, and credits, with sufficient whitespace
  between them and the first system. Keep running headers and page numbers unobtrusive.
- Distribute measures and systems for readability. Avoid crowded chords, overlapping markings,
  excessive ledger lines, and awkward system breaks. Place page turns at natural pauses or
  section boundaries when feasible. Let page count follow legibility and the user's constraints.
- Use a meaningful filename and matching document metadata. Put editable source files and
  optional companion exports in the output location when useful or requested. Preserve unrelated
  files at the destination.

## Verify and Deliver

Before handing over the score:

- Confirm full coverage of the requested performance or excerpt. Compare the event list to the
  engraved score or its exported MIDI by pitch, onset, duration, and voice, accounting for
  deliberate quantization, ties, and repeated sections. Use total note counts as a coarse
  completeness check and examine individual event matches. Inspect section transitions and the
  beginning and end separately.
- Use playback or time-aligned note comparisons where possible to catch missed notes, shifted
  rhythms, wrong octaves, duplicated attacks, and unintended changes between extraction and
  notation. Revisit uncertain passages with the available audio or video evidence.
- Resolve notation-engine errors, measure-length warnings, and other engraving problems. Verify
  that the PDF uses A4 dimensions and visually inspect rendered pages, including the first-page title
  block, printable margins, system spacing, and page turns.
- Confirm the requested files exist at their intended paths and open successfully.

Deliver direct links to the score and any requested companion files. State what was transcribed,
the print dimensions and page count, relevant estimated or uncertain aspects, and any downloads
or installations made during the task. Do not claim that the score is an exact or officially
published transcription unless that has been established.
