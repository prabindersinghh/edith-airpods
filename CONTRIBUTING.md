# Contributing to EDITH

Thank you for your interest in contributing to EDITH. Contributions of every kind are welcome,
and iOS experience is not required for many of them.

## Ways to help

- **Report a bug.** Use the [bug report form](../../issues/new/choose). Tell us your iPhone,
  your AirPods model, your iOS version, what you said and what EDITH did.
- **Suggest a feature.** Use the [feature request form](../../issues/new/choose). The best
  requests describe the moment you wished EDITH could help.
- **Improve the docs.** The README, the [Feature Reference](docs/FEATURES.md) and the guides in
  `desk/` and `eval/`.
- **Write code.** Fixes, tests, new router phrases, new languages, new features.

If you're planning something bigger than a small fix, please open an issue first so we can agree
on the approach before significant work begins.

## Setting up

You don't need a Mac. GitHub Actions builds every pull request that touches `ios/`.

1. Fork the repository, enable workflows in your fork's **Actions** tab, and create a branch: `git checkout -b fix/posture-false-alarm`.
2. Make your change.
3. Push to your fork and open a pull request. The **EDITH unsigned IPA** workflow runs the unit
   tests and builds the app. You can download the IPA from the run and install it with
   [Sideloadly](https://sideloadly.io) to try your change on a phone.

If you have a Mac with Xcode 26:

```sh
brew install xcodegen
cd ios
xcodegen
open EDITH.xcodeproj
```

`ios/Core` (EdithCore) is plain Swift with no UI, so it's the easiest place to add tests.

## Where things live

```
ios/App/      screens, features, services and the agent
ios/Core/     routing, gestures and speech metrics, with unit tests
desk/         the laptop companion (see desk/README.md)
eval/         scoring scripts for the published benchmark results
docs/         the feature reference and README images
```

## Pull request checklist

- Keep each pull request focused on one change.
- Add or update tests when you change behaviour in `ios/Core`.
- Make sure the build is green.
- Describe what you changed and how you tested it. A short screen recording helps a lot for UI
  changes.
- Don't commit secrets, API keys, personal data or model weights.

## Style

- Follow the style of the code around you. Swift uses 4-space indentation.
- Prefer Apple's system components and colours so the app feels at home on iOS.
- Write user-facing text the way you'd say it out loud: short, plain and friendly.
- Anything that sends, deletes or changes something outside the phone must ask for confirmation
  first. This rule isn't negotiable.

## Privacy first

EDITH runs on the device and never stores audio. New features should keep it that way. If a
feature needs the network, say so clearly in the pull request and in the app.

## Licence

By contributing, you agree that your contributions are licensed under the
[Apache 2.0 License](LICENSE), the same licence as the project.

## Code of Conduct

Everyone taking part in this project is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

