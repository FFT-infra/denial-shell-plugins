import 'package:denial_topbar_ui/src/bar_status_drag_link.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'BarStatusDropZone keys targets by (monitorId, surfaceId) without collision',
    (tester) async {
      var topDrops = 0;
      var bottomDrops = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: <Widget>[
              BarStatusDropZone(
                monitorId: 7,
                surfaceId: 'top_bar',
                horizontal: true,
                cellGap: 4,
                visibleIds: const <String>['wifi'],
                slotKeys: <String, GlobalKey>{'wifi': GlobalKey()},
                onDropCcTile: (_, _, _) => topDrops++,
                children: const <Widget>[Text('TOP')],
              ),
              BarStatusDropZone(
                monitorId: 7,
                surfaceId: 'bottom_bar',
                horizontal: true,
                cellGap: 4,
                visibleIds: const <String>['volume'],
                slotKeys: <String, GlobalKey>{'volume': GlobalKey()},
                onDropCcTile: (_, _, _) => bottomDrops++,
                children: const <Widget>[Text('BOTTOM')],
              ),
            ],
          ),
        ),
      );

      final topTarget = ccBarDragBridge.targetFor(7, surfaceId: 'top_bar');
      final bottomTarget = ccBarDragBridge.targetFor(7, surfaceId: 'bottom_bar');
      expect(topTarget, isNotNull);
      expect(bottomTarget, isNotNull);
      expect(identical(topTarget!.clusterKey, bottomTarget!.clusterKey), isFalse);
      expect(topTarget.visibleIds, equals(const <String>['wifi']));
      expect(bottomTarget.visibleIds, equals(const <String>['volume']));

      // Unmounting only top_bar leaves bottom_bar registered.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: BarStatusDropZone(
            monitorId: 7,
            surfaceId: 'bottom_bar',
            horizontal: true,
            cellGap: 4,
            visibleIds: const <String>['volume'],
            slotKeys: <String, GlobalKey>{'volume': GlobalKey()},
            onDropCcTile: (_, _, _) => bottomDrops++,
            children: const <Widget>[Text('BOTTOM')],
          ),
        ),
      );

      expect(ccBarDragBridge.targetFor(7, surfaceId: 'top_bar'), isNull);
      expect(ccBarDragBridge.targetFor(7, surfaceId: 'bottom_bar'), isNotNull);

      final topPos = tester.getCenter(find.text('BOTTOM'));
      final dropped = ccBarDragBridge.completeDrop('wifi', topPos);
      expect(dropped, isTrue);
      expect(topDrops, equals(0));
      expect(bottomDrops, equals(1));
    },
  );
}
