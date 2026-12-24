# Hey Skydive for Windows · Preview 2

[Downloads](../README.md) · [Build from source](../docs/build.md) · [macOS guide](../docs/macos.md)

A portable Windows Forms desktop app for Windows 11 with .NET Framework 4.8 or newer, Microsoft’s US English desktop speech recognizer, and ChatGPT with Skydive set up. The application has no web view, package manager or cloud speech fallback. Starting at sign-in is optional. It is an unsigned preview. Keep Windows security protections enabled.

## First use

1. Follow the [build steps](../docs/build.md#windows) and save **HeySkydive.exe** to a folder you plan to keep. Start it as your normal user. No installer or administrator rights are needed. A slashed microphone appears in the taskbar notification area. If hidden under **^**, drag it beside the clock. Only the user can [promote a notification icon](https://learn.microsoft.com/en-us/windows/win32/shell/notification-area). Left-click toggles the panel. Right-click to control listening, test, or quit. Closing the panel keeps the app in the tray.
2. The wake mic starts **off**. Select **Mic privacy** to review Windows access. Windows manages the microphone and [desktop-app access](https://support.microsoft.com/en-us/windows/privacy/turn-on-app-permissions-for-your-microphone-in-windows). These choices can affect other desktop apps. The companion never changes those settings or stores a permission grant.
3. With other voice apps idle, click **Test locally** and say “Hey Skydive.” Amber means a 15-second local test. A match or timeout turns the mic off. Testing never sends a command or opens Skydive. If unavailable, check the default input and installed [US English desktop speech recognizer](https://learn.microsoft.com/en-us/dotnet/api/system.speech.recognition.speechrecognitionengine.installedrecognizers?view=netframework-4.8). The app does not install speech components.
4. In ChatGPT, finish [Skydive setup](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows). With Skydive open and idle, enable **Allow Skydive control** if you want automation. Click **Recheck** to inspect available controls without pressing them. Without this opt-in, recognition and drafts still work.
5. Optional for background opening. Match ChatGPT’s **Settings → Keyboard shortcuts → Open Skydive** chord in the panel. Right-click the field for presets, or press your chord in it. Backspace clears it. Supported chords use Space with Ctrl or Alt, or at least two modifiers with a letter or F1–F12. Use a unique shortcut. If it is wrong or has been reassigned, the active application could receive it. With no shortcut, the companion looks for a unique visible Skydive button in a ChatGPT window.
6. Choose **Turn wake mic on**. Teal means listening. A slash means off or temporarily paused. The local mic pauses for wake handoff and rearms about two seconds after it completes. Turn it off to cancel rearming. Lock, disconnect or suspend also turns listening off. Disabling local listening leaves Skydive itself alone.

## Start at sign-in (optional)

On the first manual launch of this version, the panel asks **Start Hey Skydive when you sign in?** Choose **Add startup shortcut** or **No thanks**. Declining or ignoring the offer leaves startup off. The companion records that it showed the offer in `%LOCALAPPDATA%\Hey Skydive\startup-offered.txt` so it can avoid asking again. You can revisit **Startup** in the panel or the tray menu.

If you opt in, the app adds one visible **Hey Skydive.lnk** to your account’s [Windows Startup folder](https://support.microsoft.com/en-us/windows/experience/startup-boot/configure-startup-applications-in-windows). It points to the current EXE with the argument `--startup`. Sign-in starts the tray icon with the panel hidden, the wake mic off and no Skydive action. It does not elevate privileges, install a service, schedule tasks or change registry settings.

To undo it, select **Startup → Remove shortcut**. You can also open `shell:startup` in File Explorer and remove the shortcut yourself. Windows Startup settings can override the shortcut. The companion never silently recreates it. Before moving or deleting the EXE, remove its shortcut. A different copy at another path will leave the old shortcut alone. For updates, quit the companion and replace the EXE in the same location.

Right-click the tray icon and choose **Privacy and data** for a summary of what stays local and when text can leave the app.

## What to say

| Phrase | Intended action |
| --- | --- |
| Hey Skydive | Open Skydive if needed and request Start Voice when available. Check Skydive’s mic indicator before talking. |
| Hey Skydive, write a prompt for Atlas | Keep the remainder of one final utterance as a local draft. Review before sending. |
| Skydive mute | Request Stop Voice on an active task. This does not verify microphone mute. |
| Skydive resume | Request Start Voice for an existing task with voice off. |
| Skydive unmute | Invoke Unmute microphone only. Leaves voice mode and the companion panel alone. |
| Skydive end call | Immediately request that Skydive end the active task. This can interrupt work. |
| End a call / End the call | Ask for confirmation during live voice. Say “Skydive confirm” within ten seconds, or cancel. |
| Skydive show controls | Open the tray panel. |
| Skydive stop listening | Disable the companion mic. Use the tray icon to resume. |

Shortcuts require a standalone final utterance. Use a pause before and after. Nearby people and speaker audio can trigger them. Recognition confidence is heuristic. Turn **Voice shortcuts** off to disable all action phrases while keeping wake detection. The test recognizes shortcuts even when they are disabled. The app has no speaker identification.

**End after task** defaults on. It appends “Complete the requested task, then end this Skydive session. Do not wait for a follow-up.” to new drafts. The Windows integration cannot set a per-session live voice instruction. **Copy default instruction** lets you paste it into Skydive’s global Custom instructions yourself. The local toggle cannot change that global setting or guarantee session termination.

## What is saved

The companion saves the control opt-in, opening shortcut, voice shortcuts switch and end-after-task switch in `%LOCALAPPDATA%\Hey Skydive\preferences.txt`. The file is per Windows user and survives replacing the EXE. Turning off control revokes the companion's authorization. Missing or invalid preferences start with control off. Windows enforces real access on each attempt. No administrator privilege or macOS certificate is needed.

The app writes no microphone audio, recognized text, drafts or usage logs to disk. Recognition runs locally through System.Speech. Only the last draft is kept for review until cleared, replaced or quit. A draft placed into Skydive or copied to the clipboard leaves the companion and can be retained there, including in Windows clipboard history. Windows diagnostics and Skydive retention are separate.

## Integration limits

Opening and listening are separate. The shortcut and sidebar are documented user controls. The English UI Automation labels are best-effort assumptions. Windows Skydive availability, window structure, process names and controls can vary. The app expects one visible window titled Skydive belonging to ChatGPT or Skydive. It looks for Start Voice, Stop Voice, Stop Skydive and explicit mic buttons. Stop alone also needs a voice or mic control. Duplicate, conflicting, inaccessible or missing buttons can prevent an action. A confirmation verifies the process, window and active voice again, but cannot distinguish two successive tasks in one window.

Only wake and draft requests can try to open Skydive. No action launches ChatGPT or clicks by screen coordinates. A draft can be placed in a focused, empty, writable edit control in the foreground Skydive window with no visible active task. It is never submitted. If placement is unavailable, use **Copy draft** and paste manually. Local recognition consumes CPU but makes no model requests. Opening Skydive voice can use its allowance.

## Build and verify

From this directory on Windows, run `build.cmd`. It uses the existing .NET Framework compiler and assemblies, runs the isolated rule tests, then builds `bin\HeySkydive.exe`. No downloads or installs are performed. If the required compiler or libraries are missing, the script stops. This build targets Any CPU and runs as the current user.

This preview was cross-compiled on macOS against Microsoft’s .NET Framework 4.8 reference assemblies. The rules test executable passed on the installed .NET runtime. The Windows build script, tray placement, recognition engine, microphone, real Startup shortcut, sign-in and Skydive automation still need a Windows machine for validation. The tests use a simulated shortcut store on macOS. On Windows, the test executable also creates and removes a native link in a temporary test directory, never in your Startup folder. The synthetic macOS wake benchmarks do not predict Windows recognition. For a safe first check, leave control off, use the local test, and verify a spoken draft. Restart the companion to check the switches. Use a disposable, idle Skydive session for any subsequent handoff checks.
