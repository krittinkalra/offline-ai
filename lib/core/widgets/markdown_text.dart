import 'package:flutter/material.dart';

/// Renders the Markdown that models usually write: headings, bullet and
/// numbered lists, quotes, rules, fenced code, and inline bold, italic,
/// strikethrough, code and links. Anything else is shown as plain text.
///
/// Works on partial text while a reply is still streaming: an unclosed code
/// fence runs to the end, and unmatched markers are left as they are.
class MarkdownText extends StatelessWidget {
  final String data;
  final TextStyle style;

  const MarkdownText(this.data, {super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    final paragraph = <String>[];
    final lines = data.replaceAll('\r\n', '\n').split('\n');

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(Text.rich(TextSpan(children: inline(paragraph.join('\n'), style))));
      paragraph.clear();
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();

      if (trimmed.startsWith('```')) {
        flushParagraph();
        final code = <String>[];
        for (i++; i < lines.length && !lines[i].trimLeft().startsWith('```'); i++) {
          code.add(lines[i]);
        }
        blocks.add(_codeBlock(context, code.join('\n')));
        continue;
      }
      if (trimmed.isEmpty) {
        flushParagraph();
        continue;
      }
      final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(trimmed);
      if (heading != null) {
        flushParagraph();
        final level = heading.group(1)!.length;
        final size = (style.fontSize ?? 16) * (level == 1 ? 1.3 : level == 2 ? 1.2 : 1.08);
        blocks.add(Text.rich(TextSpan(
          children: inline(heading.group(2)!,
              style.copyWith(fontSize: size, fontWeight: FontWeight.w700)),
        )));
        continue;
      }
      if (RegExp(r'^([-*_])(\s*\1){2,}\s*$').hasMatch(trimmed)) {
        flushParagraph();
        blocks.add(Divider(color: style.color?.withValues(alpha: 0.25)));
        continue;
      }
      final bullet = RegExp(r'^[-*+]\s+(.*)$').firstMatch(trimmed);
      final number = RegExp(r'^(\d+[.)])\s+(.*)$').firstMatch(trimmed);
      if (bullet != null || number != null) {
        flushParagraph();
        final indent = (line.length - trimmed.length) ~/ 2;
        blocks.add(_listItem(
          bullet != null ? '•' : number!.group(1)!,
          bullet != null ? bullet.group(1)! : number!.group(2)!,
          indent,
        ));
        continue;
      }
      if (trimmed.startsWith('>')) {
        flushParagraph();
        blocks.add(_quote(trimmed.replaceFirst(RegExp(r'^>\s?'), '')));
        continue;
      }
      paragraph.add(line);
    }
    flushParagraph();

    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < blocks.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            blocks[i],
          ],
        ],
      ),
    );
  }

  Widget _listItem(String marker, String text, int indent) {
    return Padding(
      padding: EdgeInsets.only(left: 4.0 + indent * 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: marker == '•' ? 16 : 24,
            child: Text(marker, style: style.copyWith(fontWeight: FontWeight.w600)),
          ),
          Expanded(child: Text.rich(TextSpan(children: inline(text, style)))),
        ],
      ),
    );
  }

  Widget _quote(String text) {
    return Container(
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: style.color?.withValues(alpha: 0.35) ?? Colors.grey, width: 3),
        ),
      ),
      child: Text.rich(TextSpan(
        children: inline(text, style.copyWith(fontStyle: FontStyle.italic)),
      )),
    );
  }

  Widget _codeBlock(BuildContext context, String code) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text(
          code,
          style: style.copyWith(
            fontFamily: 'monospace',
            fontFamilyFallback: const ['Menlo', 'Courier New'],
            fontSize: (style.fontSize ?? 16) * 0.88,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  // Inline markers, in priority order. Underscores only count at word
  // boundaries so snake_case names stay intact.
  static final _inline = RegExp(
    r'`([^`\n]+)`'
    r'|\*\*(?=\S)(.+?)(?<=\S)\*\*'
    r'|__(?=\S)(.+?)(?<=\S)__'
    r'|~~(?=\S)(.+?)(?<=\S)~~'
    r'|\*(?=[^\s*])([^*\n]+?)(?<=\S)\*'
    r'|(?<!\w)_(?=[^\s_])([^_\n]+?)(?<=\S)_(?!\w)'
    r'|\[([^\]\n]+)\]\(([^)\s]+)\)',
  );

  static List<InlineSpan> inline(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start), style: style));
      }
      if (m.group(1) != null) {
        spans.add(TextSpan(
          text: m.group(1),
          style: style.copyWith(
            fontFamily: 'monospace',
            fontFamilyFallback: const ['Menlo', 'Courier New'],
            fontSize: (style.fontSize ?? 16) * 0.9,
            backgroundColor: style.color?.withValues(alpha: 0.08),
          ),
        ));
      } else if (m.group(2) != null || m.group(3) != null) {
        spans.addAll(inline(m.group(2) ?? m.group(3)!,
            style.copyWith(fontWeight: FontWeight.w700)));
      } else if (m.group(4) != null) {
        spans.addAll(inline(m.group(4)!,
            style.copyWith(decoration: TextDecoration.lineThrough)));
      } else if (m.group(5) != null || m.group(6) != null) {
        spans.addAll(inline(m.group(5) ?? m.group(6)!,
            style.copyWith(fontStyle: FontStyle.italic)));
      } else {
        spans.addAll(inline(m.group(7)!,
            style.copyWith(decoration: TextDecoration.underline)));
      }
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last), style: style));
    }
    return spans;
  }
}
