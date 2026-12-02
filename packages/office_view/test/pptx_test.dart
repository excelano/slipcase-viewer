// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

import 'zip_builder.dart';

Deck read(String name) => OoxmlPackage.read(File('test/corpus/$name').readAsBytesSync()).readSlides();

String textOf(SlideShape s) => s.text.whereType<ParagraphBlock>().map((b) => b.plainText).join('\n');

extension on ParagraphBlock {
  String get plainText => inlines.whereType<TextRun>().map((r) => r.text).join();
}

const _ns =
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

String _rels(Map<String, (String, String)> targets) =>
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '${[for (final MapEntry(key: id, value: (type, target)) in targets.entries) '<Relationship Id="$id" Type="$_rel/$type" Target="$target"/>'].join()}'
    '</Relationships>';

String _shape(String body, {String ph = '', String xfrm = '<a:xfrm><a:off x="0" y="0"/><a:ext cx="952500" cy="952500"/></a:xfrm>'}) =>
    '<p:sp><p:nvSpPr><p:cNvPr id="2" name=""/><p:cNvSpPr/><p:nvPr>$ph</p:nvPr></p:nvSpPr>'
    '<p:spPr>$xfrm</p:spPr><p:txBody><a:bodyPr/><a:lstStyle/>$body</p:txBody></p:sp>';

