# Tests and benchmarks

[Back to Hey Skydive](../README.md) · [Build from source](build.md) · [Experimental wake detector](../Prototype/Wake/README.md)

Run these commands from the repository root. The tables below describe particular historical builds and synthetic voices. They do not measure accuracy for version 1.11 or for your microphone.

## Run the macOS tests

```sh
Scripts/test.sh
Scripts/test-speech.sh
Scripts/test-phrases.sh
Scripts/shortcut-accuracy.sh
Scripts/test-boundaries.sh
Scripts/test-unmute.sh
Scripts/test-flow.sh
Scripts/benchmark.sh
```

`test.sh` checks scoped and legacy permission options, parsing, incremental results, timing, buffering, the gate, instruction composition and on-device configuration. The model and menu tests use fake microphone and Skydive objects to verify rearming, recovery backoff, permission loss, cancellation, actual command selection, stale confirmations and test isolation. The speech tests use the installed Samantha voice and Apple Speech to exercise quiet, immediate, standard, right-channel-only and faster 48 kHz audio, continuous requests with zero, 350 and 500 ms of added pause, speech without a wake phrase and two similar-sounding negative controls. The script also checks Daniel and Karen if available.

`test-phrases.sh` checks the eight spoken variants and six near misses. `test-flow.sh` replays a sequence of phrases into one listener and checks simulated menu presses, confirmation, panel display and shutdown. These tests use synthetic audio files without opening a live microphone or Skydive. The scripts store generated clips in `.build/`. The measurements and transcripts under `Tests/Results/` come from scripted speech, never from users.

For a manual smoke test, start with Skydive idle, speak the continuous example, verify the entire draft and discard it without sending. Repeat with the toggle off. Then use the wake phrase alone, check Skydive’s voice status and immediately use Stop. Confirm the companion re-arms and switch its mic off.

## Mic shortcut tests in 1.6

The disconnected test in `Scripts/test-unmute.sh` replayed three synthetic voices at different speeds. All six “Skydive unmute” utterances (alone and after conversation), three mute cases and three resume cases matched. Seven negative cases were ignored, including “Skydive on mute” for all three voices. An initial replay misheard “on mute”. The revised recognizer gives that non-command its own hint and checks the final unmute segment scores against a 0.65 threshold. This can trade some sensitivity for fewer accidental activations. Real voices may behave differently. See `Tests/Results/unmute-1.6.tsv` for the final replay.

## Shortcut recognition in 1.5

Three synthetic voices replayed the eight forms at 155, 175 or 200 words/min, with additional soft and noisy mute cases. Seven cases put a one-second gap between an unrelated sentence and a shortcut. Version 1.4 grouped the two utterances together. Version 1.5 heard each of those shortcuts separately. The listener never searches for just the last few words of a sentence.

| Replay | 1.4 | 1.5 |
| --- | ---: | ---: |
| All positive cases | 30/37 | 37/37 |
| Mute, all conditions | 9/12 | 12/12 |
| Resume, all conditions | 3/6 | 6/6 |
| Show controls, all conditions | 3/4 | 4/4 |
| False activations on near misses | 0/9 | 0/9 |
| Median callback latency for the 30 shared hits | 1,160 ms | 1,162 ms |

These results include the same synthetic clips under different conditions. They measure local recognition, not the behavior of a live microphone or the execution of a remote menu command. The isolated menu simulation verified the sequence Stop Voice, Start Voice and Stop Skydive. A separate 1.5 check rejected paused negation and quoting, a 400 ms gap, a longer sentence, and end/confirm after the short split. It accepted a standalone stop-listening command after conversation. See `Tests/Results/shortcuts-1.4.tsv` and `Tests/Results/shortcuts-1.5.tsv` for the synthetic results. Compare with `python3 Scripts/compare-accuracy.py Tests/Results/shortcuts-1.4.tsv Tests/Results/shortcuts-1.5.tsv`.

## Wake recognition in 1.4

The wake phrase still needs a whole-word “Hey Skydive” match. The detector now backs off amplification quickly on speech, then restores it gradually so the gaps between syllables stay quiet. It learns a steady background level from about 200 ms of similar audio. This runs during normal capture with no extra wait for a match. It leaves the system input level, Apple Speech language, wake phrase spelling rules, shortcut rules and pause thresholds unchanged.

### Replay results

Six installed synthetic voices (Samantha, Daniel, Karen, Moira, Tessa and Rishi) said the same wake phrase. Each condition used one clip per voice. The table counts only correct voice callbacks as hits. The times are medians for clips that **both** versions recognized, measured from the last speech sample above −54 dBFS in the clean source to the local callback.

