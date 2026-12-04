# Mobile App Size and Performance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cut the Android download size of the AskMedi Flutter app by more than half and stop the idle screen from re-rendering every blur at full frame rate.

**Architecture:** Size comes from build configuration only (compressed native libraries, one APK per CPU, obfuscated Dart with symbols kept outside the APK). Performance comes from two widget changes: the drifting backdrop is driven by a slow timer instead of a vsync ticker, and the chat screen's glass panes share one backdrop snapshot.

**Tech Stack:** Flutter 3.50.1, Dart 3.14, Android Gradle (Kotlin DSL), F-Droid build recipe.

**Spec:** the user's request "optimize mobile app and reduce size" plus the measurements below.

Baseline (from `mobile/build/app/outputs/flutter-apk/app-release.apk`, 2026-12-03):
- Universal release APK: 51.1 MB. Native libs are `Stored` (uncompressed): libflutter.so 8.5 to 12.5 MB per ABI, libapp.so 5.6 to 6.2 MB per ABI, three ABIs.
- R8 minify and resource shrinking already run (Flutter Gradle plugin turns them on for release). classes.dex is 0.6 MB. Fonts total 0.27 MB. Neither is worth touching.
- `LiquidBackdrop` runs an `AnimationController` forever, so every vsync repaints the full-screen gradient and every `BackdropFilter` (24 sigma blur) above it re-rasterises, even when the user is only reading.

## Global Constraints

- No new dependencies.
- Reduced motion (`MediaQuery.maybeDisableAnimationsOf`) must keep the backdrop still at phase `0.18`, as today.
- Drift period stays `Motion.drift` (36 s); the look of the backdrop must not change beyond imperceptible step size.
- F-Droid recipe must stay buildable with `flutter@3.50.1` and `ndk: 28.2.13676358`.
- Commits: conventional style, no attribution trailer lines (user rule). Commit every change and push.

## Review Focus

1. App sent to background and back: drift must stop while paused and resume without a jump back to phase 0.
2. A page pushed over the chat (history, settings): the covered page's backdrop must stop (TickerMode disabled).
3. Reduced motion toggled while the app runs: drift stops at once and restarts when turned off.
4. Two glass panes overlapping across routes (a bottom sheet over the top bar): the sheet must still blur what is under it, so the shared group is scoped to the chat page, not the whole app.
5. F-Droid update checker: per-ABI version codes (1000/2000/4000 + base) must be derived from `pubspec.yaml` by `VercodeOperation`, and `CurrentVersionCode` must be the highest of them.

---

### Task 1: Timer-driven backdrop drift

**Files:**
- Modify: `mobile/lib/ui/backdrop.dart`
- Test: `mobile/test/backdrop_test.dart` (create)

**Interfaces:**
- Produces: `LiquidBackdrop({Key? key, required Widget child})` unchanged. New `const Duration driftFrame = Duration(milliseconds: 80)` exported from `backdrop.dart` (about 12 updates a second).

- [ ] **Step 1: Write the failing tests** in `mobile/test/backdrop_test.dart`:
  - `idle backdrop does not ask for a frame every vsync`: pump `MaterialApp(home: LiquidBackdrop(child: SizedBox()))`, `pump()` once more, then `expect(tester.binding.hasScheduledFrame, isFalse)`; after `tester.pump(driftFrame)` expect `hasScheduledFrame` false again (the timer fired and its frame was drawn).
  - `reduced motion keeps the backdrop still`: wrap in `MediaQuery(data: MediaQueryData(disableAnimations: true))`, pump `driftFrame * 5`, expect no pending timers (`tester.binding.hasScheduledFrame` false and no exception from pending-timer check at teardown).
  - `paused app stops the drift`: `tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused)`, pump `driftFrame * 3`, expect `hasScheduledFrame` false; then `resumed` and pump `driftFrame`; test passes teardown with no leaked timers after the widget is removed.
