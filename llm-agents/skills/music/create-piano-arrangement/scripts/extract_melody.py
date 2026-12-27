"""Draft a continuous, editable lead from an isolated, time-aligned stem."""

import argparse
import json
from pathlib import Path

import librosa
import numpy as np
import soundfile as sf
import torch
import torchcrepe
from scipy.ndimage import median_filter, percentile_filter
from scipy.signal import find_peaks

RATE = 16000
HOP = 160
STEP = HOP / RATE


def contours(audio, low, high, device):
    # Keep the full range through register changes. YIN supplies an independent
    # candidate even when the neural decoder follows a harmonic or drops out.
    pitch, strength = torchcrepe.predict(
        torch.from_numpy(audio)[None], RATE, HOP, fmin=low, fmax=high,
        model="full", decoder=torchcrepe.decode.viterbi, device=device,
        batch_size=512, return_periodicity=True,
    )
    crepe = librosa.hz_to_midi(pitch[0].cpu().numpy())
    confidence = median_filter(strength[0].cpu().numpy(), 5)
    yin = librosa.yin(audio, fmin=low, fmax=high, sr=RATE, frame_length=1024,
                      hop_length=HOP)
    # Test how well consecutive periods match. YIN also returns pitches in noise.
    frames = librosa.util.frame(np.pad(audio, 512), frame_length=1024, hop_length=HOP).T
    lags = np.rint(RATE / yin).astype(int)
    agreement = np.zeros(len(yin))
    for lag in np.unique(lags):
        selected = frames[lags == lag]
        left, right = selected[:, :-lag], selected[:, lag:]
        energy = (left**2 + right**2).sum(axis=1)
        agreement[lags == lag] = 2 * (left * right).sum(axis=1) / (energy + 1e-10)
    return crepe, confidence, librosa.hz_to_midi(yin), agreement


def runs(values):
    boundaries = np.flatnonzero(np.diff(values)) + 1
    return zip(np.r_[0, boundaries], np.r_[boundaries, len(values)])


def resolve_octaves(raw, yin, periodic, voiced):
    # Only consider a different octave when the other tracker heard it in
    # this run AND the neighboring register supports it. Keep the evidence.
    corrected = raw.copy()
    stable = median_filter(raw, 9)
    breaks = np.flatnonzero((np.abs(np.diff(stable)) > 2) | (np.diff(voiced))) + 1
    for i, j in zip(np.r_[0, breaks], np.r_[breaks, len(raw)]):
        if not voiced[i]:
            continue
        delta = yin[i:j] - raw[i:j]
        octave = periodic[i:j] & (np.abs(np.abs(delta) - 12) < 0.8)
        if octave.sum() < max(4, 0.2 * (j - i)):
            continue
        window = slice(max(0, i - 150), j + 150)
        anchors = voiced[window] & periodic[window] & (np.abs(raw[window] - yin[window]) < 0.6)
        if anchors.sum() < 15:
            continue
        register = np.median(raw[window][anchors])
        alternative = np.median(yin[i:j][octave])
        if abs(register - alternative) < 5 and abs(register - np.median(raw[i:j])) > 7:
            corrected[i:j] += 12 * np.sign(np.median(delta[octave]))
    return corrected


def segment(audio, crepe, confidence, yin, agreement):
    rms = librosa.feature.rms(y=audio, frame_length=640, hop_length=HOP)[0]
    db = 20 * np.log10(rms + 1e-9)
    # A local floor lets quiet soloists follow loud choruses.
    audible = db > np.maximum(-65, percentile_filter(db, 90, size=301) - 26)
    neural = confidence >= 0.16
    periodic = agreement >= 0.82
    voiced = audible & (neural | periodic)
    raw = np.where(neural, crepe, yin)
    # Smooth brief deviations before rounding. Keep attacks separate from pitch changes.
    smooth = median_filter(resolve_octaves(raw, yin, periodic, voiced), 9)
    labels = np.zeros(len(raw), dtype=int)
    for i, value in enumerate(smooth):
        if voiced[i]:
            previous = labels[i - 1] if i else 0
            labels[i] = previous if abs(value - previous) < 0.72 else round(value)

    valleys, _ = find_peaks(-db, prominence=10, distance=12)
    attacks = set()
    for i in valleys:
        window = db[i:i + 10]
        if window.max() - db[i] >= 8:
            attacks.add(i + int(np.argmax(window >= db[i] + 6)))
    # Bridge short glitches within one sustained pitch, preserving rearticulations.
    for i, j in list(runs(labels)):
        if i and j < len(labels) and j - i <= 6 and labels[i - 1] == labels[j]:
            labels[i:j] = labels[i - 1]
    segments = []
    for start, end in runs(labels):
        if not labels[start] or end - start < 6:
            continue
        boundaries = [start]
        for attack in sorted(attacks.intersection(range(start + 9, end - 8))):
            if attack - boundaries[-1] >= 9:
                boundaries.append(attack)
        for i, j in zip(boundaries, boundaries[1:] + [end]):
            segments.append((i, j, int(labels[start])))
    return segments, audible, periodic