| Condition | 1.3 hits | 1.4 hits | Matched clips | 1.3 median | 1.4 median |
| --- | ---: | ---: | ---: | ---: | ---: |
| Clean, 145 words/min | 6/6 | 6/6 | 6 | 1,003 ms | 978 ms |
| Clean, 205 words/min | 5/6 | 6/6 | 5 | 946 ms | 946 ms |
| Very quiet, 145 words/min | 6/6 | 6/6 | 6 | 834 ms | 943 ms |
| Fast with hiss, 205 words/min | 1/6 | 4/6 | 1 | 780 ms | 1,001 ms |
| Steady hum, 145 words/min | 5/6 | 6/6 | 5 | 4,561 ms | 934 ms |
| **Primary set** | **23/30** | **28/30** | **23** | **983 ms** | **946 ms** |
| Mixed noise, 175 words/min | 5/6 | 5/6 | 5 | 1,072 ms | 1,056 ms |
| **Combined** | **28/36** | **33/36** | **28** | **1,003 ms** | **948 ms** |

Neither version triggered on the 12 clean negative controls or the six replays in mixed noise. The three misses in 1.4 were two fast clips with hiss, transcribed as “Play skyline” and “FaceTime”, and one mixed-noise clip transcribed as “Play Skydive”. The last phrase is also an intentional negative control. The longest successful wake on 1.4 was a fast clip that 1.3 missed, at 1,914 ms. Very quiet speech had a slower median despite all six clips working. A sustained vowel can resemble steady noise, and a faint voice immediately after a loud sound can receive less boost. No new fuzzy matches or extra recognition passes were added.

These are small, controlled replays. They reuse the same voices across conditions and cannot predict an individual speaker’s success rate or false wakes per hour. They exclude the physical microphone, input routing, Skydive startup and all network time. For your own voice, **Test wake phrase** is available on demand. It leaves the mic off afterward.

### Reproduce the measurements

The harness feeds 2,048-sample buffers at 48 kHz in real time. It scales the speech and adds deterministic noise before processing. The soft condition uses 0.00032 RMS. The two noisy conditions use 0.014 speech RMS with uniform hiss (about 0.002 RMS) or a 110 Hz tone (0.006 peak) and light hiss. The main test gives each clip a 256 ms lead-in. The separate mixed-noise test uses 175 words/min, 1.408 seconds of lead-in, 0.012 speech RMS, a 160 Hz tone and hiss. It also repeats six similar phrases in that noise.

Run sequentially from this folder. The saved TSV columns are clip, condition, expected outcome, actual outcome, elapsed milliseconds (−1 if no callback), and last synthetic transcript. The comparison script rejects mismatched case lists. Use the same installed voices for a comparison. Starting in 1.7, “Hey Sky” expects voice instead of silence, so compare current runs against another run with the new expectations. The examples below compare the archived runs.

```sh
mkdir -p .build
Scripts/accuracy.sh Sources > .build/current.tsv
Scripts/accuracy.sh Sources mix > .build/current-mix.tsv
python3 Scripts/compare-accuracy.py Tests/Results/wake-1.3.tsv Tests/Results/wake-1.4.tsv
python3 Scripts/compare-accuracy.py Tests/Results/mix-1.3.tsv Tests/Results/mix-1.4.tsv
```

## Timing measurements

The benchmark plays no audible sound. It streams two synthetic “Hey Skydive” clips in 40 ms buffers to the local Apple recognizer. Each run alternates the standard 22.05 kHz clip and a faster 48 kHz clip three times. Latency starts at the last sample above −54 dBFS and ends at the companion’s voice callback. The tests use a monotonic clock and include recognition, the pause decision and local recognition-task cleanup. They exclude the physical mic, real audio engine shutdown, app activation, menu automation, network and Skydive's own startup.

| Version | Median | Range | Six individual measurements in ms |
| --- | ---: | ---: | --- |
| 1.1 | 2,137 ms | 2,106–2,174 ms | 2,106 · 2,168 · 2,106 · 2,174 · 2,106 · 2,169 |
| 1.2 | 862 ms | 826–929 ms | 835 · 929 · 829 · 889 · 826 · 929 |
| 1.3 | 878 ms | 825–929 ms | 830 · 889 · 866 · 929 · 825 · 929 |
| 1.4 | 877 ms | 826–889 ms | 866 · 889 · 828 · 889 · 826 · 889 |
| 1.5 | 877 ms | 826–890 ms | 866 · 889 · 826 · 890 · 826 · 889 |
| 1.6 | 857 ms | 826–889 ms | 826 · 887 · 827 · 888 · 826 · 889 |

The median reduction from 1.1 to 1.2 was 1,275 ms on this Mac. The shortcut build measured 16 ms above 1.2 with a similar range. Use `Scripts/benchmark.sh` to time the current source or pass the directory of another version’s Core.swift and Listener.swift. These are controlled replay results. Room noise, speaking rate, late corrections, other apps and device configuration all affect live timing.

For voice, the app can skip up to 180 ms more if Skydive reports itself active right away. The activation check uses a simulated readiness signal in tests. A nonactivating window can use the full grace period. The existing 850 ms verification delay starts after the Start Voice command has been pressed. It does not block sending that command. Draft completion still uses 1.8 seconds of quiet. Neither the microphone permission flow nor the two-second rearming delay changed.
