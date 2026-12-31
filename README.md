# Slipcase Viewer

A read-only viewer for [Slipcase](https://slipcaseformat.org) containers and OpenDocument files,
for the person who receives a `.slpc`, `.odt`, `.ods` or `.odp` file on a phone and has nothing else to open
it with. It shows the document and the metadata that travels with it, a container's flyleaf or an
OpenDocument file's `meta.xml`, and changes nothing. A `.toml` file on its own, such as the flyleaf
of a container that was unpacked, opens as a tree of its keys and values or as its source.

Built with Flutter for iOS and Android, with desktop builds registered as an "Open with" handler.
Containers are read with [`slpc`](https://github.com/excelano/slpc-dart), the Dart implementation
of the format.

## Install

Slipcase Viewer is on the App Store for iPhone and iPad, Google Play for Android, and the Microsoft
Store for Windows. https://excelano.com/slipcase-viewer/ is the product page and links to each.

## Layout

`app/` is the Flutter app. `packages/office_view` parses and lays out OpenDocument, Word, Excel and
PowerPoint files and CSV for the reading view.

## Build

```
cd app
flutter test
flutter run
```

> [!WARNING]
> Do NOT submit Slipcase Viewer, or a copy of it under another name, to the App Store. Apple's
> App Review Guideline 4.3 treats copies of other apps as spam, and a 4.3
> finding can flag the developer account that submitted it, so that every app
> the account sends afterwards is flagged too. Build it for your own devices and keep
> it there.

## License

MIT