- [ ] **Step 2: Run** `cd mobile && flutter test test/backdrop_test.dart`. Expected: first test FAILS (`hasScheduledFrame` is true because the controller's ticker is running).
- [ ] **Step 3: Implement.** Replace `SingleTickerProviderStateMixin` + `AnimationController` with: a `ValueNotifier<double> _phase` (the painter's `repaint`), a `Stopwatch`, a `Timer.periodic(driftFrame, ...)` that sets `_phase.value = (_base + elapsedMs / Motion.drift.inMilliseconds) % 1`, and `WidgetsBindingObserver.didChangeAppLifecycleState`. One method `_sync()` starts the timer only when `!calm(context) && TickerMode.valuesOf(context).enabled && lifecycle == resumed`, otherwise cancels it and stops the stopwatch (so resuming continues from the same phase). Call `_sync()` from `didChangeDependencies` and the lifecycle callback; cancel and remove the observer in `dispose`. Calm sets `_phase.value = 0.18`. Painter reads `_phase.value` instead of `t.value`.
- [ ] **Step 4: Run** `flutter test`. Expected: all tests pass, including the existing `widget_test.dart`.
- [ ] **Step 5: Commit** `perf(mobile): drive the backdrop drift from a slow timer instead of every vsync`.

### Task 2: Shared backdrop on the chat screen

**Files:**
- Modify: `mobile/lib/ui/glass.dart:61-68` (use `BackdropFilter.grouped`)
- Modify: `mobile/lib/pages/chat_page.dart` (wrap the page `Stack` in `BackdropGroup`)

**Interfaces:**
- Consumes: Flutter's `BackdropGroup` / `BackdropFilter.grouped` (falls back to an ungrouped filter when no group is above it, so other pages are unaffected).

- [ ] **Step 1:** In `Glass.build`, swap `BackdropFilter(` for `BackdropFilter.grouped(` with the same filter.
- [ ] **Step 2:** In `_ChatPageState.build`, return the `Stack` inside `BackdropGroup(child: ...)`. Keep it inside the page, not in `MaterialApp.builder` (Review Focus 4).
- [ ] **Step 3: Run** `flutter analyze` and `flutter test`. Expected: `No issues found!` and all tests pass.
- [ ] **Step 4: Commit** `perf(mobile): share one backdrop snapshot between the chat screen's glass panes`.

### Task 3: Smaller Android builds

**Files:**
- Modify: `mobile/android/app/build.gradle.kts` (`packaging { jniLibs { useLegacyPackaging = true } }`)
- Modify: `mobile/fdroid/io.github.abhishek764.askmedi.yml` (three per-ABI builds)
- Modify: `mobile.md` Step 11 (release commands)

- [ ] **Step 1:** Add the `packaging` block inside `android {}` with a comment: libraries are stored compressed, so the APK downloads at about half the size; Android extracts them at install.
- [ ] **Step 2:** F-Droid recipe: replace the single build with three entries, identical except `versionCode` (1001, 2001, 4001), `output` (`build/app/outputs/flutter-apk/app-{armeabi-v7a,arm64-v8a,x86_64}-release.apk`) and the build line `flutter build apk --release --split-per-abi --target-platform=android-{arm,arm64,x64} --obfuscate --split-debug-info=build/symbols`. Add `VercodeOperation: ['1000 + %c', '2000 + %c', '4000 + %c']`; set `CurrentVersionCode: 4001`.
- [ ] **Step 3:** `mobile.md` Step 11: release commands gain `--obfuscate --split-debug-info=build/symbols`; add the `--split-per-abi` variant and a note that `build/symbols` must be kept to read crash stack traces (`flutter symbolize`).
- [ ] **Step 4: Verify** `cd mobile && flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols` succeeds; record sizes of the three APKs. Then `flutter build apk --release --obfuscate --split-debug-info=build/symbols` and record the universal size. Expected: arm64 APK under 12 MB, universal under 30 MB, `unzip -lv` shows `lib/*/*.so` as `Defl:N`.
- [ ] **Step 5: Commit** `build(mobile): compress native libs, per-ABI F-Droid builds, obfuscated release`.
- [ ] **Step 6:** Push `main`.
