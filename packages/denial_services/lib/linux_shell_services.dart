import 'dart:async';
import 'dart:io';

import 'detached_run.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'linux_shell_data.dart';
import 'system_telemetry_data.dart';

export 'linux_shell_data.dart';

/// State for [systemUpdatesProvider] (Pacman/AUR, DNF, APT, and Flatpak updates).
@immutable
class SystemUpdatesState {
  const SystemUpdatesState({
    this.entries = const <PackageUpdateEntry>[],
    this.loading = false,
    this.lastChecked,
    this.dnfAvailable = false,
    this.flatpakAvailable = false,
    this.archAvailable = false,
    this.yayAvailable = false,
    this.paruAvailable = false,
    this.aptAvailable = false,
    this.error,
  });

  final List<PackageUpdateEntry> entries;
  final bool loading;
  final DateTime? lastChecked;
  final bool dnfAvailable;
  final bool flatpakAvailable;
  final bool archAvailable;
  final bool yayAvailable;
  final bool paruAvailable;
  final bool aptAvailable;
  final String? error;

  List<PackageUpdateEntry> get dnfEntries => entries
      .where((e) => e.source == 'dnf')
      .toList(growable: false);

  List<PackageUpdateEntry> get flatpakEntries => entries
      .where((e) => e.source == 'flatpak')
      .toList(growable: false);

  List<PackageUpdateEntry> get pacmanEntries => entries
      .where((e) => e.source == 'pacman')
      .toList(growable: false);

  List<PackageUpdateEntry> get aurEntries => entries
      .where((e) => e.source == 'aur')
      .toList(growable: false);

  List<PackageUpdateEntry> get aptEntries => entries
      .where((e) => e.source == 'apt')
      .toList(growable: false);

  /// Primary system package entries (all non-Flatpak updates for the host distro).
  List<PackageUpdateEntry> get systemEntries => entries
      .where((e) => e.source != 'flatpak')
      .toList(growable: false);

  int get dnfCount => entries.where((e) => e.source == 'dnf').length;
  int get flatpakCount => entries.where((e) => e.source == 'flatpak').length;
  int get pacmanCount => entries.where((e) => e.source == 'pacman').length;
  int get aurCount => entries.where((e) => e.source == 'aur').length;
  int get aptCount => entries.where((e) => e.source == 'apt').length;
  int get totalCount => entries.length;

  PackageManagerResolution get resolvedManager => resolveSystemPackageManager(
    dnfAvailable: dnfAvailable,
    archAvailable: archAvailable,
    yayAvailable: yayAvailable,
    paruAvailable: paruAvailable,
    aptAvailable: aptAvailable,
    flatpakAvailable: flatpakAvailable,
    dnfCount: dnfCount,
    pacmanCount: pacmanCount,
    aurCount: aurCount,
    aptCount: aptCount,
    flatpakCount: flatpakCount,
  );

