# BetterFriendlist UI conventions

Use the [visual procedure](../.agents/skills/bfl-feature/references/visual-ui.md)
for capture and review. For Settings and editors follow the [window principles](../.agents/skills/bfl-feature/references/settings-windows.md).

## Before editing

Record the affected view, expected visible result, unaffected interactions and a fixture
that shows the problem. Use the same dimensions, scale, theme, language and sample data
before and after. Keep private captures out of the repo. When an assumption changes the
design, resolve it with the maintainer.

## Layout and interaction

- Follow the loaded TOC and XML for each flavor. Use existing constants, controls and native
  templates. Verify template anchors, insets, fonts and loaded Blizzard examples before
  overriding them. Forever uses the Mainline family with its own loading conditions.
- Reserve space for scrollbars, labels, icons and buttons. Preserve hit areas, keyboard and
  controller focus, row height, selection and scroll offsets when rows refresh or are reused.
  Clear stale scripts, attributes and content on recycled controls.
- Test the first and last row, empty data, offline and mixed lists, narrow windows, long
  localized strings and CJK text. On Classic also check button pools, offset calculations
  and the final scroll range. Compare hover, disabled, selected and pinned states.
- Follow the current theme owner. Inspect `Modules/ThemeManager.lua` and the affected
  built-in or external skin companion. Check background, text contrast, borders and
  anchors after changing themes. Keep the existing unified Settings sidebar.
- Use the existing localization and font helpers. Verify clipping, ellipses and tooltip
  anchors at two widths and a smaller UI scale. Protect native player links, whisper
  and right-click behavior in and out of combat.

## Handoff

Record distinct before and after captures and observed differences. Identify outstanding
checks by client, theme and input method. The maintainer performs in-game steps.
