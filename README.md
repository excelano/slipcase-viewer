# Slipcase Viewer

A read-only viewer for [Slipcase](https://slipcaseformat.org) containers, for the person who
receives a `.slpc` file on a phone and has nothing else to open it with. It shows the document and
its flyleaf, the metadata that travels with it, and changes nothing.

Built with Flutter for iOS and Android, with desktop builds registered as an "Open with" handler.
Containers are read with [`slpc`](https://github.com/excelano/slpc-dart), the Dart implementation
of the format.

## Layout

`app/` is the Flutter app. `packages/office_view` parses and lays out OpenDocument and Office
Open XML documents for the reading view.

## Build

```
cd app
flutter test
flutter run
```

## Licence

MIT