  SystemUpdatesState copyWith({
    List<PackageUpdateEntry>? entries,
    bool? loading,
    DateTime? lastChecked,
    bool? dnfAvailable,
    bool? flatpakAvailable,
    bool? archAvailable,
    bool? yayAvailable,
    bool? paruAvailable,
    bool? aptAvailable,
    String? error,
    bool clearError = false,
  }) {
    return SystemUpdatesState(
      entries: entries ?? this.entries,
      loading: loading ?? this.loading,
      lastChecked: lastChecked ?? this.lastChecked,
      dnfAvailable: dnfAvailable ?? this.dnfAvailable,
      flatpakAvailable: flatpakAvailable ?? this.flatpakAvailable,
      archAvailable: archAvailable ?? this.archAvailable,
      yayAvailable: yayAvailable ?? this.yayAvailable,
      paruAvailable: paruAvailable ?? this.paruAvailable,
      aptAvailable: aptAvailable ?? this.aptAvailable,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final systemUpdatesProvider =
    NotifierProvider<SystemUpdatesController, SystemUpdatesState>(
      SystemUpdatesController.new,
    );

/// Cached async reader for `dnf check-update -q` and `flatpak remote-ls
/// --updates`.
class SystemUpdatesController extends Notifier<SystemUpdatesState> {
  static const Duration _cacheTtl = Duration(minutes: 5);
  SystemUpdatesState _cached = const SystemUpdatesState();
  bool _checking = false;
  int _generation = 0;

  @override
  SystemUpdatesState build() {
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
      _checking = false;
    });
    final last = _cached.lastChecked;
    if (last == null || DateTime.now().difference(last) >= _cacheTtl) {
      scheduleMicrotask(() {
        if (ref.mounted && generation == _generation) {
          unawaited(refresh());
        }
      });
    }
    return _cached;
  }

  Future<void> refresh({bool includeFlatpak = true}) async {
    if (_checking) return;
    _checking = true;
    final generation = _generation;
    state = state.copyWith(loading: true, clearError: true);

    try {
      final dnfFuture = runDetached(
        'dnf',
        const <String>['check-update', '-q'],
        timeout: const Duration(seconds: 20),
        maxOutputBytes: 512 * 1024,
      );
      final flatpakFuture = includeFlatpak
          ? runDetached(
              'flatpak',
              const <String>[
                'remote-ls',
                '--updates',
                '--columns=application,version',
              ],
              timeout: const Duration(seconds: 20),
              maxOutputBytes: 256 * 1024,
            )
          : Future<DetachedResult>.value(const (exitCode: 0, stdout: ''));

      final (dnfRes, flatpakRes, checkRes, yayRes, paruRes, aptRes) = await (
        dnfFuture,
        flatpakFuture,
        runDetached(
          'checkupdates',
          const <String>[],
          timeout: const Duration(seconds: 20),
          maxOutputBytes: 512 * 1024,
        ),
        runDetached(
          'yay',
          const <String>['-Qua'],
          timeout: const Duration(seconds: 15),
          maxOutputBytes: 256 * 1024,
        ),
        runDetached(
          'paru',
          const <String>['-Qua'],
          timeout: const Duration(seconds: 15),
          maxOutputBytes: 256 * 1024,
        ),
        runDetached(
          'apt',
          const <String>['list', '--upgradable'],
          timeout: const Duration(seconds: 15),
          maxOutputBytes: 512 * 1024,
        ),
      ).wait;
      if (!ref.mounted || generation != _generation) return;

      final dnfAvailable = dnfRes.exitCode != 127;
      final flatpakAvailable = includeFlatpak ? flatpakRes.exitCode != 127 : false;
      final yayAvailable = yayRes.exitCode != 127;
      final paruAvailable = paruRes.exitCode != 127;
      final aptAvailable = aptRes.exitCode != 127;
      var effectiveCheck = checkRes;
      if (effectiveCheck.exitCode == 127) {
        effectiveCheck = await runDetached(
          'pacman',
          const <String>['-Qu'],
          timeout: const Duration(seconds: 10),
          maxOutputBytes: 256 * 1024,
        );
        if (!ref.mounted || generation != _generation) return;
      }
      final archAvailable =
          effectiveCheck.exitCode != 127 || yayAvailable || paruAvailable;

      // `dnf check-update` exits 100 when updates are available, 0 when none.
      final dnfEntries = (dnfRes.exitCode == 0 || dnfRes.exitCode == 100)
          ? parseDnfUpdates(dnfRes.stdout)
          : const <PackageUpdateEntry>[];
      final flatpakEntries = (includeFlatpak && flatpakRes.exitCode == 0)
          ? parseFlatpakUpdates(flatpakRes.stdout)
          : const <PackageUpdateEntry>[];
      final pacmanEntries = effectiveCheck.exitCode == 0
          ? parsePacmanUpdates(effectiveCheck.stdout, source: 'pacman')
          : const <PackageUpdateEntry>[];
      final aurRaw = yayRes.exitCode == 0
          ? yayRes.stdout
          : (paruRes.exitCode == 0 ? paruRes.stdout : '');
      final aurEntries = aurRaw.isNotEmpty
          ? parsePacmanUpdates(aurRaw, source: 'aur')
          : const <PackageUpdateEntry>[];
      final aptEntries = aptRes.exitCode == 0
          ? parseAptUpdates(aptRes.stdout)
          : const <PackageUpdateEntry>[];

      final next = SystemUpdatesState(
        entries: List<PackageUpdateEntry>.unmodifiable(<PackageUpdateEntry>[
          ...dnfEntries,
          ...pacmanEntries,
          ...aurEntries,
          ...aptEntries,
          ...flatpakEntries,
        ]),
        loading: false,
        lastChecked: DateTime.now(),
        dnfAvailable: dnfAvailable,
        flatpakAvailable: flatpakAvailable,
        archAvailable: archAvailable,
        yayAvailable: yayAvailable,
        paruAvailable: paruAvailable,
        aptAvailable: aptAvailable,
      );
      _cached = next;
      state = next;
    } on Object catch (error) {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(loading: false, error: error.toString());
      }
    } finally {
      if (generation == _generation) {
        _checking = false;
      }
    }
  }
}

