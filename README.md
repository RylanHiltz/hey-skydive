<p align="center">
  <img src="docs/images/hey-skydive.svg" width="100%" alt="Hey Skydive. On-device speech, no saved recordings, no usage logs.">
</p>

<p align="center">
  Say <strong>“Hey Skydive”</strong> and pause for live voice, or keep talking to draft a request.
</p>

<p align="center">
  <a href="https://github.com/RylanHiltz/hey-skydive/archive/refs/heads/main.zip"><img src="docs/images/download-source.svg" width="240" alt="Download source ZIP"></a>
  &nbsp;
  <a href="docs/build.md#macos"><img src="docs/images/download-macOS.svg" width="196" alt="Mac setup"></a>
  &nbsp;
  <a href="docs/build.md#windows"><img src="docs/images/download-Windows.svg" width="196" alt="Windows setup"></a>
</p>

<p align="center">
  Apple silicon · macOS 14+ &nbsp;&nbsp;|&nbsp;&nbsp; Windows 11 preview · .NET Framework 4.8+
</p>

## Get started

Hey Skydive is an independent companion for [Skydive in ChatGPT](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows). Set up Skydive first, then extract the source ZIP and follow the setup guide for your computer. Both versions use US English speech recognition.

1. **Test your mic.** Choose **Test wake phrase** on the Mac menu bar or **Test locally** in the Windows tray. Say “Hey Skydive.” The 15-second test leaves the mic off and never opens Skydive.
2. **Choose how to send requests.** Allow control on [Mac](docs/macos.md#allow-skydive-control) or [Windows](Windows/README.md#first-use) to open voice or place drafts in Skydive. Leave control off to copy drafts yourself.
3. **Turn on the wake mic.** For voice, pause after the wake phrase and wait for Skydive’s mic indicator. For a draft, try “Hey Skydive, turn my meeting notes into a checklist.” Review it before sending.

<p align="center">
  <a href="docs/images/mac-listening.png"><img src="docs/images/mac-listening.png" width="37%" alt="Local listening and voice controls in light mode"></a>
  &nbsp;&nbsp;
  <a href="docs/images/mac-draft.png"><img src="docs/images/mac-draft.png" width="37%" alt="A sample request with copy and open controls in dark mode"></a>
</p>
<p align="center"><em>macOS 1.11 · Simulated input and a sample draft</em></p>

<details>
<summary><strong>Voice shortcuts</strong></summary>

Enable **Voice shortcuts** and say each phrase on its own.

| Say | What happens |
| --- | --- |
| “Skydive open panel” | Opens Skydive without requesting voice on Mac. |
| “Skydive mute” / “Skydive resume” | Stops or restarts voice in an active task. The local listener stays on. |
| “Skydive show controls” | Opens the companion panel. |
| “Skydive stop listening” | Turns off the wake mic and leaves Skydive’s voice session alone. |

On Mac, “Hey Sky” also works as a wake phrase. **End after task** adds an instruction to drafts by default. Turn it off for just your words.

</details>

## Privacy

Hey Skydive recognizes speech on your computer. It saves preferences and keeps the last draft in memory. It writes **no recordings, transcript history or usage logs**.

- **Nearby voices can trigger actions.** The companion doesn’t identify speakers.
- **Skydive has its own mic.** Live voice runs through Skydive. ChatGPT and the clipboard may retain text you hand off. Your operating system may keep diagnostics.
- **Optional features** include Mac update checks through GitHub and a Windows startup shortcut. Update checks send no speech or drafts. Windows remembers whether it showed the startup offer.

---

[Mac guide](docs/macos.md) · [Windows guide](Windows/README.md) · [Tests and benchmarks](docs/testing.md) · [Wake detector prototype](Prototype/Wake/README.md)
