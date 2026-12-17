# SYNQ — Flutter design references

Extract the ZIP into the **synq** project root (the folder containing pubspec.yaml).
The ZIP creates one folder named `synq-design-references` and does not replace any Flutter files.

Open `synq-design-references/index.html` in a browser. Every screen is a standalone HTML document with inline CSS and no external dependencies. Take a screenshot of the light or dark preview to attach as an optional Kiro image reference. The reference frame is 390 × 844 CSS pixels. The theme toggle on each page changes the browser preview, not Flutter preferences.

## Sprint order

- Sprint 2: 01-splash.html
- Sprint 3: 02-onboarding.html
- Sprint 4: 03-profile-setup.html
- Sprint 5: 04-home-chats.html
- Sprint 6: 05-nearby-devices.html
- Sprint 7: 06-individual-chat.html
- Sprint 8: 07-attachment-menu.html
- Sprint 9: 08-file-selection.html
- Sprint 10: 09-forward-to.html
- Sprint 11: 10-chat-information.html
- Sprint 12: 11-settings.html

## Implementation notes
- Build native Flutter widgets, not a WebView.
- Reuse AppTheme and ThemeSettings already implemented. Keep colors configurable.
- SYNQ defaults: Platinum #EBEBEB, Graphite #363132, Golden Glow #BDBF09, Chocolate #D96C06. Use dark text on golden buttons and readable theme-dependent foregrounds.
- The flat Wi-Fi mark is a proposed reference, not a replacement of the current asset. Confirm the final logo separately.
- Settings includes an Appearance / Customize colors entry. Final accessibility palettes and controls are deferred until research is provided.
- Important statuses use text and symbols, not colors alone. In File Selection and Forward To, checked controls mark selections; unavailable recipients are visually disabled.
- File history, progress, download, retry/cancel and forwarding belong inside chats; no file manager or transfer dashboard.
- The example data, buttons and transfer indicators are visual mockups. No LAN/file-transfer functionality or permanent preference storage is included in the HTML.
- Implement one screen at a time, then run flutter analyze, flutter test and inspect the layout on a device before progressing.
