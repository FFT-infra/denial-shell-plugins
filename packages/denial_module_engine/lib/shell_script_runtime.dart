/// Pure-Dart QuickJS-ng FFI script runtime and Isolate sandbox for Denial Shell.
library;

import 'src/script/shell_script_manager.dart';

export 'src/script/qjs_ffi_bindings.dart';
export 'src/script/qjs_library_locator.dart';
export 'src/script/script_directory_watcher.dart';
export 'src/script/script_host_capabilities.dart';
export 'src/script/script_host_http_stream.dart';
export 'src/script/script_host_net_dbus.dart'
    show
        ScriptHostDnsLookup,
        buildScriptDbusCallArgs,
        executeScriptHttpFetch,
        filterRedirectHeaders,
        isLoopbackHttpHost,
        isSameHttpOrigin,
        sanitizeScriptHttpMethod,
        validateScriptHttpUri,
        validateScriptHttpUriWithDns;
export 'src/script/script_isolate_sandbox.dart';
export 'src/script/script_launcher_models.dart';
export 'src/script/script_module_loader.dart';
export 'src/script/script_output_guard.dart';
export 'src/script/script_pack_installer.dart';
export 'src/script/script_pack_spec.dart';
export 'src/script/script_permissions_store.dart';
export 'src/script/script_preset_cloner.dart';
export 'src/script/script_storage.dart';
export 'src/script/script_try_on_controller.dart';
export 'src/script/shell_script_manager.dart';

/// Process-wide QuickJS-ng script pack manager shared by `ShellRuntimeController`,
/// `ShellActionHandlersHost`, and `BarIpcCommandDispatcher`.
final ShellScriptManager shellScriptManager = ShellScriptManager();
