import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseKitShortcutActivator parses modifier aliases and trigger keys', () {
    final superM = parseKitShortcutActivator('Super+M');
    expect(superM, isNotNull);
    expect(superM!.trigger, equals(LogicalKeyboardKey.keyM));
    expect(superM.meta, isTrue);
    expect(superM.control, isFalse);

    final ctrlShiftK = parseKitShortcutActivator('Ctrl+Shift+K');
    expect(ctrlShiftK, isNotNull);
    expect(ctrlShiftK!.trigger, equals(LogicalKeyboardKey.keyK));
    expect(ctrlShiftK.control, isTrue);
    expect(ctrlShiftK.shift, isTrue);

    expect(parseKitShortcutActivator('   '), isNull);
  });

  testWidgets('KitActionShortcutsScope dispatches contributed shortcut', (
    tester,
  ) async {
    final reg = KitActionRegistry();
    final dispatcher = ShellActionDispatcher();
    var calls = 0;
    String? seenOutput;
    dispatcher.registerHandler('script.pack.toggle', (env) async {
      calls++;
      seenOutput = env.target?.outputName;
      return ShellActionResult.okResult;
    });
    reg.registerSpec(
      const KitActionSpec(
        id: 'script.pack.toggle',
        category: KitActionCategory.panel,
        labelEn: 'Toggle Pack',
        labelZh: '切换扩展',
        defaultShortcut: 'Control+Shift+K',
      ),
    );

    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: KitActionShortcutsScope(
          registry: reg,
          dispatcher: dispatcher,
          outputName: 'DP-1',
          monitorId: 1,
          child: Focus(
            focusNode: focusNode,
            autofocus: true,
            child: const SizedBox(width: 40, height: 40),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(calls, equals(1));
    expect(seenOutput, equals('DP-1'));
  });
}
