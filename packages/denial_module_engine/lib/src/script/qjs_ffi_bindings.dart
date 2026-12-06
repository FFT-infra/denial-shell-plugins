/// Pure `dart:ffi` bindings to `libdenial_qjs.so` (QuickJS-ng C11 ABI bridge).
///
/// Uses `dqjs_alloc`/`dqjs_free` exported by `libdenial_qjs.so` so zero external
/// `package:ffi` dependency is required.
library;

import 'dart:convert';
import 'dart:ffi';

/// Status codes returned by `dqjs_eval_json` / `dqjs_call_json`.
enum QjsEvalStatus {
  ok(0),
  jsError(1),
  timeout(2),
  oom(3),
  invalidArg(4),
  runtimeUnavailable(-1);

  const QjsEvalStatus(this.code);
  final int code;

  static QjsEvalStatus fromCode(int code) {
    for (final v in values) {
      if (v.code == code) return v;
    }
    return QjsEvalStatus.jsError;
  }
}

/// Outcome of evaluating or calling a JS function inside QuickJS-ng.
class QjsEvalResult {
  const QjsEvalResult({
    required this.status,
    this.value,
    this.error,
    this.memoryUsageBytes = 0,
  });

  final QjsEvalStatus status;
  final Object? value;
  final String? error;
  final int memoryUsageBytes;

  bool get isOk => status == QjsEvalStatus.ok;
}

typedef _AbiVersionNative = Int32 Function();
typedef _AbiVersionDart = int Function();

typedef _AllocNative = Pointer<Uint8> Function(Size size);
typedef _AllocDart = Pointer<Uint8> Function(int size);

typedef _FreeNative = Void Function(Pointer<Void> ptr);
typedef _FreeDart = void Function(Pointer<Void> ptr);

typedef _FreeStrNative = Void Function(Pointer<Uint8> s);
typedef _FreeStrDart = void Function(Pointer<Uint8> s);

typedef _CreateNative = Pointer<Void> Function(Size memLimit, Size maxStack);
typedef _CreateDart = Pointer<Void> Function(int memLimit, int maxStack);

typedef _DestroyNative = Void Function(Pointer<Void> handle);
typedef _DestroyDart = void Function(Pointer<Void> handle);

typedef _SetTimeoutNative = Void Function(Pointer<Void> handle, Uint64 ms);
typedef _SetTimeoutDart = void Function(Pointer<Void> handle, int ms);

typedef _SetGlobalJsonNative =
    Int32 Function(
      Pointer<Void> handle,
      Pointer<Uint8> name,
      Pointer<Uint8> jsonStr,
      Pointer<Pointer<Uint8>> outErr,
    );
typedef _SetGlobalJsonDart =
    int Function(
      Pointer<Void> handle,
      Pointer<Uint8> name,
      Pointer<Uint8> jsonStr,
      Pointer<Pointer<Uint8>> outErr,
    );

typedef _EvalJsonNative =
    Int32 Function(
      Pointer<Void> handle,
      Pointer<Uint8> code,
      Pointer<Uint8> filename,
      Pointer<Pointer<Uint8>> outJson,
      Pointer<Pointer<Uint8>> outErr,
    );
typedef _EvalJsonDart =
    int Function(
      Pointer<Void> handle,
      Pointer<Uint8> code,
      Pointer<Uint8> filename,
      Pointer<Pointer<Uint8>> outJson,
      Pointer<Pointer<Uint8>> outErr,
    );

typedef _MemoryUsageNative = Uint64 Function(Pointer<Void> handle);
typedef _MemoryUsageDart = int Function(Pointer<Void> handle);

