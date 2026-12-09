// Pure C11 QuickJS-ng ABI bridge for Denial Shell Dart FFI.
// Compiles cleanly on x86_64 and aarch64 with zero C++ dependencies.

#define _POSIX_C_SOURCE 200809L

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "quickjs.h"

#if defined(__GNUC__) || defined(__clang__)
#define DQJS_EXPORT __attribute__((visibility("default")))
#else
#define DQJS_EXPORT
#endif

enum {
  DQJS_OK = 0,
  DQJS_ERR_JS = 1,
  DQJS_ERR_TIMEOUT = 2,
  DQJS_ERR_OOM = 3,
  DQJS_ERR_ARG = 4,
};

typedef struct DenialQjsHandle {
  JSRuntime* rt;
  JSContext* ctx;
  uint64_t deadline_ns;
  uint64_t timeout_ms;
  int timed_out;
} DenialQjsHandle;

static uint64_t dqjs_now_ns(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return 0;
  }
  return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static char* dqjs_strdup_local(const char* s) {
  if (!s) s = "";
  size_t len = strlen(s);
  char* out = (char*)malloc(len + 1);
  if (!out) return NULL;
  memcpy(out, s, len + 1);
  return out;
}

static int dqjs_interrupt_cb(JSContext* ctx, void* opaque) {
  (void)ctx;
  DenialQjsHandle* h = (DenialQjsHandle*)opaque;
  if (!h || h->deadline_ns == 0) return 0;
  if (dqjs_now_ns() >= h->deadline_ns) {
    h->timed_out = 1;
    return 1;
  }
  return 0;
}

static void dqjs_arm_deadline(DenialQjsHandle* h) {
  h->timed_out = 0;
  if (h->timeout_ms > 0) {
    h->deadline_ns = dqjs_now_ns() + h->timeout_ms * 1000000ULL;
  } else {
    h->deadline_ns = 0;
  }
}

static void dqjs_disarm_deadline(DenialQjsHandle* h) {
  h->deadline_ns = 0;
}

static char* dqjs_format_exception(DenialQjsHandle* h) {
  JSContext* ctx = h->ctx;
  JSValue exc = JS_GetException(ctx);
  const char* msg = JS_ToCString(ctx, exc);
  const char* stack = NULL;
  JSValue stack_val = JS_UNDEFINED;
  if (JS_IsObject(exc)) {
    stack_val = JS_GetPropertyStr(ctx, exc, "stack");
    if (!JS_IsUndefined(stack_val) && !JS_IsNull(stack_val)) {
      stack = JS_ToCString(ctx, stack_val);
    }
  }
  const char* m = msg ? msg : "Unknown JS exception";
  char* result = NULL;
  if (stack && stack[0] != '\0') {
    size_t total = strlen(m) + strlen(stack) + 4;
    result = (char*)malloc(total);
    if (result) {
      snprintf(result, total, "%s\n%s", m, stack);
    }
  } else {
    result = dqjs_strdup_local(m);
  }
  if (stack) JS_FreeCString(ctx, stack);
  JS_FreeValue(ctx, stack_val);
  if (msg) JS_FreeCString(ctx, msg);
  JS_FreeValue(ctx, exc);
  return result;
}

static int32_t dqjs_classify_error(DenialQjsHandle* h, char** out_error) {
  char* msg = dqjs_format_exception(h);
  if (h->timed_out) {
    if (msg) free(msg);
    char buf[128];
    snprintf(
        buf,
        sizeof(buf),
        "Script execution timed out after %llu ms",
        (unsigned long long)h->timeout_ms);
    if (out_error) *out_error = dqjs_strdup_local(buf);
    return DQJS_ERR_TIMEOUT;
  }
  if (msg && strstr(msg, "out of memory") != NULL) {
    if (out_error) {
      *out_error = msg;
    } else {
      free(msg);
    }
    return DQJS_ERR_OOM;
  }
  if (out_error) {
    *out_error = msg ? msg : dqjs_strdup_local("JavaScript execution failed");
  } else if (msg) {
    free(msg);
  }
  return DQJS_ERR_JS;
}

static int32_t dqjs_drain_jobs(DenialQjsHandle* h, char** out_error) {
  JSContext* ctx1 = NULL;
  int steps = 0;
  for (;;) {
    int rc = JS_ExecutePendingJob(h->rt, &ctx1);
    if (rc == 0) return DQJS_OK;
    if (rc < 0) {
      return dqjs_classify_error(h, out_error);
    }
    if (h->deadline_ns > 0 && dqjs_now_ns() >= h->deadline_ns) {
      h->timed_out = 1;
      if (out_error) {
        char buf[128];
        snprintf(
            buf,
            sizeof(buf),
            "Script async job timed out after %llu ms",
            (unsigned long long)h->timeout_ms);
        *out_error = dqjs_strdup_local(buf);
      }
      return DQJS_ERR_TIMEOUT;
    }
    if (++steps > 4096) {
      if (out_error) *out_error = dqjs_strdup_local("Pending job limit exceeded");
      return DQJS_ERR_TIMEOUT;
    }
  }
}

