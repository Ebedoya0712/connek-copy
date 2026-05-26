import 'package:flutter/material.dart';

/// ShapeBorder that draws a rounded chat bubble with an iMessage-style
/// tail at the bottom corner on the sender's side, as a SINGLE continuous
/// path. Drawing bubble + tail in one shape avoids the visible seam a
/// separate overlay triangle leaves when it meets a rounded corner.
class ChatBubbleShape extends ShapeBorder {
  const ChatBubbleShape({
    required this.isMe,
    this.radius = 18,
    this.tailDrop = 8,
  });

  final bool isMe;
  final double radius;
  final double tailDrop;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.only(
        left: 0,
        right: 0,
        bottom: tailDrop,
      );

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final r = radius.clamp(0.0, rect.shortestSide / 3).toDouble();
    final td = tailDrop;
    final path = Path();

    final bodyBottom = rect.bottom - td;

    if (isMe) {
      // Top-left
      path.moveTo(rect.left + r, rect.top);
      // Top-right
      path.lineTo(rect.right - r, rect.top);
      path.quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + r);

      // Right edge
      path.lineTo(rect.right, bodyBottom - r);

      // Bottom-right rounded corner
      path.quadraticBezierTo(rect.right, bodyBottom, rect.right - r, bodyBottom);

      // Tail (pointing DOWN, slightly to the left of the corner)
      path.quadraticBezierTo(
        rect.right - r + 2, bodyBottom + (td * 0.6),
        rect.right - r + 5, rect.bottom, // tip
      );
      path.quadraticBezierTo(
        rect.right - r - 4, bodyBottom + (td * 0.6),
        rect.right - r - 10, bodyBottom, // back to bottom edge
      );

      // Bottom edge
      path.lineTo(rect.left + r, bodyBottom);

      // Bottom-left corner
      path.quadraticBezierTo(rect.left, bodyBottom, rect.left, bodyBottom - r);

      // Left edge
      path.lineTo(rect.left, rect.top + r);

      // Top-left corner
      path.quadraticBezierTo(rect.left, rect.top, rect.left + r, rect.top);
    } else {
      // Top-left
      path.moveTo(rect.left + r, rect.top);

      // Top-right
      path.lineTo(rect.right - r, rect.top);
      path.quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + r);

      // Right edge
      path.lineTo(rect.right, bodyBottom - r);

      // Bottom-right corner
      path.quadraticBezierTo(rect.right, bodyBottom, rect.right - r, bodyBottom);

      // Bottom edge towards the left tail
      path.lineTo(rect.left + r + 10, bodyBottom);

      // Tail (pointing DOWN, slightly to the right of the left corner)
      path.quadraticBezierTo(
        rect.left + r + 4, bodyBottom + (td * 0.6),
        rect.left + r - 5, rect.bottom, // tip
      );
      path.quadraticBezierTo(
        rect.left + r - 2, bodyBottom + (td * 0.6),
        rect.left + r, bodyBottom, // back to bottom edge (start of corner)
      );

      // Bottom-left corner
      path.quadraticBezierTo(rect.left, bodyBottom, rect.left, bodyBottom - r);

      // Left edge
      path.lineTo(rect.left, rect.top + r);

      // Top-left corner
      path.quadraticBezierTo(rect.left, rect.top, rect.left + r, rect.top);
    }

    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => ChatBubbleShape(
        isMe: isMe,
        radius: radius * t,
        tailDrop: tailDrop * t,
      );
}
