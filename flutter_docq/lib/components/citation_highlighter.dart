import 'package:flutter/material.dart';

/// Rich text widget that handles citation spans
class HtmlRichText extends StatelessWidget {
  final String data;
  final TextStyle style;

  const HtmlRichText({
    super.key,
    required this.data,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return HtmlText(data: data, style: style);
  }
}

class HtmlText extends StatelessWidget {
  final String data;
  final TextStyle style;

  const HtmlText({
    super.key,
    required this.data,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final paragraphs = data.split('\n\n');
        final widgets = <Widget>[];

        for (final paragraph in paragraphs) {
          final spans = _parseCitationSpans(paragraph);
          if (spans.isEmpty) {
            widgets.add(
              Text(
                paragraph,
                style: style.copyWith(color: style.color),
                softWrap: true,
              ),
            );
          } else {
            final spanWidgets = <Widget>[];
            int lastEnd = 0;
            for (final span in spans) {
              if (span.start > lastEnd) {
                spanWidgets.add(
                  Text(
                    paragraph.substring(lastEnd, span.start),
                    style: style.copyWith(color: style.color),
                  ),
                );
              }
              spanWidgets.add(span.widget);
              lastEnd = span.end;
            }
            if (lastEnd < paragraph.length) {
              spanWidgets.add(
                Text(
                  paragraph.substring(lastEnd),
                  style: style.copyWith(color: style.color),
                ),
              );
            }
            widgets.add(
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: spanWidgets,
                ),
              ),
            );
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: widgets,
        );
      },
    );
}

class _SpanInfo {
  final int start;
  final int end;
  final Widget widget;

  _SpanInfo(this.start, this.end, this.widget);
}

List<_SpanInfo> _parseCitationSpans(String paragraph) {
  final spans = <_SpanInfo>[];
  final regExp = RegExp(r'\[Page (\d+), Paragraph (\d+)\]');

  for (final match in regExp.allMatches(paragraph)) {
    final start = match.start;
    final end = match.end;
    final page = int.parse(match.group(1)!);
    final paragraphNum = int.parse(match.group(2)!);

    final widget = Container(
      margin: const EdgeInsets.only(left: 2, right: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.purple.shade100,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '[P$page, Para$paragraphNum]',
            style: const TextStyle(
              color: Colors.purple,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    spans.add(_SpanInfo(start, end, widget));
  }

  return spans;
}