static int32_t dqjs_stringify_result(
    DenialQjsHandle* h,
    JSValue val,
    char** out_json,
    char** out_error) {
  if (JS_IsUndefined(val)) {
    JS_FreeValue(h->ctx, val);
    if (out_json) *out_json = dqjs_strdup_local("null");
    return DQJS_OK;
  }
  JSValue json_val = JS_JSONStringify(h->ctx, val, JS_UNDEFINED, JS_UNDEFINED);
  JS_FreeValue(h->ctx, val);
  if (JS_IsException(json_val)) {
    return dqjs_classify_error(h, out_error);
  }
  if (JS_IsUndefined(json_val)) {
    JS_FreeValue(h->ctx, json_val);
    if (out_json) *out_json = dqjs_strdup_local("null");
    return DQJS_OK;
  }
  const char* s = JS_ToCString(h->ctx, json_val);
  if (!s) {
    JS_FreeValue(h->ctx, json_val);
    if (out_error) *out_error = dqjs_strdup_local("Failed converting JSON result");
    return DQJS_ERR_JS;
  }
  if (out_json) *out_json = dqjs_strdup_local(s);
  JS_FreeCString(h->ctx, s);
  JS_FreeValue(h->ctx, json_val);
  return DQJS_OK;
}

DQJS_EXPORT int32_t dqjs_abi_version(void) {
  return 1;
}

DQJS_EXPORT void* dqjs_alloc(size_t size) {
  return calloc(1, size == 0 ? 1 : size);
}

DQJS_EXPORT void dqjs_free(void* ptr) {
  free(ptr);
}

DQJS_EXPORT void dqjs_free_str(char* s) {
  free(s);
}

DQJS_EXPORT void* dqjs_create(size_t memory_limit_bytes, size_t max_stack_bytes) {
  DenialQjsHandle* h = (DenialQjsHandle*)calloc(1, sizeof(DenialQjsHandle));
  if (!h) return NULL;
  h->rt = JS_NewRuntime();
  if (!h->rt) {
    free(h);
    return NULL;
  }
  if (memory_limit_bytes > 0) {
    JS_SetMemoryLimit(h->rt, memory_limit_bytes);
  }
  if (max_stack_bytes > 0) {
    JS_SetMaxStackSize(h->rt, max_stack_bytes);
  }
  h->timeout_ms = 250;
  JS_SetInterruptHandler(h->rt, dqjs_interrupt_cb, h);
  h->ctx = JS_NewContext(h->rt);
  if (!h->ctx) {
    JS_FreeRuntime(h->rt);
    free(h);
    return NULL;
  }
  return h;
}

DQJS_EXPORT void dqjs_destroy(void* handle) {
  DenialQjsHandle* h = (DenialQjsHandle*)handle;
  if (!h) return;
  if (h->rt) {
    /* Force any remaining pending jobs to abort immediately before freeing the
       context/runtime so QuickJS-ng does not leak or assert on non-empty jobs. */
    h->timeout_ms = 1;
    h->deadline_ns = 1;
    h->timed_out = 1;
    JSContext* ctx1 = NULL;
    int guard = 0;
    while (JS_IsJobPending(h->rt) && guard++ < 4096) {
      int rc = JS_ExecutePendingJob(h->rt, &ctx1);
      if (rc == 0) break;
      if (rc < 0 && ctx1) {
        JSValue exc = JS_GetException(ctx1);
        JS_FreeValue(ctx1, exc);
      }
    }
    dqjs_disarm_deadline(h);
  }
  if (h->ctx) JS_FreeContext(h->ctx);
  if (h->rt) JS_FreeRuntime(h->rt);
  free(h);
}

DQJS_EXPORT void dqjs_set_timeout_ms(void* handle, uint64_t timeout_ms) {
  DenialQjsHandle* h = (DenialQjsHandle*)handle;
  if (!h) return;
  h->timeout_ms = timeout_ms;
}