def transcribe(audio, args, end):
    crepe, confidence, yin, agreement = contours(audio, args.fmin, args.fmax, args.device)
    segments, audible, periodic = segment(audio, crepe, confidence, yin, agreement)
    notes = []
    phrase = 0
    for i, j, pitch in segments:
        start = round(args.start + i * STEP, 5)
        if start >= end:
            break
        flags = []
        if j - i < 9:
            flags.append("brief note or slide")
        if not notes or start - notes[-1]["end"] >= 0.32:
            phrase += 1
            articulation = "entry"
        else:
            delta = pitch - notes[-1]["midi"]
            articulation = "repeat" if delta == 0 else "change"
            if abs(delta) >= 10:
                flags.append("large leap")
            if delta == 0 and start - notes[-1]["end"] < 0.06:
                flags.append("verify repeated attack")
        score = float(np.median(confidence[i:j]))
        if score < 0.16:
            flags.append("weak neural pitch")
        estimates = np.concatenate((crepe[i:j][confidence[i:j] >= 0.16],
                                    yin[i:j][periodic[i:j]]))
        values, counts = np.unique(np.rint(estimates).astype(int), return_counts=True)
        candidates = [int(p) for p, count in zip(values, counts)
                      if p != pitch and count >= max(4, 0.2 * (j - i))]
        if candidates:
            flags.append("check alternate pitch")
        notes.append(dict(start=start, end=min(end, round(args.start + j * STEP, 5)),
                          midi=pitch, phrase=phrase, voice=args.voice,
                          articulation=articulation, confidence=round(score, 3),
                          alternatives=candidates, review=flags))
    # Keep evidence of dropped intervals even when no note survives segmentation.
    covered = np.zeros(len(audible), dtype=bool)
    for i, j, _ in segments:
        covered[i:j] = True
    missing = audible & ~covered
    gaps = [[round(args.start + i * STEP, 5), min(end, round(args.start + j * STEP, 5))]
            for i, j in runs(missing) if missing[i] and j - i >= 15]
    return dict(start=args.start, end=end, notes=notes, review_gaps=gaps, phrase_octaves={})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stem", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--start", type=float, default=0)
    parser.add_argument("--end", type=float)
    parser.add_argument("--voice", default="lead")
    parser.add_argument("--fmin", type=float, default=55)
    parser.add_argument("--fmax", type=float, default=1500)
    parser.add_argument("--device", default="cuda" if torch.cuda.is_available() else "cpu")
    args = parser.parse_args()
    duration = sf.info(args.stem).duration
    end = args.end if args.end is not None else duration
    if not 0 <= args.start < end <= duration:
        parser.error("Choose a non-empty time range within the stem (seconds).")
    if not 33 <= args.fmin < args.fmax <= 2006:
        parser.error("Expected 33 <= fmin < fmax <= 2006 Hz.")
    if args.output.suffix.lower() != ".json" or args.output.resolve() == args.stem.resolve():
        parser.error("Choose a separate .json output file.")
    audio, _ = librosa.load(args.stem, sr=RATE, offset=args.start, duration=end - args.start)
    np.random.seed(0)  # torchcrepe dithers pitch bins.
    result = transcribe(audio, args, end)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(f"{len(result['notes'])} notes, {len(result['review_gaps'])} gaps to review")


if __name__ == "__main__":
    main()
