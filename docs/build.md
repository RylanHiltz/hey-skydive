# Build Hey Skydive

[Project overview](../README.md) · [macOS guide](macos.md) · [Windows guide](../Windows/README.md) · [Tests and benchmarks](testing.md)

## macOS

On Apple silicon, install the Xcode command line tools and use a fresh checkout. The app targets macOS 14 or later. Run these commands from the repository root.

```sh
Scripts/test.sh
Scripts/build.sh
```

The build creates **Hey Skydive.app** in the project folder. Move it to Applications and open it. Before rebuilding in the same folder, save any draft and quit that copy. The build script can replace an existing bundle there.

A clean checkout uses ad-hoc signing. A developer who wants a stable local signing identity can place their own signing certificate’s 40-character SHA-1 fingerprint in the ignored file `.signing-identity`. The private key stays in Keychain. The script checks signature continuity and refuses to silently downgrade a certificate-signed build. Changing signing identities can require new macOS approvals. Local signing does not provide Apple notarization.

## Windows

On Windows 11, run these commands in Command Prompt from the repository root.

```bat
cd Windows
build.cmd
```

The script compiles and runs the isolated checks, then produces **Windows\\bin\\HeySkydive.exe**. It uses the .NET Framework compiler and locally installed assemblies. If the compiler or references are missing, install the .NET Framework 4.8 developer tools before trying again. See [Windows requirements and test coverage](../Windows/README.md#build-and-verify).

## Release files

The README uses [GitHub’s latest release links](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases). Keep the following names on each stable release, even when just one platform changes.

| File | Contents |
| --- | --- |
| `Hey-Skydive-macOS-arm64.zip` | Apple silicon app bundle with executable permissions preserved |
| `HeySkydive.exe` | Portable Windows application |
| `SHA256SUMS.txt` | SHA-256 digests for both downloads |

Use a numeric macOS tag such as `v1.11` for the update checker. Record the independent Windows version in the release notes. Check the signing status and verify each downloaded file before announcing a release. Keep signing files, private keys, test audio and local settings out of the release.
