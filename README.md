# Hey Skydive

**Windows preview** · See [Windows setup, tray controls and build instructions](Windows/README.md). The Windows and macOS apps build separately.

## macOS

A native Swift menu-bar companion for Skydive on Apple silicon Macs. The panel launches with its mic off. The app uses no third-party packages, web view, remote model API, separate account or login item.

**Fresh checkout.** Run `Scripts/build.sh` from the repository root with the Swift command-line tools installed. Open the resulting `Hey Skydive.app`. A new checkout uses ad-hoc signing unless you provide a local signing identity. See [Rebuild and test](#rebuild-and-test) for signing and permission continuity.

**Existing local installation.** If you have a staged copy at `Next Launch/1.11/Hey Skydive.app`, finish using any in-memory draft before quitting the companion and opening the staged copy. Git excludes built apps and local signing files.

The [experimental wake detector](Prototype/Wake/README.md) includes a separate benchmark and runs independently of the app.

## Optional macOS updates

Open **Updates** in the companion and enter this project's public GitHub repository as `owner/repository`. Choose **Save and check**. The field starts blank unless the maintainer sets `GitHubRepository` in `Resources/Info.plist` before building. A saved preference overrides the bundled value. Clear the field and choose **Disable checks** to stop checking. A blank source makes no requests.

The companion checks [GitHub’s latest release endpoint](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) when the panel first loads and every 24 hours while running. **Check now** refreshes manually. Only the configured repository name is needed. Checks use an anonymous HTTPS request with no audio, transcript, draft or session data. No GitHub token is needed or supported.

Publish a stable GitHub Release marked latest with a numeric tag such as `v1.9` or `1.9.1` and attach the macOS build or provide build instructions. A tag alone is insufficient. Private repositories, drafts, prereleases, redirects and tags outside this format are unsupported. For a newer version, **New update available** opens that release on GitHub. You decide whether to download and install. The companion never downloads an app, replaces itself or restarts for an update. Finish or copy any in-memory draft before switching versions.

## First run

1. Finish Skydive setup in ChatGPT first. Check that Skydive’s **Session** menu offers **Start Voice**. Keep ChatGPT available. Skydive can be closed.
2. For automatic handoff, click **Open Settings** and follow the permission steps below. You can skip this and copy local drafts manually.
3. Switch on the microphone and allow Microphone and Speech Recognition. An installed English (US) on-device recognizer is required. The app stops if local recognition is unavailable. It never switches to a server recognizer.
4. Click the menu-bar mic to show or hide the panel. Right-click to toggle listening. A waveform means the companion is listening. A slashed mic means it is off or paused. Hiding the panel leaves listening unchanged. Lock, sleep or switching user disables listening. Turn it on again when ready.

## Open Skydive when it’s closed

Keep **Hey Skydive** running. With the wake mic on, say **“Hey Skydive”** and pause to request voice. For a draft, continue speaking after the wake phrase. If Skydive is closed, the companion sends the Skydive link to ChatGPT once and waits up to 15 seconds for Skydive to appear. It reuses a running Skydive. It then waits up to ten seconds for Session controls and checks for an idle task before proceeding. Keep only one Hey Skydive listener enabled so two versions cannot respond to the same phrase. Wait for Skydive’s own mic indicator before speaking a live request. Both actions require control access.

To just open the app, click **Open Skydive** or say **“Skydive open panel”** by itself with Voice shortcuts enabled. The button also works with the wake mic off. This sends a launch or reopen request without requesting voice, changing a draft or stopping local listening. With control already allowed and an idle session, it also requests **Show Composer** if available. If the panel stays hidden, use ChatGPT’s configured Skydive shortcut. Opening the app cannot complete sign-in, initial setup or a permission prompt.

## Keep listening locally

Turn on **Keep listening locally** and enable **Wake microphone**. The preference defaults to off and is remembered. Every launch still starts with the mic off. By default an input change or capture failure ends listening.

With recovery enabled, an input configuration change, stopped engine, missing buffers for over four seconds, unavailable input, engine start failure or three consecutive speech errors can restart the local listener. This can pick up a different default microphone. The menu-bar arrow means a retry is pending. Open the panel for the reason. The delays are 2, 4, 8, 16, 32, 60 and 60 seconds. A minute of arriving buffers resets the retry count. If retries run out, check the input and turn the wake mic on again. An interrupted phrase is discarded. The last completed draft stays intact.

Turning off the wake mic or disabling recovery during a retry cancels it. Test mode never retries. Lock, sleep and user switching still stop listening and clear the draft. Recovery checks both permissions without prompting and requires on-device speech. It cannot recover speech missed during a gap.

There is no two-hour shutdown timer in the companion. If it seems muted, check the local status and speak while watching the level meter. Silent buffers can indicate quiet, a muted device or the wrong input. Silence alone never triggers recovery. If the meter moves, check Skydive’s own microphone button separately. The Session menu reports voice mode and cannot establish why a mic is muted. Recovery never presses Unmute, starts voice, restarts a task or overrides a hardware or system mute.

## Allow control of Skydive on macOS 27.3

The permission has two sides. **Hey Skydive** requests access. **Skydive** is the only app it needs to control. The Accessibility page is reserved for apps with an Accessibility designation. [Apple describes the change in macOS 27.3](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes).

1. Click **Open Settings** in Hey Skydive. It requests access for Skydive’s bundle identifier and opens **Privacy & Security → System & App Protection Override**. Registration alone can be silent.
2. Click **+**. Under **Recently Requested**, choose **Hey Skydive**. If absent, use **Choose App…** and select the running copy of Hey Skydive.app. If already listed, open its details instead.
3. Choose **Choose Apps** and select **Skydive** alone. [Apple explains the options](https://support.apple.com/en-us/149699). **Ask First** lets you decide when prompted. **At Any Time** for Skydive lets the companion control that app without repeated prompts. There is no need to grant control of the entire Mac.
4. If a file chooser needs a path, click **App paths** in the companion. Copy the requester path for step 2 or the target path for step 3. In the chooser, press Shift–Command–G, paste the path and press Return. The target path uses the running Skydive app when available, otherwise the ChatGPT-managed copy at `~/.codex/skydive/Skydive.app` if installed.
5. Review any macOS confirmation yourself. **Open Settings** monitors for approval for up to 90 seconds. **Recheck** runs a fresh check without asking for a grant, briefly retries and shows a numbered result. Look for **Skydive control allowed**. Use **Open Settings** for an explicit request if you prefer Ask First. The companion microphone is independent of this permission.

### Moving from the old local builds

macOS stores access against the signed code. The previous ad-hoc builds had a different identity after code edits, even when their names and locations stayed the same. The certificate-signed build may need a one-time approval. If the old entry is still listed and **Recheck** continues to show unavailable, remove only the old **Hey Skydive** entry and add the current **Hey Skydive.app** as above. Keep the separate **Skydive** and **ChatGPT** entries intact. No system-wide control, certificate trust changes or privacy resets are needed.

The app asks for mic and speech access only when you choose to listen or test and macOS reports that permission has never been decided. It reads the current permissions on every launch. An old approval stored as an app preference could be wrong after revocation, so the app always uses the macOS result.

The app uses a targeted trust check on macOS 27.3 and newer. Earlier systems use their original Accessibility or Device Control and Data Access flow. Opening Settings or seeing an item under Recently Requested does not mean it has been granted access.

## Check the wake phrase without controlling Skydive

Click **Test wake phrase** and wait for **Testing locally**. Say “Hey Sky” or “Hey Skydive” once. Watch the mic level and the short live transcript. This test needs the companion’s Microphone and Speech Recognition permissions. It does not need permission to control Skydive. Test mode never sends a command, starts voice or stops a session. Other apps already using your microphone can still hear you.

The test finishes on a match or after 15 seconds and leaves the companion mic off. It clears the test transcript. For real use, turn **Wake microphone** on separately and look for **Listening locally**. **Start Voice** opens voice manually and doesn’t enable wake detection.

- If the meter never moves, check the selected input and hardware mute switch. No audio buffers for four seconds produces an explicit error.
- If words appear but no wake is detected, check what was transcribed. The matcher accepts “Hey Sky Dive” and “Hay Skydive” and keeps “Play Skydive” and “Hey Skydiver” excluded.
- **Wake phrase detected** confirms local recognition. If Skydive is already busy, the companion leaves the active task alone and explains why no new voice session opened. A missing control grant also has a separate message.

## Voice shortcuts

Turn on the wake mic and wait for **Listening locally**. **Voice shortcuts** is on by default and remembers your choice independently of wake detection. Click **Show phrases** for the list. Say one phrase by itself, without “Hey”, and give it a moment of quiet. The companion waits for a final transcript. **Test wake phrase** also checks these phrases without performing them.

After ordinary conversation, pause about one second before “Skydive mute”, “Skydive unmute”, “Skydive resume”, “Skydive show controls” or “Skydive stop listening”. Pause again for just over a second afterward. Version 1.5 separates a new onset after at least 0.90 seconds of continuous quiet from unrelated speech and keeps a short lead-in so the initial consonant survives. The shortcut must still match the entire final utterance. The detector avoids the shorter split after likely wake or command prefixes, negations and quotations. If you just mentioned Skydive, or want to end a task, allow about two seconds of quiet first. A short split cannot authorize ending or confirming a task.

| Say | Effect |
| --- | --- |
| “Skydive mute” | Presses **Stop Voice** during live voice. Leaves the local mic listening. |
| “Skydive unmute” | Presses the explicitly labeled **Unmute microphone** control once for an active Skydive task. Leaves the local mic and voice mode controls alone. |
| “Skydive resume” | Presses **Start Voice** only when a task is active with voice off. Idle Skydive stays idle. |
| “Skydive end call” | Immediately presses **Stop Skydive** for an active task, including one with voice off. This can interrupt work. Local wake stays on. |
| “End a call” or “End the call” | During live voice, opens a confirmation in the panel. Say **“Skydive confirm”** within 10 seconds to stop the task. Click **Cancel** or let it expire to keep going. |
| “Skydive open panel” | Opens Skydive without requesting voice. Allow about two seconds of quiet first. |
| “Skydive show controls” | Opens the companion panel. |
| “Skydive stop listening” | Turns off the companion mic only. Use the wake switch or right-click its menu-bar icon to resume. Voice commands cannot work while this mic is off. |

“Skydive mute” is a local **Stop Voice** request through the macOS Accessibility press action. It needs no assistant turn, mouse movement or keyboard input. The companion can verify a change in the Session menu. It cannot independently read or guarantee the microphone’s mute state from that menu. [OpenAI’s Skydive guide](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows) describes the mic icon in the expanded text field for mute and unmute, Command–D for changing modes and Stop to end the task. I found no documented external mute-only command. The companion never guesses which way a toggle would go.

**Unmute and resume leave the companion panel where it is.** To see the last result, open the panel yourself or say “Skydive show controls”. In 1.6, unmute checks for one enabled mic control in the running Skydive app’s windows, reads its label again before pressing and looks for the inverse label afterward. It does not open the composer, press Start Voice, switch modes, send keys, change the Mac input or retry a press. Missing, ambiguous, disabled or already-on controls cause no press. If unavailable, expand Skydive’s text field to expose the mic. If voice mode itself stopped, restarting it remains a separate action.

The installed app contains the text “Unmute microphone”. Whether it exposes a matching macOS Accessibility button in a particular state remains unverified on the live app. The app can only check the label and cannot independently verify audio capture. For safety, an uncertain final recognition, a competing mute interpretation or an absent confidence score can cause a miss. Speaker identity is not verified.

The top card and menu-bar icon track the **companion mic**. The **Skydive** row reads the separate voice and task controls when the panel opens, about every three seconds while visible, and on refresh. No shortcut changes the system mic or other apps. To silence both apps, first mute Skydive and check **Voice off**, then stop local listening.

Mute, unmute, resume and end use the existing control grant and English controls. They never launch Skydive. The companion checks for an available action, presses once and checks the result for up to 1.25 seconds. If it cannot verify the change, check Skydive directly. The UI exposes an active task and voice state, not a unique call ID. A text task with voice off can look like a muted call. Confirmation checks the same process and live voice again, but cannot distinguish a replacement task in that process between checks.

Shortcuts pause during wake capture, handoff and rearming. “Hey Skydive, mute” follows the ordinary draft path. A longer sentence or a partial phrase alone does not qualify. Pauses and recognition mistakes can still produce an exact match. There is no speaker identification. Nearby audio can trigger shortcuts, and a live Skydive mic can independently hear the words before it stops. Disable **Voice shortcuts** when discussing the phrases.

## Two ways to ask

“Hey Sky” and “Hey Skydive” work the same way. Say “Hey Sky” and pause for voice, or say “Hey Sky, write a summary” to draft “write a summary”. Voice shortcuts still use their original wording.

- **“Hey Skydive” then pause.** The companion counts the silence that passes during recognition. A bare wake normally needs 0.55 seconds of quiet and a stable match for 0.18 seconds. More sound after the match extends the quiet check to 0.80 seconds to let the next words decode. The companion then releases its mic and requests **Session → Start Voice**. Wait for Skydive’s mic indicator before continuing. If the command is unavailable, open Skydive with your configured ChatGPT shortcut (default Control–Space), then check its mic. Command–D toggles modes in Skydive.
- **“Hey Skydive, can you write this prompt for Atlas?”** Keep talking without waiting. A pause longer than about half a second can now switch to live voice sooner. If that happens, wait for the Skydive mic indicator before continuing. The same local recognition stream transcribes the request after the phrase. About 1.8 seconds of quiet ends the draft. Keep requests short (35 seconds after the wake match). Pauses, loud rooms and recognition errors can split or miss a request. Check names and the first words. If an empty focused Skydive editor is writable, the companion tries to place the draft there and verifies the value. Otherwise, use **Copy draft**, switch to typing in Skydive and paste. Review and press Return yourself. The companion never submits, relays audio or contacts an agent.

**End after task** starts on and persists across launches. It appends this text to drafts, including copies.

> Complete the requested task, then end this Skydive session. Do not wait for a follow-up.

Switch it off before the next request to omit that text. It cannot change a draft already handed to Skydive. For live voice, **Copy for Skydive Custom Instructions** copies the sentence. You can paste it into ChatGPT’s Skydive settings under Custom instructions. That setting is global and remains there until you edit it yourself, independently of the toggle. Nothing in this app edits your settings there.

## Limits and usage

The [OpenAI Skydive guide](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows) describes shortcuts, the voice control, custom instructions and Stop. I found no documented external API for a microphone stream, per-session voice prompt or completion notification. The companion uses macOS Accessibility on English Skydive controls. Menu labels and editor support can change. Version 1.11 opens `codex://skydive` explicitly through ChatGPT. Directly launching the bundled helper caused it to exit immediately on this Mac. The link can change with ChatGPT updates. Use the ChatGPT sidebar if it fails. The companion avoids starting over an active task when Stop is enabled.

- **Stop Skydive** requests the visible Stop command. Check Skydive itself. Instructions alone cannot guarantee termination. Use its own Stop if necessary. Minimizing or turning the companion mic off does not end a Skydive task.
- With wake listening enabled, the local mic rearms two seconds after a handoff finishes, even if Skydive is still busy or the handoff failed. The switch cancels rearming. The companion can hear nearby audio while Skydive is running.
- For short dispatches prefer one continuous request. Name the agent and outcome, specify whether to draft or send, and ask for a brief confirmation. Use Default model speed and stop live voice as soon as possible. Background Skydive listening counts toward usage even in silence.
- Idle local detection uses microphone power and CPU, especially with background sound. It does not call Skydive or consume OpenAI model tokens. This is an energy gate plus [on-device Apple Speech](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition), not a dedicated low-power keyword chip. Only enable it where others agree. Nearby people and speaker audio can trigger it.

## What happens to mic input

**Raw audio.** While enabled, the companion holds about 1.3 seconds of recent microphone audio in a rolling memory buffer. It streams audio to an on-device Apple Speech task when it detects sound. The task can process a longer stretch of speech than the buffer. Stopping the listener discards the buffer and cancels recognition. The companion has no microphone recording file, export path or audio history.

**Recognized words.** Finding phrases uses local speech-to-text, so nearby speech can be transcribed transiently even without a match. Unmatched speech is not added to a history. The shortcut boundary logic keeps a pause duration and a yes/no decision about the recent words. Test mode shows up to 90 recent characters and clears them when the test ends. A matched test can leave a status message naming the shortcut. A request after the wake phrase can become the in-memory **Last request**. Turning off the mic or hiding the panel leaves that draft available. Clear, replacement, lock, sleep, switching user or quitting removes it from the companion. Clearing here cannot retract text copied to the clipboard or placed in Skydive. Skydive can separately hear audio on its own mic.

**Preferences and diagnostics.** The companion persists three switches (`endAfterTask`, `localCommands` and `keepListening`) and the optional `releaseRepository` through UserDefaults at `~/Library/Preferences/local.rylan.HeySkydive.plist`. Defaults may be absent until changed. There is no app-written diagnostic log or per-activation record. Apple frameworks can produce diagnostics in the macOS unified log (Console). A local check of the preceding three hours found speech asset and invalidation events, with some fields redacted. I found no visible speech transcript in that check. The app does not control macOS diagnostic retention or guarantee what private framework, crash-report or system storage may contain.

**Development fixtures.** The scripts create synthetic audio files and synthetic recognizer output under `.build/`. Past test builds may remain under `$TMPDIR/hey-skydive.*/build/` until cleaned up. `Tests/Results/` retains synthetic replay measurements and transcripts with the project. These are generated from fixed test scripts and installed voices. The production app does not run those scripts, write those results or use them to train on your voice.

## Rebuild and test

Run from this directory with the existing Swift command-line tools. Quit Hey Skydive before rebuilding. The local build uses the dedicated **Hey Skydive Local Code Signing** identity from the login Keychain. The ignored file `.signing-identity` holds its public certificate fingerprint. Preserve the key and that file across updates. The build script skips unchanged builds and verifies identity continuity before replacing an existing certificate-signed copy. It refuses to silently downgrade to ad-hoc signing. This local certificate is for this Mac and provides no distribution or notarization guarantee. See [Apple’s guide to code identity](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

```sh
Scripts/build.sh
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

`test-phrases.sh` checks the eight spoken variants and six near misses. `test-flow.sh` replays a sequence of phrases into one listener and checks simulated menu presses, confirmation, panel display and shutdown. These tests use silent files, no live microphone and no Skydive connection.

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