class _QjsSymbols {
  _QjsSymbols(DynamicLibrary lib)
    : abiVersion = lib.lookupFunction<_AbiVersionNative, _AbiVersionDart>(
        'dqjs_abi_version',
      ),
      alloc = lib.lookupFunction<_AllocNative, _AllocDart>('dqjs_alloc'),
      freePtr = lib.lookupFunction<_FreeNative, _FreeDart>('dqjs_free'),
      freeStr = lib.lookupFunction<_FreeStrNative, _FreeStrDart>(
        'dqjs_free_str',
      ),
      create = lib.lookupFunction<_CreateNative, _CreateDart>('dqjs_create'),
      destroy = lib.lookupFunction<_DestroyNative, _DestroyDart>(
        'dqjs_destroy',
      ),
      setTimeoutMs = lib.lookupFunction<_SetTimeoutNative, _SetTimeoutDart>(
        'dqjs_set_timeout_ms',
      ),
      setGlobalJson = lib
          .lookupFunction<_SetGlobalJsonNative, _SetGlobalJsonDart>(
            'dqjs_set_global_json',
          ),
      evalJson = lib.lookupFunction<_EvalJsonNative, _EvalJsonDart>(
        'dqjs_eval_json',
      ),
      callJson = lib.lookupFunction<_EvalJsonNative, _EvalJsonDart>(
        'dqjs_call_json',
      ),
      memoryUsage = lib.lookupFunction<_MemoryUsageNative, _MemoryUsageDart>(
        'dqjs_memory_usage',
      );

  final _AbiVersionDart abiVersion;
  final _AllocDart alloc;
  final _FreeDart freePtr;
  final _FreeStrDart freeStr;
  final _CreateDart create;
  final _DestroyDart destroy;
  final _SetTimeoutDart setTimeoutMs;
  final _SetGlobalJsonDart setGlobalJson;
  final _EvalJsonDart evalJson;
  final _EvalJsonDart callJson;
  final _MemoryUsageDart memoryUsage;
}

/// Thin FFI wrapper around a single isolated `JSRuntime` + `JSContext`.
class QjsNativeEngine {
  QjsNativeEngine._(this._sym, this._handle);

  static const int expectedAbiVersion = 1;

  final _QjsSymbols _sym;
  Pointer<Void> _handle;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  /// Opens [libraryPath] and creates a QuickJS-ng runtime capped at
  /// [memoryLimitBytes] and [maxStackBytes], returning `null` if opening fails.
  static QjsNativeEngine? open({
    required String libraryPath,
    int memoryLimitBytes = 16 * 1024 * 1024,
    int maxStackBytes = 512 * 1024,
    int timeoutMs = 250,
  }) {
    final lib = DynamicLibrary.open(libraryPath);
    final sym = _QjsSymbols(lib);
    final abi = sym.abiVersion();
    if (abi != expectedAbiVersion) {
      throw StateError(
        'Incompatible libdenial_qjs.so ABI $abi (expected $expectedAbiVersion)',
      );
    }
    final handle = sym.create(memoryLimitBytes, maxStackBytes);
    if (handle == nullptr) {
      throw StateError('dqjs_create returned null');
    }
    sym.setTimeoutMs(handle, timeoutMs);
    return QjsNativeEngine._(sym, handle);
  }

  void setTimeoutMs(int timeoutMs) {
    if (_disposed) return;
    _sym.setTimeoutMs(_handle, timeoutMs < 0 ? 0 : timeoutMs);
  }

  int memoryUsageBytes() {
    if (_disposed) return 0;
    return _sym.memoryUsage(_handle);
  }

  /// Parses [jsonValue] in C and assigns it to `globalThis[name]`.
  QjsEvalResult setGlobalJson(String name, Object? jsonValue) {
    if (_disposed) {
      return const QjsEvalResult(
        status: QjsEvalStatus.runtimeUnavailable,
        error: 'Engine disposed',
      );
    }
    final namePtr = _toCString(name);
    final jsonPtr = _toCString(jsonEncode(jsonValue));
    final outErrPtr = _sym.alloc(sizeOf<Pointer<Uint8>>()).cast<Pointer<Uint8>>();
    outErrPtr.value = nullptr;
    try {
      final rc = _sym.setGlobalJson(_handle, namePtr, jsonPtr, outErrPtr);
      final err = _takeCString(outErrPtr.value);
      return QjsEvalResult(
        status: QjsEvalStatus.fromCode(rc),
        error: err,
        memoryUsageBytes: memoryUsageBytes(),
      );
    } finally {
      _sym.freePtr(namePtr.cast<Void>());
      _sym.freePtr(jsonPtr.cast<Void>());
      _sym.freePtr(outErrPtr.cast<Void>());
    }
  }

