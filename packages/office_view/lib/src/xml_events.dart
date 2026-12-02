// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

XmlElement subtree(XmlStartElementEvent start, Iterator<XmlEvent> events, XmlStartElementEvent root) {
  final collected = <XmlEvent>[XmlStartElementEvent(root.name, root.attributes, false), start];
  var depth = start.isSelfClosing ? 0 : 1;
  while (depth > 0 && events.moveNext()) {
    final event = events.current;
    collected.add(event);
    if (event is XmlStartElementEvent && !event.isSelfClosing) depth++;
    if (event is XmlEndElementEvent) depth--;
  }
  collected.add(XmlEndElementEvent(root.name));
  return (const XmlNodeDecoder().convert(collected).single as XmlElement).childElements.single;
}

void skipElement(XmlStartElementEvent start, Iterator<XmlEvent> events) {
  var depth = start.isSelfClosing ? 0 : 1;
  while (depth > 0 && events.moveNext()) {
    final event = events.current;
    if (event is XmlStartElementEvent && !event.isSelfClosing) depth++;
    if (event is XmlEndElementEvent) depth--;
  }
}

String? eventAttribute(XmlStartElementEvent event, String ns, String local) {
  for (final a in event.attributes) {
    if (a.namespaceUri == ns && a.localName == local) return a.value;
  }
  return null;
}
