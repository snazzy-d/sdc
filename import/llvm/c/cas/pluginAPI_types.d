/*===----------------------------------------------------------------------===*\
|*                                                                            *|
|* Part of the LLVM Project, under the Apache License v2.0 with LLVM          *|
|* Exceptions.                                                                *|
|* See https://llvm.org/LICENSE.txt for license information.                  *|
|* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception                    *|
|*                                                                            *|
|*===----------------------------------------------------------------------===*|
|*                                                                            *|
|* The types for the LLVM CAS plugin API.                                     *|
|* The API is experimental and subject to change.                             *|
|*                                                                            *|
\*===----------------------------------------------------------------------===*/

module llvm.c.cas.pluginAPI_types;

public import core.stdc.stddef;
public import core.stdc.stdint;

extern(C) nothrow:

enum LLCAS_VERSION_MAJOR = 0;
enum LLCAS_VERSION_MINOR = 3;

struct __llcas_cas_options_s {}
alias llcas_cas_options_t = __llcas_cas_options_s*;
struct __llcas_cas_s {}
alias llcas_cas_t = __llcas_cas_s*;
struct __llcas_cancellable_s {}
alias llcas_cancellable_t = __llcas_cancellable_s*;

/**
 * Digest hash bytes.
 */
struct llcas_digest_t {
  const(ubyte)* data;
  size_t size;
}

/**
 * Data buffer for stored CAS objects.
 */
struct llcas_data_t {
  const(void)* data;
  size_t size;
}

/**
 * Identifier for a CAS object.
 */
struct llcas_objectid_t {
  ulong opaque;
}

/**
 * A loaded CAS object.
 */
struct llcas_loaded_object_t {
  ulong opaque;
}

/**
 * Object references for a CAS object.
 */
struct llcas_object_refs_t {
  ulong opaque_b;
  ulong opaque_e;
}

/**
 * Return values for a load operation.
 */
enum llcas_lookup_result_t {
  /**
   * The object was found.
   */
  SUCCESS = 0,

  /**
   * The object was not found.
   */
  NOTFOUND = 1,

  /**
   * An error occurred.
   */
  ERROR = 2,
}

/**
 * Return values for \c llcas_cas_validate_if_needed and
 * \c llcas_cas_recover_ondisk_data.
 */
enum llcas_validation_result_t {
  /**
   * The data is valid.
   */
  VALID = 0,

  /**
   * The data was invalid, but was recovered.
   */
  RECOVERED = 1,

  /**
   * Validation or recovery was skipped, as it was not needed.
   */
  SKIPPED = 2,

  /**
   * An error occurred.
   */
  ERROR = 3,
}

/**
 * Callback for \c llcas_cas_load_object_async.
 *
 * \param ctx pointer passed through from the \c llcas_cas_load_object_async
 * call.
 * \param error message if an error occurred. If set, the memory it points to
 * needs to be released via \c llcas_string_dispose.
 */
alias llcas_cas_load_object_cb = void function(void* ctx, llcas_lookup_result_t,
                                               llcas_loaded_object_t, char* error);

/**
 * Callback for \c llcas_actioncache_get_for_digest_async.
 *
 * \param ctx pointer passed through from the
 * \c llcas_actioncache_get_for_digest_async call.
 * \param error message if an error occurred. If set, the memory it points to
 * needs to be released via \c llcas_string_dispose.
 */
alias llcas_actioncache_get_cb = void function(void* ctx, llcas_lookup_result_t,
                                               llcas_objectid_t, char* error);

/**
 * Callback for \c llcas_actioncache_put_for_digest_async.
 *
 * \param ctx pointer passed through from the
 * \c llcas_actioncache_put_for_digest_async call.
 * \param error message if an error occurred. If set, the memory it points to
 * needs to be released via \c llcas_string_dispose.
 */
alias llcas_actioncache_put_cb = void function(void* ctx, bool failed, char* error);