Deck synthetic() {
  const slide =
      '<p:sld $_ns><p:cSld><p:spTree>'
      '__LIST__'
      '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="3" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="952500" y="952500"/><a:ext cx="1905000" cy="1905000"/>'
      '<a:chOff x="0" y="0"/><a:chExt cx="952500" cy="952500"/></a:xfrm></p:grpSpPr>'
      '<p:sp><p:nvSpPr><p:cNvPr id="4" name=""/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr>'
      '<a:xfrm><a:off x="476250" y="0"/><a:ext cx="476250" cy="476250"/></a:xfrm><a:prstGeom prst="rect"/></p:spPr>'
      '<p:style><a:lnRef idx="0"><a:schemeClr val="accent1"/></a:lnRef>'
      '<a:fillRef idx="1"><a:schemeClr val="accent2"/></a:fillRef>'
      '<a:effectRef idx="0"><a:schemeClr val="accent1"/></a:effectRef>'
      '<a:fontRef idx="minor"><a:schemeClr val="lt1"/></a:fontRef></p:style></p:sp>'
      '</p:grpSp>'
      '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="5" name=""/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
      '<p:xfrm><a:off x="0" y="2857500"/><a:ext cx="2857500" cy="952500"/></p:xfrm><a:graphic>'
      '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table"><a:tbl><a:tblPr/>'
      '<a:tblGrid><a:gridCol w="952500"/><a:gridCol w="952500"/><a:gridCol w="952500"/></a:tblGrid>'
      '<a:tr h="476250"><a:tc gridSpan="2"><a:txBody><a:bodyPr/><a:p><a:r><a:t>wide</a:t></a:r></a:p></a:txBody><a:tcPr/></a:tc>'
      '<a:tc hMerge="1"><a:txBody><a:bodyPr/><a:p/></a:txBody><a:tcPr/></a:tc>'
      '<a:tc><a:txBody><a:bodyPr/><a:p><a:r><a:t>end</a:t></a:r></a:p></a:txBody><a:tcPr/></a:tc></a:tr>'
      '</a:tbl></a:graphicData></a:graphic></p:graphicFrame>'
      '<p:sp><p:nvSpPr><p:cNvPr id="6" name=""/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr>'
      '<a:xfrm><a:off x="0" y="0"/><a:ext cx="952500" cy="952500"/></a:xfrm><a:custGeom><a:pathLst>'
      '<a:path w="100" h="100"><a:moveTo><a:pt x="0" y="50"/></a:moveTo>'
      '<a:arcTo wR="50" hR="50" stAng="10800000" swAng="10800000"/></a:path></a:pathLst></a:custGeom></p:spPr></p:sp>'
      '</p:spTree></p:cSld></p:sld>';
  final list = _shape(
    '<a:p><a:pPr marL="342900" indent="-342900"><a:buFont typeface="+mj-lt"/><a:buAutoNum type="arabicPeriod"/></a:pPr><a:r><a:t>one</a:t></a:r></a:p>'
    '<a:p><a:pPr marL="342900" indent="-342900"><a:buFont typeface="+mj-lt"/><a:buAutoNum type="arabicPeriod"/></a:pPr><a:r><a:t>two</a:t></a:r></a:p>'
    '<a:p><a:pPr marL="342900" indent="-342900"><a:buFont typeface="Wingdings"/><a:buChar char="&#216;"/></a:pPr><a:r><a:t>arrow</a:t></a:r></a:p>'
    '<a:p><a:pPr marL="342900" indent="-342900"><a:buAutoNum type="romanLcParenR" startAt="3"/></a:pPr><a:r><a:t>three</a:t></a:r></a:p>',
  );
  const theme =
      '<a:theme $_ns><a:themeElements><a:clrScheme name="x">'
      '<a:dk1><a:srgbClr val="000000"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
      '<a:dk2><a:srgbClr val="1F497D"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2>'
      '<a:accent1><a:srgbClr val="4F81BD"/></a:accent1><a:accent2><a:srgbClr val="C0504D"/></a:accent2>'
      '</a:clrScheme><a:fontScheme name="x"><a:majorFont><a:latin typeface="Major"/></a:majorFont>'
      '<a:minorFont><a:latin typeface="Minor"/></a:minorFont></a:fontScheme><a:fmtScheme name="x">'
      '<a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>'
      '<a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>'
      '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>'
      '</a:fmtScheme></a:themeElements></a:theme>';
  return OoxmlPackage.read(
    buildZip([
      Member.text('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>'),
      Member.text('_rels/.rels', _rels({'r1': ('officeDocument', 'ppt/presentation.xml')})),
      Member.text(
        'ppt/presentation.xml',
        '<p:presentation $_ns><p:sldIdLst><p:sldId id="256" r:id="r1"/></p:sldIdLst>'
            '<p:sldSz cx="9525000" cy="5715000"/></p:presentation>',
      ),
      Member.text('ppt/_rels/presentation.xml.rels', _rels({'r1': ('slide', 'slides/slide1.xml')})),
      Member.text('ppt/slides/slide1.xml', slide.replaceAll('__LIST__', list)),
      Member.text(
        'ppt/slides/_rels/slide1.xml.rels',
        _rels({'r1': ('slideLayout', '../slideLayouts/slideLayout1.xml'), 'r2': ('notesSlide', '../notesSlides/notesSlide1.xml')}),
      ),
      Member.text('ppt/slideLayouts/slideLayout1.xml', '<p:sldLayout $_ns><p:cSld><p:spTree/></p:cSld></p:sldLayout>'),
      Member.text('ppt/slideLayouts/_rels/slideLayout1.xml.rels', _rels({'r1': ('slideMaster', '../slideMasters/slideMaster1.xml')})),
      Member.text(
        'ppt/slideMasters/slideMaster1.xml',
        '<p:sldMaster $_ns><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg2"/></p:bgRef></p:bg><p:spTree/></p:cSld>'
            '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2"/></p:sldMaster>',
      ),
      Member.text('ppt/slideMasters/_rels/slideMaster1.xml.rels', _rels({'r1': ('theme', '../theme/theme1.xml')})),
      Member.text('ppt/theme/theme1.xml', theme),
      Member.text(
        'ppt/notesSlides/notesSlide1.xml',
        '<p:notes $_ns><p:cSld><p:spTree>'
            '${_shape('<a:p><a:r><a:t>1</a:t></a:r></a:p>', ph: '<p:ph type="sldNum" idx="5"/>')}'
            '${_shape('<a:p><a:r><a:t>Say this aloud.</a:t></a:r></a:p>', ph: '<p:ph type="body" idx="1"/>')}'
            '</p:spTree></p:cSld></p:notes>',
      ),
    ]),
  ).readSlides();
}

