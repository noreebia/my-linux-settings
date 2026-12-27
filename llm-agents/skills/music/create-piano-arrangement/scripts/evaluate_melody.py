"""Compare a reviewed lead with the actual piano MIDI on the source timeline."""

import argparse
import json
from pathlib import Path

import numpy as np
import pretty_midi


def read_reference(path):
    data = json.loads(path.read_text())
    start, end = data["start"], data["end"]
    octaves = data.get("phrase_octaves", {})
    notes = []
    previous = start
    for event in data["notes"]:
        pitch = event["midi"] + 12 * octaves.get(str(event["phrase"]), 0)
        if not isinstance(pitch, int) or not 0 <= pitch <= 127:
            raise ValueError(f"Invalid MIDI pitch at {event['start']}s")
        if not previous <= event["start"] < event["end"] <= end:
            raise ValueError(f"Lead must be ordered and monophonic at {event['start']}s")
        note = pretty_midi.Note(80, pitch, event["start"], event["end"])
        note.phrase = event["phrase"]
        notes.append(note)
        previous = event["end"]
    if not notes:
        raise ValueError("No lead notes. Check the stem, interval and voicing before continuing.")
    return start, end, notes


def midi_options(parser):
    parser.add_argument("--instrument", type=int, default=0,
                        help="Zero-based pretty_midi instrument index for the lead")
    parser.add_argument("--offset", type=float, default=0,
                        help="Seconds to add to MIDI timestamps to align with source")


def read_midi(path, instrument, offset, start, end):
    instruments = pretty_midi.PrettyMIDI(str(path)).instruments
    if not 0 <= instrument < len(instruments) or instruments[instrument].is_drum:
        raise ValueError("Select a melodic MIDI instrument with --instrument.")
    # Include held notes that cross the beginning of a comparison window.
    notes = []
    for note in instruments[instrument].notes:
        note.start += offset
        note.end += offset
        if note.end > start and note.start < end:
            notes.append(note)
    return sorted(notes, key=lambda n: (n.start, -n.pitch))


def sample(notes, times):
    pitches = np.full(len(times), -1)
    for note in notes:
        i, j = np.searchsorted(times, [note.start, note.end])
        pitches[i:j] = np.maximum(pitches[i:j], note.pitch)
    return pitches


def intervals(mask, times, minimum=0.08):
    edges = np.flatnonzero(np.diff(np.r_[False, mask, False])).reshape(-1, 2)
    return [[round(float(times[i]), 3), round(float(times[j - 1] + 0.005), 3)]
            for i, j in edges if (j - i) * 0.005 >= minimum]


def compare(start, end, lead, performance):
    times = np.arange(start, end, 0.005)
    expected = sample(lead, times)
    actual = sample(performance, times)
    voiced = expected >= 0
    overlap = voiced & (actual >= 0)
    if not voiced.any():
        raise ValueError("No reference notes in this interval.")

    def percent(mask):
        return round(100 * int(mask.sum()) / int(voiced.sum()), 2)

    # Match each attack once. Pair by time first so wrong pitches remain visible.
    # Simultaneous harmony tones below the melody count as one attack.
    attacks = {}
    for note in performance:
        if start <= note.start < end:
            attacks.setdefault(note.start, note.pitch)
    issues = []
    matched = []
    directions = []
    previous = None
    # Assign attacks to their closest reference first. A dropped syllable
    # should not steal the following syllable's attack.
    starts = np.array([n.start for n in lead])
    pairs = {}
    for onset in attacks:
        index = int(np.argmin(np.abs(starts - onset)))
        distance = abs(starts[index] - onset)
        if distance <= 0.20 and (index not in pairs or distance < abs(starts[index] - pairs[index])):
            pairs[index] = onset
    for index, note in enumerate(lead):
        if index not in pairs:
            issues.append(dict(time=note.start, issue="missing attack"))
            previous = None
            continue
        onset = pairs[index]
        pitch = attacks.pop(onset)
        error = round((onset - note.start) * 1000)
        matched.append(abs(error))
        if abs(error) > 70:
            issues.append(dict(time=note.start, issue="shifted attack", ms=error))
        if pitch != note.pitch:
            issues.append(dict(time=note.start, issue="pitch", semitones=pitch - note.pitch))
        if previous is not None and note.phrase == previous[0].phrase:
            direction = np.sign(note.pitch - previous[0].pitch)
            correct = direction == np.sign(pitch - previous[1])
            directions.append(bool(correct))
            if not correct:
                issues.append(dict(time=note.start, issue="changed contour"))
        previous = note, pitch
    for onset, pitch in attacks.items():
        held = any(attack < onset < lead[i].end and lead[i].pitch == pitch
                   for i, attack in pairs.items())
        issues.append(dict(time=round(onset, 3), issue="reattacked hold" if held else "extra attack"))
    return {
        "reference_notes": len(lead),
        "coverage_pct": percent(overlap),
        "pitch_pct": percent(overlap & (expected == actual)),
        "chroma_pct": percent(overlap & ((expected - actual) % 12 == 0)),
        "matched_attacks": len(matched),
        "median_abs_onset_ms": float(np.median(matched)) if matched else None,
        "contour_pairs": len(directions),
        "correct_directions": sum(directions),
        "missing_spans": intervals(voiced & (actual < 0), times),
        "extra_spans": intervals(~voiced & (actual >= 0), times),
        "wrong_pitch_spans": intervals(overlap & (expected != actual), times),
        "issues": sorted(issues, key=lambda item: item["time"]),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("midi", type=Path)
    midi_options(parser)
    args = parser.parse_args()
    start, end, lead = read_reference(args.reference)
    performance = read_midi(args.midi, args.instrument, args.offset, start, end)
    print(json.dumps(compare(start, end, lead, performance), indent=2))


if __name__ == "__main__":
    main()
