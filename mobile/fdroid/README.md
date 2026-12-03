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

F-Droid's update checker reads tags matching `mobile-v*` and builds the new version on its own.
