# Mobileraker: guide for coding agents

Flutter app (Android, iOS) for 3D printers running Klipper + Moonraker. State management is Riverpod 3 with code
generation, models use freezed, local storage is Hive.

## Repo layout

| Path | Content |
|---|---|
| `lib/` | App: screens, dashboard cards, bottom sheets, routing |
| `common/` | Shared package: DTOs, repositories, services, theme, shared widgets |
| `test_support/` | Shared widget test harness (`pumpApp`, fixtures, fakes) |
| `../mobileraker_pro` | Supporter features, a separate repo used as a path dependency (see the README for the public stub) |
| `docs/` | Changelog, legal pages, FAQ and docs the code links to. No plans or todos |
| `agent-notes/` | Local, gitignored plans, todos and design references |

## Working files

- Plans, todos, analyses, mockups and logs go in `agent-notes/`, never in the repo root, `docs/` or `lib/`.
- If `agent-notes/README.md` exists, check it for earlier notes on the topic. Notes can be outdated; the code wins.
- Only rules that stay useful for every contributor belong in this file. This repo is public: no secrets, local
  addresses or personal details.

## Code generation

- `*.g.dart`, `*.freezed.dart` and `*.mocks.dart` are generated and gitignored. Never edit them.
- Run `flutter pub get`, then `flutter pub run build_runner build`, in each package you changed (root, `common`, pro).
- Don't use `--build-filter` after clearing `.dart_tool/build`: it deletes the other generated files.

## Riverpod

- Commands live in service classes, state lives in providers/notifiers. Don't remove services, and don't add
  `StreamController`-backed state to them.
- Combine providers with `ref.watch` in `build()` or an `async*` provider, not with rxdart.
- Put `ref.watch` calls at the top of `build()`, before any branch or `await`.
- After an `await`, check `ref.mounted` before using `ref` or `state`.
- Don't touch `ref` or `state` synchronously in `onAddListener`, `onResume`, `onDispose` or selectors. For
  `onAddListener`/`onResume`, wrap the body in `Future.microtask`.
- `select`/`selectAs` must return values with real equality (primitives, enums, freezed), not raw collections or closures.
- Widgets may watch providers directly; a page doesn't need one controller for everything.

## UI

- Use stock Material widgets and the shared components in `common/lib/ui/components/` before building custom ones.
- Shapes and colors come from the theme. No hardcoded corner radii.
- Pickers and menus are bottom sheets opened through `BottomSheetService`, not popup menus.
- Don't use an `IconButton` as `ListTile.leading` in card headers; it shifts the title compared to other cards.
- Keep `assets/translations/en.yaml` and `assets/translations/de.yaml` in sync: every new or changed key goes into
  both. The other languages come from Crowdin; never edit them.

## Compatibility

- Users run old Moonraker and Spoolman versions. Check API behavior against the tagged source, and gate newer features
  on the server version.

## Tests

- Run `flutter test` in each package you changed. The harness and conventions are in `docs/testing_plan.md`.
- Test files mirror `lib/`. Override public providers, not private controllers.
- Unit tests of JRPC-backed notifiers need `provideDummy<RpcResponse>(...)` in `setUpAll`. Keep auto-dispose providers
  alive with `container.listen`, and await `provider.future` again after an invalidation.
- Wait for the actual work (image decode, file IO), not for real-time delays.
- When a new test reveals an app bug, report it instead of fixing it silently.

## Formatting and commits

- Line width is 120: `dart format -l 120 <new files>`. Don't reformat whole existing files.
- Commit messages: `<type>(<scope>): <description>`, e.g. `fix(webcam): ...`.
- Commit only when asked, and with explicit paths (`git commit -- <paths>`): the index may hold unrelated staged work.
