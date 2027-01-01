# A customizable terminal for Dynamic You

Keep Kitty, Zsh and Starship. Make one polished default, then let people change the parts they care about without rebuilding their setup.

## The first look

Start with **Verdant Studio**. Use the active Verdant forest background, warm white text, a sage directory and a quieter Git branch. Keep JetBrains Mono at 13 pt. Try 10 pt padding, a slim beam cursor and a flat bottom tab strip that disappears with one tab. Show elapsed time only for slow commands. Reserve strong color for errors, remote hosts and changes that need attention.

```text
  ~/git/dynamic_you  ⎇ main  +2                         4.2s
  ❯ git status --short
   M kitty/kitty.conf
   M zsh/zshrc

  ~/git/dynamic_you  ⎇ main  +2
  ❯ ▏
```

The mockup uses sample output. In a narrow split, drop timing first and shorten the path. Keep the last directory, any remote host and the failure indicator visible.

## Five phases

### 1. Make the baseline predictable

- Compare live settings against the installer templates. The live Zsh file initializes Starship twice. Kitty loads a legacy palette before the active preset, and Zsh can apply another color sequence at startup. Scope the fixes to Dynamic You and leave other desktop profiles independent.
- Keep the existing Neovim font customizer as the default font source. Give explicit personal overrides a clear reset path. Use the active preset for colors and keep personal settings outside generated files.
- Capture startup times and screenshots before changes. Save a restorable copy of each file being changed.

**Check** — Open a fresh window, split it and switch themes twice. Confirm one prompt initialization, matching colors, preserved font preferences and clean noninteractive output.

### 2. Polish Studio

Use a single desktop-matched style, with a two-line prompt that shortens automatically in narrow panes. Keep the current palette and Neovim font selection.

### 3. Edit Studio visually

Open **Settings → Look & Feel → Terminal**. Adjust the font size, padding, opacity, cursor shape, trail, tab placement and greeting. The preview changes immediately. **Apply** saves settings and requests a Kitty reload. **Undo** discards unsaved edits. **Reset** previews the defaults, including the font size managed by Neovim. Open a new terminal for greeting changes.

### 4. Project workspaces

In **Developer dashboard**, select a project and choose **Open workspace** for Neovim above a shell. Select **Editor + shell** to toggle a second shell for tests or logs. No project commands run automatically. **Open terminal** still opens just a shell.

The terminal icon beside the search field opens a persistent drop-down. It hides when focus moves away. Reopen it to continue in the same directory.

**Ctrl + Alt + Shift + C** copies the last command’s output in Kitty with shell integration. **Settings → Terminal → Background job alerts** enables notifications after 15 seconds for unfocused commands. Alerts show the exit code and omit the command text. SSH prompts retain the hostname even in narrow splits.

### 5. Installation and checks

Standard full installations default to Studio. The installer remembers the optional `--terminal keep` choice across upgrades. Existing Kitty directories, Zsh entry files and personal settings are preserved. Missing Zsh falls back to the login shell during a fresh configuration-only install.

Automated checks cover custom XDG paths, repeat updates, rollback, invalid settings, prompt width, remote hostnames and palette changes. Offscreen keyboard checks cover Tab, arrow adjustment and Enter on Undo at 100% and 125%. Confirm the drop-down, clipboard, compositor blur and job notifications inside Hyprland.

## Extra ideas to try after the basics

- **Greeting gallery** — Pick a favorite Krabby character, rotate a curated set, or display one line of system information. Suppress art in splits and small windows.
- **Presentation mode** — Temporarily enlarge text, hide sensitive path segments in the prompt and silence job notifications. Command output remains visible.
- **Prompt builder** — Reorder directory, branch, environment, duration and exit code. Preview each change with realistic sample output.
- **Palette workbench** — Compare all 16 ANSI colors against sample diffs, warnings and selected text before saving.
- **Project accents** — Give each repository a tab accent and short label so similar terminal windows are easy to distinguish.

### Phase 1 implementation

- Kitty reads appearance and interaction settings from `kitty/dynamic-you/`, the Neovim font picker from `kitty/font.conf` and colors from `active-theme/kitty-colors.conf`. Put personal overrides in `kitty/local.conf` under your XDG config directory. Comment out an override to reset it.
- The interactive Zsh loader reads editing, commands and prompt modules from `zsh/dynamic-you/`, followed by optional `zsh/local.zsh`, the greeting and plugins. Keep personal aliases in the local file. Set `DY_GREETING=off` there to skip the greeting or remove the line to restore automatic mode.
- Open a new terminal to check changes. Automatic mode skips repeated greetings in nested shells in the same Kitty pane, SSH sessions and scripted commands. Existing sessions can finish their work.
- Fresh full installs include the modules. Existing app configurations and separate-session installs are preserved. Run `python3 -B -m unittest discover -s tests -p test_terminal.py` for isolated startup and theme tests.
