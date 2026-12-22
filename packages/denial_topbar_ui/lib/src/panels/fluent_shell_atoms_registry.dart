/// Registers all generic Fluent shell atoms into [kitModAtoms] and mounts
/// reusable `taskbar.*` items into [kitParts] for both Dock and Bar hosts.
library;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:flutter/widgets.dart' show SizedBox;

import 'fluent_calendar_focus_atom.dart';
import 'fluent_osd.dart';
import 'fluent_quick_settings_atoms.dart';
import 'fluent_start_menu_atom.dart';
import 'fluent_subpages.dart';
import 'fluent_subpages_extra.dart';
import 'fluent_taskbar_atoms.dart';
import 'fluent_taskbar_surface.dart';
import 'fluent_widgets_board.dart';
import 'fluent_winx_menu.dart';

bool _fluentAtomsRegistered = false;

/// Registers all generic Fluent shell atoms and taskbar parts once per process.
void registerFluentShellAtoms(ShellServices services) {
  if (_fluentAtomsRegistered) return;
  _fluentAtomsRegistered = true;

  kitModAtoms.registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'taskbar.surface',
      label: 'Windows 11 Taskbar Surface',
      zhLabel: 'Windows 11 独立任务栏',
      icon: 'dock.rectangle',
      description:
          'Dedicated 48px Fluent bottom taskbar decoupled from macOS wave Dock',
      builder: (context, {required host, required options, required compact}) =>
          FluentTaskbarSurface(services: services),
    ),
    KitModAtomSpec(
      id: 'start.menu',
      label: 'Start Menu',
      zhLabel: '开始菜单',
      icon: 'square.grid.2x2',
      description:
          'Searchable Pinned, All Apps, Recommended, and User/Power Start Menu',
      builder: (context, {required host, required options, required compact}) =>
          FluentStartMenuAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'start.winx_menu',
      label: 'Start Win+X Menu',
      zhLabel: '开始按钮 Win+X 菜单',
      icon: 'terminal',
      description:
          'Grouped Fluent power user context menu for the Start button',
      builder: (context, {required host, required options, required compact}) =>
          FluentWinXMenuAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'qs.fluent_sliders',
      label: 'Fluent Sliders',
      zhLabel: '亮度与音量滑块',
      icon: 'speaker.wave.3.fill',
      description: 'Fluent brightness and volume slider rows with output arrow',
      builder: (context, {required host, required options, required compact}) =>
          FluentQuickSettingsSlidersAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'qs.battery_footer',
      label: 'Quick Settings Footer',
      zhLabel: '电源与编辑底栏',
      icon: 'battery.full',
      description: 'Shaded bottom footer strip with battery, edit, and settings',
      builder: (context, {required host, required options, required compact}) =>
          FluentBatteryFooterAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'fluent.wifi_subpage',
      label: 'Fluent Wi-Fi Subpage',
      zhLabel: 'Windows 11 Wi-Fi 子页',
      icon: 'wifi',
      description: 'Windows 11 Quick Settings Wi-Fi networks accordion subpage',
      builder: (context, {required host, required options, required compact}) =>
          FluentWifiSubpageAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'fluent.bluetooth_subpage',
      label: 'Fluent Bluetooth Subpage',
      zhLabel: 'Windows 11 蓝牙子页',
      icon: 'bluetooth',
      description: 'Windows 11 Quick Settings Bluetooth devices subpage',
      builder: (context, {required host, required options, required compact}) =>
          const FluentBluetoothSubpageAtom(),
    ),
    KitModAtomSpec(
      id: 'fluent.sound_subpage',
      label: 'Fluent Sound Output Subpage',
      zhLabel: 'Windows 11 声音输出子页',
      icon: 'speaker.wave.3.fill',
      description: 'Windows 11 Quick Settings sound output selector subpage',
      builder: (context, {required host, required options, required compact}) =>
          FluentSoundSubpageAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'fluent.power_subpage',
      label: 'Fluent Power Mode Subpage',
      zhLabel: 'Windows 11 电源模式子页',
      icon: 'bolt.fill',
      description: 'Windows 11 Quick Settings power efficiency and mode subpage',
      builder: (context, {required host, required options, required compact}) =>
          FluentPowerSubpageAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'fluent.display_subpage',
      label: 'Fluent Display Subpage',
      zhLabel: 'Windows 11 显示与夜览子页',
      icon: 'sun.max.fill',
      description: 'Windows 11 Quick Settings brightness and Night light subpage',
      builder: (context, {required host, required options, required compact}) =>
          FluentDisplaySubpageAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'fluent.focus_subpage',
      label: 'Fluent Focus Subpage',
      zhLabel: 'Windows 11 专注与勿扰子页',
      icon: 'moon.fill',
      description: 'Windows 11 Quick Settings focus and Do Not Disturb subpage',
      builder: (context, {required host, required options, required compact}) =>
          const FluentFocusSubpageAtom(),
    ),
    KitModAtomSpec(
      id: 'fluent.media_subpage',
      label: 'Fluent Media Subpage',
      zhLabel: 'Windows 11 正在播放子页',
      icon: 'play.fill',
      description: 'Windows 11 Quick Settings Now Playing waveform subpage',
      builder: (context, {required host, required options, required compact}) =>
          FluentMediaSubpageAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'calendar.focus_card',
      label: 'Calendar & Focus Card',
      zhLabel: '日历日程与专注卡片',
      icon: 'calendar',
      description:
          'Collapsible month calendar, live ICS today agenda, and focus session bar',
      builder: (context, {required host, required options, required compact}) =>
          FluentCalendarFocusAtom(options: options),
    ),
    KitModAtomSpec(
      id: 'calendar.agenda_list',
      label: 'Calendar Agenda List',
      zhLabel: '近期日程列表',
      icon: 'calendar',
      description: 'Upcoming 7-day local ICS calendar events list',
      builder: (context, {required host, required options, required compact}) =>
          FluentAgendaListAtom(options: options),
    ),
    KitModAtomSpec(
      id: 'taskbar.widgets_button',
      label: 'Taskbar Weather & Widgets',
      zhLabel: '任务栏天气与小组件',
      icon: 'cloud.sun.fill',
      description: 'Live weather summary button toggling the Widgets Board',
      builder: (context, {required host, required options, required compact}) =>
          const TaskbarWidgetsButtonAtom(),
    ),
    KitModAtomSpec(
      id: 'taskbar.search_pill',
      label: 'Taskbar Search Pill',
      zhLabel: '任务栏搜索框',
      icon: 'magnifyingglass',
      description: 'Compact rounded search pill opening Start Menu or launcher',
      builder: (context, {required host, required options, required compact}) =>
          const TaskbarSearchPillAtom(),
    ),
    KitModAtomSpec(
      id: 'taskbar.task_view',
      label: 'Taskbar Task View',
      zhLabel: '任务视图按钮',
      icon: 'rectangle.3.group',
      description: 'Task View button opening Workspace Overview',
      builder: (context, {required host, required options, required compact}) =>
          const TaskbarTaskViewAtom(),
    ),
    KitModAtomSpec(
      id: 'taskbar.ime',
      label: 'Taskbar Input Source',
      zhLabel: '任务栏输入法',
      icon: 'keyboard',
      description: 'Compact keyboard layout and IME toggle indicator',
      builder: (context, {required host, required options, required compact}) =>
          const TaskbarImeAtom(),
    ),
    KitModAtomSpec(
      id: 'taskbar.quick_pill',
      label: 'Taskbar Quick Settings Pill',
      zhLabel: '任务栏网络音量电池胶囊',
      icon: 'wifi',
      description:
          'Unified Wi-Fi, volume, and battery capsule toggling Quick Settings',
      builder: (context, {required host, required options, required compact}) =>
          TaskbarQuickPillAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'taskbar.clock_stacked',
      label: 'Taskbar Stacked Clock',
      zhLabel: '任务栏双行时钟',
      icon: 'clock',
      description:
          'Two-line time and date stack with unread notification indicator',
      builder: (context, {required host, required options, required compact}) =>
          const TaskbarClockStackedAtom(),
    ),
    KitModAtomSpec(
      id: 'taskbar.show_desktop',
      label: 'Show Desktop Sliver',
      zhLabel: '显示桌面窄条',
      icon: 'macwindow',
      description: 'Right-edge sliver button toggling Show Desktop',
      builder: (context, {required host, required options, required compact}) =>
          const TaskbarShowDesktopAtom(),
    ),
    KitModAtomSpec(
      id: 'fluent.osd',
      label: 'Windows 11 Hardware OSD',
      zhLabel: 'Windows 11 硬件浮层 OSD',
      icon: 'speaker.wave.3.fill',
      description:
          'Bottom-center Fluent 2 Acrylic hardware OSD for volume, brightness, mic, Focus, Airplane mode, and power profiles',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        if (scope == null) return const SizedBox.shrink();
        return FluentOsdHost(
          services: scope.services,
          environment: scope.environment,
        );
      },
    ),
    KitModAtomSpec(
      id: 'fluent.widgets_board',
      label: 'Windows 11 Widgets Board',
      zhLabel: 'Windows 11 小组件面板',
      icon: 'square.grid.2x2',
      description:
          'Left-edge Fluent 2 Acrylic Widgets Board with live clock, localized weather, performance meters, battery status, and quick actions',
      builder: (context, {required host, required options, required compact}) =>
          FluentWidgetsBoardAtom(services: services),
    ),
  ]);

  kitParts.register(<KitPart>[
    KitPart(
      id: 'taskbar.widgets_button',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Weather & Widgets',
      iconName: 'cloud.sun.fill',
      description: 'Live weather pill opening the Widgets Board',
      category: KitPartCategory.utility,
      build: (_, _) => const TaskbarWidgetsButtonAtom(),
    ),
    KitPart(
      id: 'taskbar.search_pill',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Search pill',
      iconName: 'magnifyingglass',
      description: 'Compact rounded search pill opening Start Menu or search',
      category: KitPartCategory.utility,
      build: (_, _) => const TaskbarSearchPillAtom(),
    ),
    KitPart(
      id: 'taskbar.task_view',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Task View',
      iconName: 'rectangle.3.group',
      description: 'Overlapping windows button toggling Workspace Overview',
      category: KitPartCategory.utility,
      build: (_, _) => const TaskbarTaskViewAtom(),
    ),
    KitPart(
      id: 'taskbar.ime',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Taskbar Input Source',
      iconName: 'keyboard',
      description: 'Compact keyboard layout and input method badge',
      category: KitPartCategory.status,
      build: (_, _) => const TaskbarImeAtom(),
    ),
    KitPart(
      id: 'taskbar.quick_pill',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Quick Settings pill',
      iconName: 'wifi',
      description: 'Unified Wi-Fi, volume, and battery capsule',
      category: KitPartCategory.status,
      build: (_, _) => TaskbarQuickPillAtom(services: services),
    ),
    KitPart(
      id: 'taskbar.clock_stacked',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Stacked clock & date',
      iconName: 'clock',
      description: 'Two-line time and date stack with notification indicator',
      category: KitPartCategory.status,
      build: (_, _) => const TaskbarClockStackedAtom(),
    ),
    KitPart(
      id: 'taskbar.show_desktop',
      hosts: const <KitHostKind>{KitHostKind.dock, KitHostKind.bar},
      label: 'Show desktop sliver',
      iconName: 'macwindow',
      description: 'Thin edge sliver toggling Show Desktop',
      category: KitPartCategory.utility,
      build: (_, _) => const TaskbarShowDesktopAtom(),
    ),
  ]);
}
