import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Renders text with basic markdown formatting:
/// **bold**, *italic*, ~~strikethrough~~, `code`, and newlines.
class MarkdownText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  const MarkdownText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
  });

  @override
  Widget build(BuildContext context) {
    final base = style ??
        TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14.5,
          height: 1.45,
          fontWeight: FontWeight.w400,
        );

    return RichText(
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
      text: TextSpan(
        style: base,
        children: _parse(text, base),
      ),
    );
  }

  static List<InlineSpan> _parse(String input, TextStyle base) {
    final spans = <InlineSpan>[];
    final regex = RegExp(
      r'(\*\*\*(.+?)\*\*\*)'  // ***bold italic***
      r'|(\*\*(.+?)\*\*)'      // **bold**
      r'|(\*(.+?)\*)'          // *italic*
      r'|(~~(.+?)~~)'          // ~~strikethrough~~
      r'|(`(.+?)`)',           // `code`
    );

    int cursor = 0;

    for (final match in regex.allMatches(input)) {
      // Plain text before this match
      if (match.start > cursor) {
        spans.add(TextSpan(text: input.substring(cursor, match.start)));
      }

      if (match.group(2) != null) {
        // ***bold italic***
        spans.add(TextSpan(
          text: match.group(2),
          style: base.copyWith(
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
          ),
        ));
      } else if (match.group(4) != null) {
        // **bold**
        spans.add(TextSpan(
          text: match.group(4),
          style: base.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (match.group(6) != null) {
        // *italic*
        spans.add(TextSpan(
          text: match.group(6),
          style: base.copyWith(fontStyle: FontStyle.italic),
        ));
      } else if (match.group(8) != null) {
        // ~~strikethrough~~
        spans.add(TextSpan(
          text: match.group(8),
          style: base.copyWith(decoration: TextDecoration.lineThrough),
        ));
      } else if (match.group(10) != null) {
        // `code`
        spans.add(TextSpan(
          text: match.group(10),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: (base.fontSize ?? 14) - 1,
            height: base.height,
            color: base.color,
            backgroundColor: (base.color ?? CkColors.neutral1000).withValues(alpha: 0.08),
          ),
        ));
      }

      cursor = match.end;
    }

    // Remaining plain text
    if (cursor < input.length) {
      spans.add(TextSpan(text: input.substring(cursor)));
    }

    return spans;
  }
}
