# Publishing on F-Droid

F-Droid builds the app from this repository's source and signs it with its own key. The recipe is [`io.github.abhishek764.askmedi.yml`](io.github.abhishek764.askmedi.yml); the store listing (descriptions, icon, screenshots, changelogs) is read from [`../fastlane/metadata/android`](../fastlane/metadata/android).

## Submit the first version

1. Sign in to [GitLab](https://gitlab.com) and fork [fdroid/fdroiddata](https://gitlab.com/fdroid/fdroiddata).
2. In the fork, add `metadata/io.github.abhishek764.askmedi.yml` with the contents of the recipe here.
3. Open a merge request to `fdroiddata` titled "New app: AskMedi". Its CI runs the build; reviewers may ask for changes.
4. Once merged, the app appears at https://f-droid.org/packages/io.github.abhishek764.askmedi/ within a few days.

## Ship an update

1. Raise `version:` in `mobile/pubspec.yaml` (for example `1.0.1+2`) and add `fastlane/metadata/android/en-US/changelogs/2.txt`.
2. Commit, then tag and push: `git tag mobile-v1.0.1 && git push origin mobile-v1.0.1`.
3. Build the signed APKs (`flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols`, then the same without `--split-per-abi`) and attach them to a GitHub release on that tag as `askmedi-<version>.apk` and `askmedi-<version>-<abi>.apk`.
4. Point the website at it, then push: `web/public/android/latest.json` (version, build, notes, APK links; installed apps read this and show "update ready") and the `/download/android` redirect in `web/vercel.json` (the landing page's download button).

F-Droid's update checker reads tags matching `mobile-v*` and builds the new version on its own.

The recipe builds with `--dart-define=UPDATE_FEED=` (empty), which turns off the app's own "update ready" notice: F-Droid installs are signed with F-Droid's key, so they must be updated by F-Droid, not by the APKs on GitHub.
