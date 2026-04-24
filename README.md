# Robotaxi Tracker for iOS

Native iOS client for Robotaxi Tracker, a community-driven app for viewing robotaxi service areas, fleet information, wait times, vehicle records, leaderboards, submissions, and user profiles.

## Public Source Notes

This repository is a sanitized public-source copy. It intentionally excludes local Xcode user state, production signing identifiers, private deployment IDs, production OAuth client IDs, and private ride-sync internals.

The app is wired with placeholder configuration values so it can be safely published. Replace the placeholder values in `Robotaxi-Tracker-Info.plist` or with your own build settings before running against a real backend.

## Configuration

Update these Info.plist keys for your own deployment:

- `RT_API_BASE_URL`
- `RT_CONVEX_URL`
- `RT_APP_GROUP_ID`
- `RT_OAUTH_CALLBACK_SCHEME`
- `RT_TWITTER_CLIENT_ID`
- `RT_GOOGLE_CLIENT_ID`
- `RT_GOOGLE_CALLBACK_SCHEME`
- `RT_WAYMO_GOOGLE_CLIENT_ID`
- `RT_WAYMO_GOOGLE_CALLBACK_SCHEME`
- `RT_WAYMO_GOOGLE_SCOPE`

You will also need to set your own Apple development team, app bundle identifier, widget bundle identifier, app group entitlement, and OAuth URL schemes in Xcode.

## Build

1. Open `Robotaxi Tracker.xcodeproj` in Xcode.
2. Select your development team for the app and widget targets.
3. Replace placeholder bundle IDs and app group IDs.
4. Provide backend and OAuth configuration values.
5. Build the `Robotaxi Tracker` scheme.

For simulator-only validation from Terminal:

```sh
xcodebuild \
  -project "Robotaxi Tracker.xcodeproj" \
  -scheme "Robotaxi Tracker" \
  -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO \
  build
```

## License

MIT. See `LICENSE`.