DQJS_EXPORT int32_t dqjs_set_global_json(
    void* handle,
    const char* name,
    const char* json_str,
    char** out_error) {
  if (out_error) *out_error = NULL;
  DenialQjsHandle* h = (DenialQjsHandle*)handle;
  if (!h || !h->ctx || !name || !json_str) {
    if (out_error) *out_error = dqjs_strdup_local("Invalid argument");
    return DQJS_ERR_ARG;
  }
  JS_UpdateStackTop(h->rt);
  dqjs_arm_deadline(h);
  JSValue parsed = JS_ParseJSON(h->ctx, json_str, strlen(json_str), "<global>");
  if (JS_IsException(parsed)) {
    int32_t err = dqjs_classify_error(h, out_error);
    dqjs_disarm_deadline(h);
    return err;
  }
  JSValue global = JS_GetGlobalObject(h->ctx);
  int rc = JS_SetPropertyStr(h->ctx, global, name, parsed);
  JS_FreeValue(h->ctx, global);
  if (rc < 0) {
    int32_t err = dqjs_classify_error(h, out_error);
    dqjs_disarm_deadline(h);
    return err;
  }
  dqjs_disarm_deadline(h);
  return DQJS_OK;
}

DQJS_EXPORT int32_t dqjs_eval_json(
    void* handle,
    const char* code,
    const char* filename,
    char** out_json,
    char** out_error) {
  if (out_json) *out_json = NULL;
  if (out_error) *out_error = NULL;
  DenialQjsHandle* h = (DenialQjsHandle*)handle;
  if (!h || !h->ctx || !code) {
    if (out_error) *out_error = dqjs_strdup_local("Invalid argument");
    return DQJS_ERR_ARG;
  }
  const char* fname = (filename && filename[0]) ? filename : "<eval>";
  JS_UpdateStackTop(h->rt);
  dqjs_arm_deadline(h);
  JSValue val = JS_Eval(h->ctx, code, strlen(code), fname, JS_EVAL_TYPE_GLOBAL);
  if (JS_IsException(val)) {
    int32_t err = dqjs_classify_error(h, out_error);
    dqjs_disarm_deadline(h);
    return err;
  }
  int32_t job_rc = dqjs_drain_jobs(h, out_error);
  if (job_rc != DQJS_OK) {
    dqjs_disarm_deadline(h);
    JS_FreeValue(h->ctx, val);
    return job_rc;
  }
  int32_t str_rc = dqjs_stringify_result(h, val, out_json, out_error);
  dqjs_disarm_deadline(h);
  return str_rc;
}

DQJS_EXPORT int32_t dqjs_call_json(
    void* handle,
    const char* fn_name,
    const char* arg_json,
    char** out_json,
    char** out_error) {
  if (out_json) *out_json = NULL;
  if (out_error) *out_error = NULL;
  DenialQjsHandle* h = (DenialQjsHandle*)handle;
  if (!h || !h->ctx || !fn_name) {
    if (out_error) *out_error = dqjs_strdup_local("Invalid argument");
    return DQJS_ERR_ARG;
  }
  const char* arg_str = (arg_json && arg_json[0]) ? arg_json : "null";
  JS_UpdateStackTop(h->rt);
  JSValue arg = JS_ParseJSON(h->ctx, arg_str, strlen(arg_str), "<arg>");
  if (JS_IsException(arg)) {
    return dqjs_classify_error(h, out_error);
  }
  JSValue global = JS_GetGlobalObject(h->ctx);
  JSValue fn = JS_GetPropertyStr(h->ctx, global, fn_name);
  if (JS_IsException(fn)) {
    JS_FreeValue(h->ctx, global);
    JS_FreeValue(h->ctx, arg);
    return dqjs_classify_error(h, out_error);
  }
  if (!JS_IsFunction(h->ctx, fn)) {
    JS_FreeValue(h->ctx, fn);
    JS_FreeValue(h->ctx, global);
    JS_FreeValue(h->ctx, arg);
    if (out_error) *out_error = dqjs_strdup_local("Target property is not a function");
    return DQJS_ERR_JS;
  }
  dqjs_arm_deadline(h);
  JSValue val = JS_Call(h->ctx, fn, global, 1, &arg);
  JS_FreeValue(h->ctx, fn);
  JS_FreeValue(h->ctx, global);
  JS_FreeValue(h->ctx, arg);
  if (JS_IsException(val)) {
    int32_t err = dqjs_classify_error(h, out_error);
    dqjs_disarm_deadline(h);
    return err;
  }
  int32_t job_rc = dqjs_drain_jobs(h, out_error);
  if (job_rc != DQJS_OK) {
    dqjs_disarm_deadline(h);
    JS_FreeValue(h->ctx, val);
    return job_rc;
  }
  int32_t str_rc = dqjs_stringify_result(h, val, out_json, out_error);
  dqjs_disarm_deadline(h);
  return str_rc;
}

DQJS_EXPORT uint64_t dqjs_memory_usage(void* handle) {
  DenialQjsHandle* h = (DenialQjsHandle*)handle;
  if (!h || !h->rt) return 0;
  JSMemoryUsage usage;
  memset(&usage, 0, sizeof(usage));
  JS_ComputeMemoryUsage(h->rt, &usage);
  return usage.malloc_size > 0 ? (uint64_t)usage.malloc_size : 0;
}
