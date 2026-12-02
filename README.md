# Slipcase Viewer

A read-only viewer for [Slipcase](https://slipcaseformat.org) containers and OpenDocument files,
for the person who receives a `.slpc`, `.odt`, `.ods` or `.odp` file on a phone and has nothing else to open
it with. It shows the document and the metadata that travels with it, a container's flyleaf or an
OpenDocument file's `meta.xml`, and changes nothing.

Built with Flutter for iOS and Android, with desktop builds registered as an "Open with" handler.
Containers are read with [`slpc`](https://github.com/excelano/slpc-dart), the Dart implementation
of the format.

## Layout

`app/` is the Flutter app. `packages/office_view` parses and lays out OpenDocument, Word, Excel and
PowerPoint files and CSV for the reading view.

## Build

```
cd app
flutter test
flutter run
```

## Licence

MIT
