/*===------- llvm/Config/llvm-config.h - llvm configuration -------*- C -*-===*/
/*                                                                            */
/* Part of the LLVM Project, under the Apache License v2.0 with LLVM          */
/* Exceptions.                                                                */
/* See https://llvm.org/LICENSE.txt for license information.                  */
/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception                    */
/*                                                                            */
/*===----------------------------------------------------------------------===*/

module llvm.c.config;

/* This file enumerates variables from the LLVM configuration so that they
   can be in exported headers and won't override package specific directives.
   This is a C header that can be included in the llvm-c headers. */

/* Declares each macro the header defines, so __traits(compiles, X) tells if X
   is defined, as #ifdef does. */
private string declareMacros(string Path)() {
  import std.algorithm, std.format, std.string;

  string ret;
  foreach (line; import(Path).splitLines()) {
    if (!line.startsWith("#define ")) {
      continue;
    }

    auto def = line["#define ".length .. $].findSplit(" ");
    ret ~= format!"enum %s = %s;\n"(def[0], toLiteral(def[2].strip()));
  }

  return ret;
}

/* Macros without a value are true. Booleans, integers and string literals
   keep their value, and anything else is a string. */
private string toLiteral(string value) {
  if (value.length == 0) {
    return "true";
  }

  import std.algorithm, std.ascii;
  if (value == "true" || value == "false" || value.all!isDigit
        || value[0] == '"') {
    return value;
  }

  import std.format;
  return format!"%(%s%)"([value]);
}

mixin(declareMacros!"llvm/Config/llvm-config.h"());
