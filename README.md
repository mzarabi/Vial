<p align="center">
  <img src="Vial/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@1x.png" width="128" height="128" alt="Vial icon">
</p>

<h1 align="center">Vial</h1>

<p align="center">
  <strong>A quiet system monitor.</strong><br>
  Two glass tubes in your menu bar show your CPU and memory, and change color when your Mac needs attention. Click them to see why.
</p>

<p align="center">macOS 26+ · Apple Silicon · Swift &amp; SwiftUI · MIT</p>

---

Vial stays as quiet as every other menu bar icon until something is wrong. Then the tube in question turns orange or red, and one click shows what's behind it.

- **At a glance.** CPU and memory as liquid in two tubes, or with percentages or numbers if you prefer. Temperature and network speed are optional.
- **One click for the cause.** CPU, memory, network, temperature and disk on one screen, with the apps using the most. Click a card for graphs and details, and again to go back.
- **Yours to adjust.** Right-click the tubes to choose the menu bar style, alerts, colors and popover background.
- **Light and private.** Native Swift, no permissions, no network connections.

## Install

```sh
brew install --cask mzarabi/tap/vial
open -a Vial
```

Needs an Apple Silicon Mac with macOS 26 or later and [Homebrew](https://brew.sh). Update with `brew upgrade --cask vial`.

Vial is signed with a self-signed certificate and is **not notarized by Apple**, so Apple has not checked it for malware. Installing clears the macOS quarantine flag so it can open. Install it only if you trust the source.

## Build from source

Needs Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
make run     # build and launch
make test    # run the tests
make lint    # needs SwiftLint
```

`Vial.xcodeproj` is generated from `project.yml`. To sign with a stable certificate, so macOS remembers Open at login between builds, put `SIGN_IDENTITY = <certificate name>` in a `Local.mk` file.

## License

[MIT](LICENSE) © 2026 Marcus Zarabi
