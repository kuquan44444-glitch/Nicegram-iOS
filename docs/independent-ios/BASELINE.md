# Independent iOS branch: baseline and current work

Date: 2026-12-23.
Base: master at 685332a0180955f6badf086cc4a3caf8974803bd (2.6.9 build 736).
Working branch: upgrade/vi-en-independent. Master is not changed.

## Dependency evidence (git tree at base)

| Path | Pinned gitlink | Status |
|---|---|---|
| packages/nicegram-assistant-ios | 55c2505cead6e4294ccb6532ea4183f56c2d3b17 | Gitlink only; .gitmodules references private Bitbucket SSH. No source in this fork. |
| submodules/TgVoipWebrtc/tgcalls | b63b19e0807cd89ce017491afb91e7124afe5c4b | Gitlink only; .gitmodules references private Bitbucket SSH. |
| third-party/webrtc/webrtc | 1901556e170be61106741d3fd94bc844158ea5b9 | Fork-specific gitlink. Verify availability/permissions and build before recording changes. |

Root Package.swift requires the missing assistant package. versions.json pins Xcode 27.1, macOS 27 and Bazel 9.2.0 (hash-pinned). This environment is Linux, not a Mac or real iPhone, no Swift compiler/Xcode. The initial work is source/resource changes and static tests, not a signed IPA or verified iOS build. No attempt to access private upstream repositories, their secrets or the private localization service. No existing Nicegram service entitlement or Telegram authentication/premium state is altered. Source/license inventory must be completed before distribution.

## Scope delivered in this change

- Legacy locale mapping: vi-raw and regional codes resolve to resource bundles; other existing locales retained. When the provider has no language identifier, follow the device's supported preferences. Existing explicitly selected languages remain first priority.
- 114 Vietnamese legacy wording revisions; one missing generic error key added in all 14 existing legacy language bundles (187 keys in each). Correct error lookup via NGStrings.
- Vietnamese Settings.bundle (6 strings), 13 permission strings covering the main target and permission keys in the EN file, 5 Siri intent examples, 15 welcome/VoiceOver strings. These only add localized resources; they do not change permission requests or grant access.
- Welcome language based on the device language for new users without a stored language. Invokes the existing Telegram language pack flow (vi-raw); a failed/slow optional default pack will not block the normal login flow. Existing selected language wins when adding accounts; manual selection remains.
- Native Telegram's existing group-call title/pluralized participant text is used for recording names. No change to call recording behavior, permissions or access controls.
- All changes are scoped to locale/resource files, the welcome UI language-selection flow, and display strings only.

## Reproduction and tests

Run `python3 tools/independent-ios/check_localizations.py`. Seven static checks passed on Linux, including 14-locale key parity, VI/EN placeholders, root Settings keys, all app usage-description keys, intent examples and welcome resources. Swift and Objective-C parse check passed for all five changed source files using a syntax parser. These do not establish type checking, resource bundling, server language-pack availability or device behavior.

Before merge or distribution: clean macOS build with dependencies available; verify welcome offline/online, actual vi-raw pack and fallback, change language manually, multiple account login, permissions, accessibility, group-call display, and the complete feature matrix. Keep normal Telegram login, OTP, 2FA and real Premium entitlements intact.

## Remaining tasks and release blockers

- Establish lawful access to complete dependency graph or use a buildable Telegram upstream and independently recreate authorized local utilities. No fake assistant modules or blanket changes to paid-service access.
- Full persistent "System / Tiếng Việt / English" choice following subsequent iOS language changes and synchronization between core Telegram and additional assistant resource layers. Current change makes the *initial* default follow the device while preserving stored choices. It is not a complete system-language setting.
- Inventory all assistant Feat* strings, extensions and their real functionality. Proprietary implementations cannot be tested from the fork's gitlinks alone.
- Build-independent replacement features (local preferences, private notes, keywords, speech, authorized provider integrations), and remove Nicegram-specific commercial routes only in a verified independent shell; do not impersonate purchase/login or use Nicegram's paid services without authorization.
- No release until an actual build and end-to-end regression passes. Private original dataroom is outside this fork and not used.
