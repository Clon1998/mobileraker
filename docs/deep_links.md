# Links that open Mobileraker

Mobileraker opens these links on Android and iOS. Firmware, printer screens and other apps can use them, for example
as a QR code on the printer's display. The format is stable: new parameters may be added, existing ones keep their
meaning.

Links only open a screen or fill in a form. They never act on a printer.

## Add a printer

```
https://mobileraker.com/add-printer#url=<address>&name=<name>&apikey=<key>
```

Opens the add-printer form, filled in with the link's values. The user still tests the connection and confirms the
printer.

| Parameter | Required | Value |
|-----------|----------|-------|
| `url`     | yes      | Moonraker's address: `http://` or `https://`, with an optional port and path. A bare host (`192.0.2.10:7125`) is read as `http://`. A `ws://`/`wss://` address with `/websocket` works too. |
| `name`    | no       | The printer's display name, up to 64 characters. |
| `apikey`  | no       | Moonraker's API key, up to 256 characters. |

Percent-encode every value (`encodeURIComponent` in JavaScript, `urllib.parse.quote(value, safe='')` in Python).

Put the parameters after `#`. Browsers don't send that part to the server, so if the app isn't installed and the link
opens the website, the API key doesn't reach the web server. The app also reads parameters after `?`; the ones after `#`
win.

Example, for a QR code:

```
https://mobileraker.com/add-printer#url=http%3A%2F%2F192.0.2.10&name=Workshop
```

Without the app installed, the link opens a page on mobileraker.com with the store links. The page reads the
parameters in the browser and shows the printer's address, so the user can still enter it by hand.

## Open a printer

```
https://mobileraker.com/printer/<printer-id>
```

Selects the printer and opens its dashboard. The id is the printer's id on this device, so the link only works on the
phone that created it. Live Activities use it, as `mobileraker://printer/<printer-id>`.

## Custom scheme

Every link also works with the `mobileraker://` scheme, with the first path segment as the host:
`mobileraker://add-printer#url=...`, `mobileraker://printer/<printer-id>`. Prefer the https links for QR codes: many
Android camera apps only open http(s) links, and a custom scheme does nothing if the app isn't installed.

## Implementation

- App: `lib/service/deep_link/` (parsing in `deep_link.dart`, handling in `deep_link_service.dart`), using `app_links`.
  Flutter's own deep linking is turned off (`FlutterDeepLinkingEnabled` in `Info.plist`, `flutter_deeplinking_enabled`
  in `AndroidManifest.xml`).
- Android: App Link intent filter on `MainActivity` for `mobileraker.com/add-printer` and `/printer/*`. The
  `mobileraker://` filter of the login callback activity only takes the `octoeverywhere` and `obico` hosts.
- iOS: Associated Domains entitlement `applinks:mobileraker.com`.
- Website: `/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json` must be served over https on
  `mobileraker.com` as `application/json`, without a redirect. A new path for the app needs an entry in both files and
  in the Android intent filter.
