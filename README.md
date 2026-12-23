# Center Tweaks

Source code for the Center Tweaks Windows tweaking utility.

- `CenterTweaks.ps1`: the interface and every tweak
- `App.cs`: starts the script inside the app
- `Gate.cs`, `Lic.cs`: the key screen and key checks

## Not included
- The private signing key, the key secret and the KeyMaker tool.
- `Wub.exe` (Windows Update Blocker), a third-party program by Sordum that is bundled in the released exe.

Because these are left out, this code does not build an identical copy of the released exe.

## What it does on your PC
It changes Windows settings, and some tweaks ask for administrator rights.
The key check contacts GitHub to read the list of banned keys.

The app can read a signed update notice from the same GitHub gist and download a new version, checking its SHA-256 before installing. The speed test uses speed.cloudflare.com.
