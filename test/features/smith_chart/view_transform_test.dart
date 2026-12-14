import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/features/smith_chart/view_transform.dart';

void main() {
  test('screen and layout points', () {
    const t = ViewTransform(scale: 2, offset: Offset(10, 20));
    expect(t.toScreen(const Offset(5, 5)), const Offset(20, 30));
    expect(t.toLayout(const Offset(20, 30)), const Offset(5, 5));
  });

  test('zoom keeps the focal point in place and is clamped', () {
    const focal = Offset(120, 80);
    final before = ViewTransform.identity.toLayout(focal);
    final zoomed = ViewTransform.identity.zoomAt(focal, 3);
    expect(zoomed.scale, 3);
    expect(zoomed.toScreen(before), focal);
    expect(zoomed.zoomAt(focal, 100, maxScale: 8).scale, 8);
    expect(zoomed.zoomAt(focal, 0.01).scale, 1);
  });

  test('pan and clamp', () {
    const size = Size(400, 300);
    final t = ViewTransform.identity.zoomAt(const Offset(200, 150), 2).panBy(const Offset(5, -5));
    expect(t.offset, const Offset(-195, -155));
    final far = t.panBy(const Offset(10000, -10000)).clampedTo(size);
    expect(far.offset, const Offset(200, -450));
    expect(ViewTransform.identity.clampedTo(size), ViewTransform.identity);
  });

  test('equality', () {
    expect(const ViewTransform(scale: 2), const ViewTransform(scale: 2));
    expect(const ViewTransform(scale: 2).hashCode, const ViewTransform(scale: 2).hashCode);
    expect(const ViewTransform(scale: 2) == ViewTransform.identity, isFalse);
  });
}
