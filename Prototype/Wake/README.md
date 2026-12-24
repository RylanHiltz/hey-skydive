# Hey Skydive local wake detector

**Research prototype only. Keep the current listener for live use.** The strongest experimental setting caught six standalone wakes that Apple Speech missed and lost two it caught. It falsely woke five times and missed all three requests spoken in one breath. No app target imports this directory.

## Results

Counts use identical evaluation audio. The softened subset is included in standalone wakes. Lower is better for false wakes. The two settings for each detector are listed in thresholds.tsv.

| Detector | Standalone / 21 | Softened / 6 | False wakes / 69 | Inline / 3 |
| --- | ---: | ---: | ---: | ---: |
| Current 1.4 with Apple Speech | 14 | 2 | 0 | 2 |
| Generic, threshold 0.24 | 0 | 0 | 0 | 0 |
| Generic, 0.18 | 11 | 4 | 22 | 0 |
| One personal example, 0.40 | 14 | 4 | 24 | 0 |
| One personal example, 0.36 | 19 | 4 | 32 | 0 |
| Personal with six counterexamples, 0.06 | 4 | 2 | 0 | 0 |
| Personal with six counterexamples, 0.02 | **18** | **4** | **5** | 0 |

On the 12 standalone clips caught by both 1.4 and the last row, median time from speech end to local callback was **911 ms versus 259.5 ms**. Across all their respective hits, medians were 928.5 ms and 268 ms. Timings exclude microphone hardware, enrollment, app startup and handoff. The prototype has a shorter silence check and skips transcription. This comparison measures the whole decision, so the timing difference includes the shorter wait.

The five false wakes at 0.02 were “Hey side eye” twice, “Skydive” twice with softened consonants and hiss, and “Okay Skydive” once. The misses were Samantha with fan noise and Tessa and Karen with softened consonants and hiss. Two extra successful softened clips came from the quiet condition. Both detectors got just **one of three** softened clips with hiss.

The inline prompt was “Hey Skydive, write a prompt for Atlas.” Apple Speech issued two draft callbacks, one with an incorrect name. The prototype can only emit a wake. Its endpoint and maximum duration rules rejected all three continuous requests. Counting “Skydive mute” as a wake would also be wrong. The Apple harness records the matching shortcut callback and performs no action.

## Implementation

Keyword.swift consumes 48 kHz mono Float samples in memory with Swift and Accelerate. It estimates background sound over 16 frames at startup, groups speech using band energy, then waits for 240 ms of quiet. It ignores segments shorter than 380 ms or exceeding about 1.66 seconds before the final pause. It computes 24 mel-spaced spectral bands with a Hann window, reduces level differences, and compares sequences using time-constrained dynamic time warping. The score is the smaller of the absolute match allowance and the advantage over the closest rejection example. The input buffer, current features and templates live in memory. There is no speech transcription, mic, network, app control or system preference code in the detector.

The generic detector used Daniel and Rishi templates, with four Daniel counterexamples. Moira was used for development. The evaluation voices were Samantha, Tessa and Karen. For personal tests each simulated user supplied one separate 145 wpm wake, augmented with softer consonants and noise. The last two rows also used that speaker's separate slower readings of “Hey skydiver”, “Play Skydive”, “Hey Sky Drive”, “They skydive”, “Hey Sky” and “Hey skydiving”. The six phrases overlap the test vocabulary by design. The audio does not overlap. No real user enrolled.

The test is exploratory. The counterexample approach was developed after seeing the first detector's errors. Thresholds were chosen using the development voice before evaluating each variant. The few repeated synthetic voices and enriched near misses cannot estimate false wakes per hour, speaker generalization, or real microphone accuracy. A steady hiss test alone says little about background conversation. The personal settings assume known enrollment, without speaker verification.

## Measurement details

- The baseline source snapshots in Reference match the archived 1.4 build ID dfccdf1ede5bf03c6058ae3cc6f7b48efa2ff23773561548421f2fd09f2d5c79. Only the listener and core were linked into the offline Apple runner. It called the production processing path without starting microphone capture. The measurement used the existing 1.4 replay harness. Baseline.swift factors the same signal generator into Signal.swift for reruns. A three-file smoke test confirmed voice, draft and ignore callbacks with that runner.
- The baseline processed 96 cases. Three slow enrollment clips were excluded from every comparison, leaving 93. Each voice contributed seven standalone conditions, 23 negatives and one continuous request. The set repeats the same speech under different signal conditions. Playback is silent. Clips are independent, each starting with 256 ms of background sound.
- The standalone set used normal speech at 175 and 205 requested wpm, very low volume, softened consonants with and without hiss, fast speech with fan hum and fast speech with hiss. Softening attenuates high-frequency-rich 10 ms portions to 16% amplitude. This approximates one aspect of reduced articulation. It does not model natural coarticulation or a specific person's voice.
- Both runners feed 2,048-sample chunks. The time origin is the last clean source sample above 0.002 absolute amplitude. The detector gets no endpoint metadata. Apple was paced in real time. Initial Swift sweeps use audio time plus final processing time. The personal 0.40 and counterexample 0.02 hits were replayed on the wall clock for the reported comparison. Results files contain only synthetic clip ID, profile, expected callback, observed callback and milliseconds. A negative time of −1 means no event. The report uses paced timings where available.
- Tests verified chunk-size independence, consecutive segments, recovery after an overlong sound, a minute of synthetic hiss and identical classifications after a rebuild. The detector and Apple runner have separate executables. No live audio was recorded or played.

## Reproduction

From this directory, run `bash run.sh` to summarize saved results with Python 3. This is the default and runs no audio code. To regenerate synthetic fixtures, the optional modes use installed Swift command line tools, Python 3, macOS say and afconvert, and the six listed voices. They create a fresh temporary directory and print its path. No package manager is needed.

- `bash run.sh --detector` builds and benchmarks the prototype, then compares with the saved Apple baseline. Different installed voices or OS versions may change the generated audio.
- `bash run.sh --benchmark` also rebuilds the archived offline Apple runner and uses the on-device US English recognizer for a fresh comparison. This requires local Speech availability. The script never launches either app.

A next experiment should use independent, consented natural speech and long stretches of conversational negatives. Test a streaming detector that can recognize a prefix while preserving the audio needed for an immediate request. Keep actual session actions disconnected until it reliably rejects near misses.