  /// Evaluates JS [code] in global scope and decodes its JSON result.
  QjsEvalResult evalJson(String code, {String filename = '<eval>'}) {
    if (_disposed) {
      return const QjsEvalResult(
        status: QjsEvalStatus.runtimeUnavailable,
        error: 'Engine disposed',
      );
    }
    final codePtr = _toCString(code);
    final filePtr = _toCString(filename);
    final outJsonPtr =
        _sym.alloc(sizeOf<Pointer<Uint8>>()).cast<Pointer<Uint8>>();
    final outErrPtr =
        _sym.alloc(sizeOf<Pointer<Uint8>>()).cast<Pointer<Uint8>>();
    outJsonPtr.value = nullptr;
    outErrPtr.value = nullptr;
    try {
      final rc = _sym.evalJson(
        _handle,
        codePtr,
        filePtr,
        outJsonPtr,
        outErrPtr,
      );
      return _decodeCallResult(rc, outJsonPtr.value, outErrPtr.value);
    } finally {
      _sym.freePtr(codePtr.cast<Void>());
      _sym.freePtr(filePtr.cast<Void>());
      _sym.freePtr(outJsonPtr.cast<Void>());
      _sym.freePtr(outErrPtr.cast<Void>());
    }
  }

  /// Calls global JS function [functionName] with JSON-encoded [arg] and
  /// decodes its return value.
  QjsEvalResult callJson(String functionName, Object? arg) {
    if (_disposed) {
      return const QjsEvalResult(
        status: QjsEvalStatus.runtimeUnavailable,
        error: 'Engine disposed',
      );
    }
    final fnPtr = _toCString(functionName);
    final argPtr = _toCString(jsonEncode(arg));
    final outJsonPtr =
        _sym.alloc(sizeOf<Pointer<Uint8>>()).cast<Pointer<Uint8>>();
    final outErrPtr =
        _sym.alloc(sizeOf<Pointer<Uint8>>()).cast<Pointer<Uint8>>();
    outJsonPtr.value = nullptr;
    outErrPtr.value = nullptr;
    try {
      final rc = _sym.callJson(_handle, fnPtr, argPtr, outJsonPtr, outErrPtr);
      return _decodeCallResult(rc, outJsonPtr.value, outErrPtr.value);
    } finally {
      _sym.freePtr(fnPtr.cast<Void>());
      _sym.freePtr(argPtr.cast<Void>());
      _sym.freePtr(outJsonPtr.cast<Void>());
      _sym.freePtr(outErrPtr.cast<Void>());
    }
  }

  QjsEvalResult _decodeCallResult(
    int rc,
    Pointer<Uint8> jsonPtr,
    Pointer<Uint8> errPtr,
  ) {
    final jsonStr = _takeCString(jsonPtr);
    final errStr = _takeCString(errPtr);
    final status = QjsEvalStatus.fromCode(rc);
    Object? decoded;
    if (status == QjsEvalStatus.ok && jsonStr != null && jsonStr.isNotEmpty) {
      try {
        decoded = jsonDecode(jsonStr);
      } on FormatException catch (e) {
        return QjsEvalResult(
          status: QjsEvalStatus.jsError,
          error: 'Invalid JSON from script bridge: ${e.message}',
          memoryUsageBytes: memoryUsageBytes(),
        );
      }
    }
    return QjsEvalResult(
      status: status,
      value: decoded,
      error: errStr,
      memoryUsageBytes: memoryUsageBytes(),
    );
  }

  Pointer<Uint8> _toCString(String text) {
    final bytes = utf8.encode(text);
    final ptr = _sym.alloc(bytes.length + 1);
    final list = ptr.asTypedList(bytes.length + 1);
    list.setRange(0, bytes.length, bytes);
    list[bytes.length] = 0;
    return ptr;
  }

  String? _takeCString(Pointer<Uint8> ptr) {
    if (ptr == nullptr) return null;
    try {
      var len = 0;
      while (ptr[len] != 0) {
        len++;
      }
      if (len == 0) return '';
      return utf8.decode(ptr.asTypedList(len), allowMalformed: true);
    } finally {
      _sym.freeStr(ptr);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final h = _handle;
    _handle = nullptr;
    if (h != nullptr) {
      _sym.destroy(h);
    }
  }
}
