import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:llm_cpp_chat_app/core/widgets/markdown_text.dart';

const base = TextStyle(fontSize: 16);

/// Flattens spans to (text, bold, italic) triples.
List<(String, bool, bool)> flat(String s) => [
      for (final span in MarkdownText.inline(s, base).cast<TextSpan>())
        (
          span.text!,
          span.style?.fontWeight == FontWeight.w700,
          span.style?.fontStyle == FontStyle.italic,
        ),
    ];

Future<String> rendered(WidgetTester tester, String md) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: MarkdownText(md, style: base)),
  ));
  return tester
      .widgetList<RichText>(find.byType(RichText))
      .map((r) => r.text.toPlainText())
      .join('|');
}

void main() {
  group('inline', () {
    test('bold and italic', () {
      expect(flat('a **b** c *d*'), [
        ('a ', false, false),
        ('b', true, false),
        (' c ', false, false),
        ('d', false, true),
      ]);
    });

    test('italic inside bold', () {
      expect(flat('**x *y* z**'), [
        ('x ', true, false),
        ('y', true, true),
        (' z', true, false),
      ]);
    });

    test('snake_case and lone asterisks stay as typed', () {
      expect(flat('my_var_name'), [('my_var_name', false, false)]);
      expect(flat('2 * 3 = 6'), [('2 * 3 = 6', false, false)]);
    });

    test('unclosed bold while streaming stays as typed', () {
      expect(flat('so **impor'), [('so **impor', false, false)]);
    });

    test('code and link text', () {
      final spans = MarkdownText.inline('run `ls` see [docs](https://x.y)', base)
          .cast<TextSpan>()
          .map((s) => s.text)
          .toList();
      expect(spans, ['run ', 'ls', ' see ', 'docs']);
    });
  });

  group('blocks', () {
    testWidgets('headings, lists and quotes lose their markers', (tester) async {
      final text = await rendered(tester, '''
## Steps
1. First **one**
- a bullet
> quoted
Plain line''');
      expect(text, contains('Steps'));
      expect(text, isNot(contains('#')));
      expect(text, contains('1.|First one'));
      expect(text, contains('•|a bullet'));
      expect(text, contains('quoted'));
      expect(text, isNot(contains('>')));
      expect(text, isNot(contains('**')));
    });

    testWidgets('code fence keeps its content verbatim', (tester) async {
      final text = await rendered(tester, 'Run:\n```bash\necho **hi**\n```\nDone');
      expect(text, contains('echo **hi**'));
      expect(text, isNot(contains('```')));
      expect(text, contains('Done'));
    });

    testWidgets('unclosed fence while streaming', (tester) async {
      final text = await rendered(tester, '```\nint x = 1;');
      expect(text, contains('int x = 1;'));
    });
  });
}
