# LCFont — custom font for LiveContainer

A small LiveContainer tweak (dylib) that changes LiveContainer's UI font to
a font **you** add yourself from the Files app. No font is bundled.

## 1. Add your font file (Files app)

1. Open the **Files** app on your iPhone.
2. Go to **On My iPhone → LiveContainer** (this is LiveContainer's
   Documents folder).
3. Create a folder named **`Fonts`**.
4. Put your font file inside it, for example `Fonts/MyFont.ttf`.
   - Supported: **`.ttf`** and **`.otf`**.
   - If there are several font files, the **first one in alphabetical
     order** is used. Keep only the font you want in the folder.
   - Alternative: put a single file named **`LCFont.ttf`** (or
     `LCFont.otf`) directly in the LiveContainer folder instead.
5. Restart LiveContainer (close it fully from the app switcher, then open
   it again). The UI text should now use your font.

To change the font later, replace the file in `Fonts` and restart
LiveContainer. To go back to the normal font, delete the font file (or
disable the tweak) and restart.

> Tip: for bold text to look bold, use a font family that includes a bold
> weight, or a variable font. A single regular-weight font will still
> work — bold places just won't look much bolder. Arabic text needs a
> font that contains Arabic letters.

## 2. Build the dylib

You need a Mac in the cloud (same as your other projects) — the dylib
cannot be built on the iPhone itself.

**Option A — GitHub Actions (automatic):**

1. Create a new GitHub repository, e.g. `LCFont`.
2. Upload the **contents** of this project to the repository root
   (so `codemagic.yaml`, `Sources/`, `.github/` are at the top level).
3. The **Build dylib** workflow runs automatically on push to `main`.
4. Open the workflow run and download the **`LCFont_v1.0`** artifact.
   Inside it is `LCFont_v1.0.dylib`.

**Option B — Codemagic:**

1. Connect the same repository in Codemagic.
2. Run the **`build-dylib`** workflow.
3. Download `dist/LCFont_v1.0.dylib` from the build artifacts.

## 3. Install in LiveContainer

1. In LiveContainer, make sure **Settings → Load Tweaks to LiveContainer
   Itself** is **on** (needed so the tweak changes LiveContainer's own
   interface, not only guest apps).
2. Go to the **Tweaks** tab → **+** → **Import Tweak** and choose
   `LCFont_v1.0.dylib`.
3. Make sure the tweak is enabled, then fully close and reopen
   LiveContainer.

## Scope: guest apps

Imported as a global tweak, LCFont is also loaded into guest apps.
However, it only activates when it finds a font file in that process's
Documents folder. Your font sits in **LiveContainer's** Documents, which
guest apps do not see (each guest has its own container), so in practice
only LiveContainer's own interface changes and guest apps keep their
normal fonts.

If you ever *want* a guest app to use the font too, that app would need
the same `Fonts` folder inside its own container. If you want to be
extra safe, you can also put LCFont in an app-specific tweak folder
instead of the global Tweaks root.

## How it works

- On load, looks for the first `.ttf`/`.otf` in `Documents/Fonts/`
  (alphabetical), otherwise `Documents/LCFont.ttf` / `LCFont.otf`.
- Registers it with CoreText (`CTFontManagerRegisterFontsForURL`).
- Redirects `UIFont` system-font creation
  (`systemFontOfSize:`, `systemFontOfSize:weight:`,
  `boldSystemFontOfSize:`, `italicSystemFontOfSize:`,
  `monospacedDigitSystemFontOfSize:weight:`,
  `preferredFontForTextStyle:` and its trait-collection variant) to your
  font, preserving size and weight/bold/italic traits as closely as the
  family allows. SwiftUI text that uses the system font follows the same
  path. True monospaced text is left alone so code/numbers stay aligned.
- If no font file exists, or the font fails to load, the tweak does
  nothing and the system font is used. It never crashes the host over a
  font problem.

## Notes

- Requires iOS 16 or later, arm64.
- This is a personal tweak, not an official LiveContainer feature.
  Whether it looks right with your chosen font can only be judged on
  your iPhone.