enum ProcessSortBy { cpu, memory }

/// State for [topProcessesProvider].
@immutable
class TopProcessesState {
  const TopProcessesState({
    this.processes = const <ProcessEntry>[],
    this.sortBy = ProcessSortBy.cpu,
    this.maxRows = 10,
    this.loading = true,
    this.error,
  });

  final List<ProcessEntry> processes;
  final ProcessSortBy sortBy;
  final int maxRows;
  final bool loading;
  final String? error;

  TopProcessesState copyWith({
    List<ProcessEntry>? processes,
    ProcessSortBy? sortBy,
    int? maxRows,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return TopProcessesState(
      processes: processes ?? this.processes,
      sortBy: sortBy ?? this.sortBy,
      maxRows: maxRows ?? this.maxRows,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final topProcessesProvider =
    NotifierProvider<TopProcessesController, TopProcessesState>(
      TopProcessesController.new,
      isAutoDispose: true,
    );

/// Polls `ps` every 3s only while watched; supports sorting by CPU/RAM and
/// sending `SIGTERM` to a PID via `detached_run.dart`.
class TopProcessesController extends Notifier<TopProcessesState> {
  static const Duration _pollInterval = Duration(seconds: 3);

  Timer? _timer;
  bool _listened = true;
  bool _reading = false;
  int _generation = 0;

  @override
  TopProcessesState build() {
    _listened = true;
    _reading = false;
    final generation = ++_generation;

    ref.onCancel(() {
      _listened = false;
      _stopTimer();
    });

    ref.onResume(() {
      _listened = true;
      _startTimer(generation);
      unawaited(refresh());
    });

    ref.onDispose(() {
      _generation++;
      _stopTimer();
    });

    scheduleMicrotask(() {
      if (!ref.mounted || generation != _generation) return;
      _startTimer(generation);
      unawaited(refresh());
    });

    return const TopProcessesState();
  }

  void setSortBy(ProcessSortBy sortBy) {
    if (state.sortBy == sortBy) return;
    state = state.copyWith(sortBy: sortBy);
    unawaited(refresh());
  }

  void setMaxRows(int maxRows) {
    final clamped = maxRows.clamp(3, 12);
    if (state.maxRows == clamped) return;
    state = state.copyWith(maxRows: clamped);
    unawaited(refresh());
  }

  Future<bool> terminatePid(int pid) async {
    if (pid <= 1) return false;
    try {
      final result = await runDetached(
        'kill',
        <String>['-TERM', '$pid'],
        timeout: const Duration(seconds: 2),
      );
      if (result.exitCode == 0 && ref.mounted) {
        unawaited(refresh());
        return true;
      }
      return false;
    } on Object {
      return false;
    }
  }

  Future<void> refresh() async {
    final generation = _generation;
    if (_reading || !ref.mounted) return;
    _reading = true;
    try {
      final sortArg = state.sortBy == ProcessSortBy.memory
          ? '--sort=-pmem'
          : '--sort=-pcpu';
      final result = await runDetached(
        'ps',
        <String>['-eo', 'pid=,pcpu=,pmem=,comm=', sortArg],
        timeout: const Duration(seconds: 2),
        maxOutputBytes: 128 * 1024,
      );
      if (!ref.mounted || generation != _generation) return;
      if (result.exitCode != 0) {
        state = state.copyWith(
          loading: false,
          error: 'ps exited ${result.exitCode}',
        );
        return;
      }
      final parsed = parseTopProcesses(result.stdout, limit: state.maxRows);
      state = state.copyWith(
        processes: parsed,
        loading: false,
        clearError: true,
      );
    } on Object catch (error) {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(loading: false, error: error.toString());
      }
    } finally {
      if (generation == _generation) {
        _reading = false;
      }
    }
  }

  void _startTimer(int generation) {
    if (_timer != null || !_listened || !ref.mounted) return;
    _timer = Timer.periodic(_pollInterval, (_) {
      if (!ref.mounted || generation != _generation || !_listened) {
        _stopTimer();
        return;
      }
      unawaited(refresh());
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Static + slow-changing host specification state for [systemInfoProvider].
@immutable
class SystemInfoState {
  const SystemInfoState({
    this.os = const OsReleaseInfo(),
    this.kernel = '',
    this.uptimeSeconds = 0,
    this.cpuModel = '',
    this.ramTotalBytes = 0,
    this.loading = true,
  });

  final OsReleaseInfo os;
  final String kernel;
  final int uptimeSeconds;
  final String cpuModel;
  final int ramTotalBytes;
  final bool loading;

  String get uptimeLabel => formatUptime(uptimeSeconds);
}

final systemInfoProvider =
    NotifierProvider<SystemInfoController, SystemInfoState>(
      SystemInfoController.new,
      isAutoDispose: true,
    );

/// Reads OS release, kernel version (`uname -r`), uptime, CPU model, and RAM.
class SystemInfoController extends Notifier<SystemInfoState> {
  static const Duration _uptimeInterval = Duration(seconds: 30);

  Timer? _timer;
  bool _listened = true;
  int _generation = 0;

  @override
  SystemInfoState build() {
    _listened = true;
    final generation = ++_generation;

    ref.onCancel(() {
      _listened = false;
      _stopTimer();
    });

    ref.onResume(() {
      _listened = true;
      _startTimer(generation);
      unawaited(refresh());
    });

    ref.onDispose(() {
      _generation++;
      _stopTimer();
    });

    scheduleMicrotask(() {
      if (!ref.mounted || generation != _generation) return;
      _startTimer(generation);
      unawaited(refresh());
    });

    return const SystemInfoState();
  }

  Future<void> refresh() async {
    final generation = _generation;
    try {
      final osRaw = _readOrNull('/etc/os-release');
      final uptimeRaw = _readOrNull('/proc/uptime');
      final cpuRaw = _readOrNull('/proc/cpuinfo');
      final memRaw = _readOrNull('/proc/meminfo');
      final unameRes = await runDetached(
        'uname',
        const <String>['-r'],
        timeout: const Duration(seconds: 2),
      );
      if (!ref.mounted || generation != _generation) return;

      final os = osRaw != null ? parseOsRelease(osRaw) : const OsReleaseInfo();
      final uptime = uptimeRaw != null ? (parseUptimeSeconds(uptimeRaw) ?? 0) : 0;
      final cpuModel = cpuRaw != null ? (parseProcCpuModel(cpuRaw) ?? '') : '';
      final ramTotalBytes = memRaw != null
          ? SystemTelemetryParsers.parseProcMeminfo(memRaw).ramTotalBytes
          : 0;
      final kernel = unameRes.exitCode == 0 ? unameRes.stdout.trim() : '';

      state = SystemInfoState(
        os: os,
        kernel: kernel,
        uptimeSeconds: uptime,
        cpuModel: cpuModel,
        ramTotalBytes: ramTotalBytes,
        loading: false,
      );
    } on Object {
      if (ref.mounted && generation == _generation) {
        state = SystemInfoState(
          os: state.os,
          kernel: state.kernel,
          uptimeSeconds: state.uptimeSeconds,
          cpuModel: state.cpuModel,
          ramTotalBytes: state.ramTotalBytes,
          loading: false,
        );
      }
    }
  }

  void _startTimer(int generation) {
    if (_timer != null || !_listened || !ref.mounted) return;
    _timer = Timer.periodic(_uptimeInterval, (_) {
      if (!ref.mounted || generation != _generation || !_listened) {
        _stopTimer();
        return;
      }
      unawaited(refresh());
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  static String? _readOrNull(String path) {
    try {
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}
