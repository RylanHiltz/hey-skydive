<p align="center">
  <img src="docs/images/hey-skydive.svg" width="100%" alt="Hey Skydive — voice shortcuts for Mac and Windows. On-device speech, no saved recordings, no usage logs.">
</p>

<p align="center">
  Say <strong>“Hey Skydive”</strong> and pause to start voice, or keep talking to draft a request you can review.
</p>

<p align="center">
  <a href="docs/build.md#macos"><img src="docs/images/download-macOS.svg" width="270" alt="Install on macOS from source"></a>
  &nbsp;
  <a href="docs/build.md#windows"><img src="docs/images/download-Windows.svg" width="270" alt="Install on Windows 11 from source"></a>
</p>

<p align="center">
  <a href="https://github.com/RylanHiltz/hey-skydive/archive/refs/heads/main.zip">Download source ZIP</a> ·
  <a href="docs/build.md">Build from source</a> ·
  <a href="#privacy">Privacy</a>
</p>

## Install

Hey Skydive is an independent menu bar and tray companion for [Skydive in ChatGPT](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows). Set up Skydive in the ChatGPT desktop app first. Both platforms use US English speech recognition and start with the wake mic **off**.

| Platform | Get started |
| --- | --- |
| [Mac setup](docs/macos.md) · Apple silicon, macOS 14+ | Run [the Mac build script](docs/build.md#macos), move **Hey Skydive.app** to Applications and open it. Click the menu bar mic, choose **Test wake phrase** and allow microphone and speech access. |
| [Windows setup](Windows/README.md) · Windows 11, .NET Framework 4.8+ | Run [the Windows build script](docs/build.md#windows), then open **HeySkydive.exe** as a normal user. Click the tray mic and choose **Test locally**. No installer required. |

The install buttons link to the build steps for each platform. Extract the source ZIP first, or use a local Git checkout.

## Try it

1. **Test locally.** Say “Hey Skydive” during the 15-second test. A match ends the test without opening Skydive, and the wake mic turns off.
2. **Allow control** if you want automatic voice or draft handoff. On Mac, use [Open Settings and Recheck](docs/macos.md#allow-skydive-control). On Windows, enable **Allow Skydive control** and [check the opening shortcut](Windows/README.md#first-use). You can also leave control off and copy drafts yourself.
3. **Turn on the wake mic** and try one of these phrases. Wait for Skydive’s own mic indicator before speaking in a live session.

| Say | What happens |
| --- | --- |
| **“Hey Skydive”** then pause | Requests live voice. On Mac, “Hey Sky” also works. |
| **“Hey Skydive, turn my meeting notes into a checklist”** in one breath | Prepares a draft. You review and send it yourself. |
| **“Skydive open panel”** | Opens Skydive without requesting voice on Mac. |
| **“Skydive mute”** / **“Skydive resume”** | Stops or restarts voice in the active task. The local listener stays on. |
| **“Skydive stop listening”** | Turns off the local wake mic. Skydive’s own voice session stays as it was. |

Say shortcuts on their own with **Voice shortcuts** enabled. **End after task** adds an instruction to new drafts by default. Turn it off for just your words.

<p align="center">
  <img src="docs/images/mac-listening.png" width="43%" alt="Light macOS panel with the wake mic enabled, input meter and local listening preferences">
  &nbsp;
  <img src="docs/images/mac-draft.png" width="43%" alt="Dark macOS panel showing a sample request with Clear, Copy draft and Open draft controls">
</p>
<p align="center"><em>The macOS 1.11 panel in light and dark mode, shown with simulated input and a sample draft.</em></p>

## Privacy

**Hey Skydive recognizes speech on your computer.** The companion writes no microphone recordings, transcript history or usage logs. It saves preferences and keeps the latest draft in memory. Windows also remembers whether it showed the startup offer.

- **Nearby voices can trigger actions.** There’s no speaker identification. Turn off the wake mic when you want local listening to stop.
- **Skydive has a separate microphone.** Live voice uses Skydive’s own processing. Text you copy or hand off can remain in the clipboard or ChatGPT. Your operating system may also keep diagnostics.
- **Optional Mac update checks** contact GitHub only after you configure a repository. They send no speech or drafts.

[Mac controls and recovery](docs/macos.md#keep-listening-locally) · [Windows shortcuts and startup](Windows/README.md) · [Tests and benchmarks](docs/testing.md) · [Experimental wake detector](Prototype/Wake/README.md)
