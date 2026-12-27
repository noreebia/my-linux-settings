"""Render the source stem, dry piano lead, and their synchronized overlay in sequence."""

import argparse
from pathlib import Path
import subprocess
import tempfile

import numpy as np
import pretty_midi
import soundfile as sf

from evaluate_melody import midi_options, read_midi, read_reference


def clip(notes, start, end):
    midi = pretty_midi.PrettyMIDI(resolution=960)
    piano = pretty_midi.Instrument(program=0, name="Lead")
    midi.instruments.append(piano)
    for note in notes:
        if note.end > start and note.start < end:
            piano.notes.append(pretty_midi.Note(
                note.velocity, note.pitch, max(0, note.start - start), min(end, note.end) - start
            ))
    if not piano.notes:
        raise ValueError("No notes in this window. Check the instrument and time offset.")
    return midi


def render(midi, rate, frames, soundfont):
    with tempfile.TemporaryDirectory() as work:
        source = Path(work) / "lead.mid"
        wave = Path(work) / "lead.wav"
        midi.write(str(source))
        subprocess.run(["fluidsynth", "-ni", "-q", "-R", "0", "-C", "0", "-r", str(rate),
                        "-F", wave, soundfont, source], check=True)
        audio, _ = sf.read(wave, frames=frames, always_2d=True)
    return np.pad(audio.mean(axis=1), (0, frames - len(audio)))


def balance(audio, rate):
    peak = np.max(np.abs(audio))
    if peak == 0:
        raise ValueError("Silent preview. Check the source and selected time range.")
    scale = max(np.percentile(np.abs(audio), 98), peak / 8)
    fade = min(rate // 50, len(audio) // 2)
    if fade:
        audio[:fade] *= np.linspace(0, 1, fade)
        audio[-fade:] *= np.linspace(1, 0, fade)
    return audio / scale


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stem", type=Path)
    parser.add_argument("reference", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--midi", type=Path, help="Audition the exported MIDI instrument")
    mode.add_argument("--guide-midi", type=Path, help="Save the dry reference clip starting at zero")
    parser.add_argument("--start", type=float, help="Absolute source time in seconds")
    parser.add_argument("--end", type=float)
    parser.add_argument("--soundfont", type=Path, default=Path("/usr/share/sounds/sf2/default-GM.sf2"))
    parser.add_argument("--output", type=Path, required=True)
    midi_options(parser)
    args = parser.parse_args()
    inputs = [args.stem, args.reference, args.soundfont, args.midi]
    if args.output.suffix.lower() != ".wav" or any(
        path and path.resolve() == args.output.resolve() for path in inputs
    ):
        parser.error("Choose a separate .wav output file.")
    if args.guide_midi and (args.guide_midi.suffix.lower() != ".mid" or any(
        path and path.resolve() == args.guide_midi.resolve() for path in inputs
    )):
        parser.error("Choose a separate .mid guide file.")
    first, last, notes = read_reference(args.reference)
    start = first if args.start is None else args.start
    end = last if args.end is None else args.end
    with sf.SoundFile(args.stem) as source:
        rate = source.samplerate
        if not first <= start < end <= min(last, len(source) / rate):
            parser.error("Window must be inside both the reference and the stem.")
        source.seek(round(start * rate))
        voice = source.read(round(end * rate) - source.tell(), always_2d=True).mean(axis=1)
    if args.midi:
        notes = read_midi(args.midi, args.instrument, args.offset, start, end)
    midi = clip(notes, start, end)
    piano = render(midi, rate, len(voice), args.soundfont)
    voice = balance(voice, rate)
    piano = balance(piano, rate)
    gap = np.zeros(rate // 2)
    overlay = (voice + piano) / np.sqrt(2)
    result = np.concatenate((voice, gap, piano, gap, overlay))
    sf.write(args.output, result * (0.93 / np.max(np.abs(result))), rate)
    if args.guide_midi:
        midi.write(str(args.guide_midi))
    interval = len(voice) / rate + 0.5
    print(f"Stem at 0s, piano at {interval:.3f}s, overlay at {2 * interval:.3f}s")


if __name__ == "__main__":
    main()