void main() {
  test('placeholders take their place and style from the layout and master', () {
    final deck = read('orientation-deck.pptx');
    expect(deck.slides, hasLength(4));
    final title = deck.slides[1].shapes.firstWhere((s) => textOf(s) == 'What the survey found');
    expect(title.box.e, greaterThan(0));
    expect(title.size.width, greaterThan(500));
    final list = deck.slides[1].shapes.firstWhere((s) => textOf(s).startsWith('Dissolved oxygen'));
    final points = list.text.whereType<ParagraphBlock>().toList();
    expect(points, hasLength(4));
    expect(points.every((p) => p.marker?.label == '•'), isTrue);
    final subtitle = deck.slides[0].shapes.firstWhere((s) => textOf(s).startsWith('Alder Creek'));
    final run = (subtitle.text.first as ParagraphBlock).inlines.first as TextRun;
    expect(run.format.color, 0xFF898989);
  });

  test('a table takes the built-in style PowerPoint names but does not write out', () {
    final frame = read('orientation-deck.pptx').slides[2].shapes.firstWhere((s) => s.text.any((b) => b is TableBlock));
    final table = frame.text.whereType<TableBlock>().single;
    expect(table.columns, hasLength(6));
    expect(table.rows, hasLength(6));
    expect(table.rows.first.height, closeTo(38.4, 0.01));
    final header = table.rows.first.cells.first;
    final run = (header.blocks.first as ParagraphBlock).inlines.first as TextRun;
    expect(run.format.bold, isTrue);
    expect(run.format.color, 0xFFFFFFFF);
    expect(table.rows[1].cells.first.background, isNot(table.rows[2].cells.first.background));
  });

  test('master shapes, pictures, hidden slides and gradient backgrounds come through', () {
    final deck = read('export.pptx');
    expect(deck.slides.last.hidden, isTrue);
    expect(deck.slides.first.background, isA<GradientFill>());
    final pictures = deck.slides[1].shapes.where((s) => s.picture != null).toList();
    expect(pictures, hasLength(5));
    expect(pictures.every((s) => s.picture!.bytes != null), isTrue);
    expect(deck.slides.first.shapes.length, greaterThan(2));
  });

  test('a tiled picture fill keeps its scale and alignment', () {
    final shape = read('fills.pptx').slides[2].shapes.firstWhere((s) => s.fill is ImageFill);
    final fill = shape.fill! as ImageFill;
    expect(fill.width!.resolve(0), closeTo(40 * 1.89035, 0.01));
    expect(fill.anchor, const Offset(1, 1));
  });

  test('freeform shapes keep their custom outlines, curves included', () {
    final corner = read('focus.pptx').slides.first.shapes.first.paths.single.points;
    expect(corner[2].dx, closeTo(393.3, 0.2));
    expect(corner[2].dy, closeTo(302.4, 0.2));
    final arc = synthetic().slides.single.shapes[3].paths.single.points;
    expect(arc.first, const Offset(0, 50));
    expect(arc.map((p) => p.dy).reduce((a, b) => a < b ? a : b), closeTo(0, 0.01));
    expect(arc.last.dx, closeTo(100, 0.01));
    expect(arc.last.dy, closeTo(50, 0.01));
  });

  test('speaker notes come from the notes body, or a plain text box when there is none', () {
    expect(synthetic().slides.single.notes.whereType<ParagraphBlock>().single.plainText, 'Say this aloud.');
    final notes = read('04-folien.pptx').slides.first.notes.whereType<ParagraphBlock>();
    expect(notes.single.plainText, 'Sprechernotiz zur ersten Folie.');
  });

  test('numbered and symbol bullets, groups, style references and merged cells', () {
    final slide = synthetic().slides.single;
    expect(slide.size, const Size(1000, 600));
    expect((slide.background! as SolidFill).color, 0xFFEEECE1);
    final labels = slide.shapes.first.text.whereType<ParagraphBlock>().map((p) => p.marker?.label).toList();
    expect(labels, ['1.', '2.', '➢', 'iii)']);
    final grouped = slide.shapes[1];
    expect(grouped.box.e, 200);
    expect(grouped.box.f, 100);
    expect(grouped.size, const Size(100, 100));
    expect((grouped.fill! as SolidFill).color, 0xFFC0504D);
    expect(grouped.stroke, isNull);
    final table = slide.shapes[2].text.whereType<TableBlock>().single;
    expect([for (final c in table.rows.single.cells) c.span], [2, 1]);
  });
}
