# Hey Skydive for macOS

[Downloads](../README.md) · [Build from source](build.md) · [Windows guide](../Windows/README.md)

## Install

Use an Apple silicon Mac with macOS 14 or later, English (US) on-device speech recognition and the ChatGPT desktop app. Finish [setting up Skydive in ChatGPT](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows) first.

1. Follow the [Mac build steps](build.md#macos) to create the app.
2. Move **Hey Skydive.app** to Applications. If upgrading, finish or copy your draft before quitting the old copy. Run only one listener at a time.
3. Open **Hey Skydive** and look for the microphone in the menu bar. A fresh build is ad-hoc signed and has no Apple notarization. If macOS blocks it, review [Apple’s safety guidance](https://support.apple.com/en-us/102445). Keep system protections enabled.

## Test the wake phrase

Click **Test wake phrase**. Allow Microphone and Speech Recognition when prompted. Say **“Hey Skydive”** or **“Hey Sky”** and check the level meter and short transcript. The companion stops testing after a match or 15 seconds, clears the transcript and turns off its mic. Other apps with an active mic can still hear you.

The test needs no permission to control Skydive. To use voice and draft handoff, set up control below. To keep drafts local, skip control and use **Copy draft**.

## Allow Skydive control

On macOS 27.3 or later, use the [app-specific permission](https://support.apple.com/en-us/149699). Earlier versions use Accessibility or Device Control and Data Access. Follow the pane that **Open Settings** opens on your Mac.

1. Click **Open Settings** in Hey Skydive. In **Privacy & Security → System & App Protection Override**, click **+**.
2. Under **Recently Requested**, select **Hey Skydive**. If missing, use **Choose App…** and select your copy. If already listed, open its details.
3. Select **Choose Apps → Skydive**. Choose **Ask First** for prompts or **At Any Time** for ongoing access to Skydive alone. No system-wide control is required.
4. Return to Hey Skydive and click **Recheck**. Look for **Skydive control allowed**.

**Can’t find the right app?** Click **App paths**. The requester is Hey Skydive. The target is Skydive, usually at `~/.codex/skydive/Skydive.app`. Copy the path, press Shift–Command–G in the file chooser, paste it and press Return.

**Upgraded or moved the app?** The signing identity may have changed. If **Recheck** still fails, remove only the old Hey Skydive permission entry and select the current copy. Leave Skydive and ChatGPT entries in place.

## Start listening

Turn on **Wake microphone**. The waveform means the companion is listening. The slashed mic means it is off or paused. Click the menu bar icon to hide or show the panel. Right-click to toggle listening.

- **Start voice.** Say “Hey Skydive” and pause. Wait for Skydive’s own mic indicator before continuing. **Start Voice** also works manually with the wake mic off.
- **Prepare a draft.** Say “Hey Sky, turn my notes into a checklist” without pausing after the wake phrase. A pause of about half a second can switch to voice. Keep the request under 35 seconds. About 1.8 seconds of quiet finishes a draft. Review the text and press Return yourself.
- **Just open the panel.** Click **Open Skydive** or say “Skydive open panel” on its own. This requests the panel without starting voice or editing your draft. The button works with the wake mic off.

If Skydive is closed, version 1.11 sends `codex://skydive` to ChatGPT once. It waits up to 15 seconds for the app to appear and up to ten more for its Session controls. A running Skydive is reused. Voice and draft handoff require an idle session. If a draft cannot be placed in an empty, focused, writable composer, use **Copy draft**.

**End after task** is on by default. It adds the following instruction to drafts, including copies.

> Complete the requested task, then end this Skydive session. Do not wait for a follow-up.

Turn it off for just your words. For live voice, **Copy for Skydive Custom Instructions** lets you paste that sentence into ChatGPT’s global Skydive settings. The switch cannot change those settings or guarantee a stop.

## Voice shortcuts

Enable **Voice shortcuts** and say one phrase by itself, without “Hey”. Pause before and after. “Hey Skydive, mute” creates a draft. Nearby voices and speaker audio can trigger shortcuts, so switch them off when discussing the phrases.

| Phrase | Action |
| --- | --- |
| Skydive mute | Requests **Stop Voice** on a live task. The wake mic stays on. |
| Skydive resume | Requests **Start Voice** for an active task with voice off. |
| Skydive unmute | Presses an explicit **Unmute microphone** button once. Expand the Skydive text field if the button is hidden. |
| Skydive end call | Immediately requests **Stop Skydive** on an active task, including one with voice off. This can interrupt work. |
| End a call / End the call | During live voice, asks for “Skydive confirm” within ten seconds. Click **Cancel** or let the request expire to keep going. |
| Skydive open panel | Opens Skydive through ChatGPT if needed. |
| Skydive show controls | Opens Hey Skydive’s controls. |
| Skydive stop listening | Turns off the local wake mic. Use the switch or right-click the menu bar icon to resume. |

Only wake requests and the explicit panel shortcut can open Skydive by voice. Controls depend on English menu labels. The Session menu reports voice mode separately from the microphone button. A task with voice off can look like a muted call. Confirmation rechecks the process and live state, but cannot distinguish two tasks in the same process.

## Keep listening locally

**Keep listening locally** is optional and off by default. Enable it together with **Wake microphone**. The preference persists, and every launch still starts with the mic off.

- An input change, stopped engine, missing buffers for over four seconds, unavailable input, failed engine start or repeated speech errors can restart listening on the current default input. That may be a different microphone.
- A menu bar arrow indicates a pending retry. The panel shows the reason. Delays are 2, 4, 8, 16, 32, 60 and 60 seconds. A minute of arriving buffers resets the count. Interrupted phrases are lost. Completed drafts stay in memory.
- Turn off the wake mic or disable recovery during a retry to cancel. Lock, sleep and user switching stop listening and clear the draft. Recovery checks both permissions without prompting. Test mode never retries.

**If the mic seems muted**, watch the meter while speaking. Silent buffers alone never trigger recovery. Check the selected input and hardware mute switch. If the meter moves, check Skydive’s own mic. Recovery never unmutes Skydive or restarts a task.

**To silence both apps**, stop Skydive’s voice and check its mic, then turn off local listening. The local mic normally rearms two seconds after a handoff, even if the handoff failed.

## Privacy and updates

The companion keeps about 1.3 seconds of recent audio in a rolling memory buffer. [On-device Apple Speech](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition) can process longer utterances, including nearby conversation. Turning off listening discards the buffer. There is no cloud recognition fallback, audio file, transcript history or app-written activity log.

The last draft stays in memory until cleared, replaced, locked, put to sleep, switched to a different user or quit. Hiding the panel or turning off the mic keeps it available. Clearing it cannot remove copies from Skydive or the clipboard. macOS may retain diagnostics.

The app saves the three preference switches and optional update repository in UserDefaults. To check for updates, enter `RylanHiltz/hey-skydive` under **Updates** and choose **Save and check**. Clear the field and choose **Disable checks** to stop.

When configured, the companion checks [GitHub’s latest release](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) on panel load and every 24 hours. **Check now** runs a manual check. The request includes the repository name and no account token, recordings, transcripts, draft or session content. **New update available** opens the release page. You decide whether to download and install.
