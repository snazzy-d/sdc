/**
 * Translates the llvm-c headers into the D bindings in import/llvm/c.
 *
 * Usage: rdmd -Isrc tools/llvm_c_translate.d <LLVM include dir> <import dir>
 *
 * tools/llvm_c_regenerate runs it on the installed LLVM by default.
 *
 * The include dir is the one of an LLVM install, or llvm/include in an LLVM
 * source tree, where the CMake templates stand for the generated headers.
 *
 * The headers are preprocessed as a C compiler would, except for what depends
 * on how LLVM is built: the configuration macros and the X-macro lists are
 * left for the bindings to read from the LLVM headers when they are compiled.
 * Constants become enums. The comments and the layout of the headers are
 * preserved, so the bindings can be diffed against them.
 */
module llvm_c_translate;

import container.set;

import std.algorithm;
import std.array;
import std.ascii;
import std.conv;
import std.exception;
import std.file;
import std.path;
import std.range;
import std.regex;
import std.stdio;
import std.string;

// The headers out of llvm-c that have a hand written binding.
enum HandWritten = ["llvm/Config/llvm-config.h": "llvm.c.config"];

// The druntime modules for the headers of the C library, bool is builtin.
enum CLibrary = [
	"inttypes.h": "core.stdc.inttypes",
	"stdbool.h": "",
	"stddef.h": "core.stdc.stddef",
	"stdint.h": "core.stdc.stdint",
	"stdlib.h": "core.stdc.stdlib",
	"sys/types.h": "core.sys.posix.sys.types",
];

// Feature checks count as true, what they guard is translated or dropped.
immutable FeatureChecks = ["__has_attribute", "__has_feature"];

// Compiles each pattern once.
auto re(string Pattern, string Flags = "")() {
	static Regex!char r;
	static bool compiled;
	if (!compiled) {
		r = regex(Pattern, Flags);
		compiled = true;
	}

	return r;
}

enum Kind {
	Code,
	Comment,
	Directive,
}

struct Segment {
	Kind kind;
	string text;
}

// Splits C code into comments, preprocessor directives and the rest.
Segment[] scan(string s) {
	Segment[] ret;
	size_t start = 0;
	size_t i = 0;

	void cut(Kind kind, size_t end) {
		if (start < i) {
			ret ~= Segment(Kind.Code, s[start .. i]);
		}

		ret ~= Segment(kind, s[i .. end]);
		start = i = end;
	}

	while (i < s.length) {
		auto rest = s[i .. $];
		if (rest.startsWith("/*")) {
			auto e = rest.indexOf("*/");
			enforce(e >= 0, "Unterminated comment.");
			cut(Kind.Comment, i + e + 2);
		} else if (rest.startsWith("//")) {
			auto e = rest.indexOf('\n');
			cut(Kind.Comment, e < 0 ? s.length : i + e);
		} else if (
			s[i] == '#'
				&& s[s[0 .. i].lastIndexOf('\n') + 1 .. i].strip().empty) {
			// Directives run to the end of the line, continuations included.
			auto e = i;
			while (e < s.length && s[e] != '\n') {
				e += s[e] == '\\' ? 2 : 1;
			}

			cut(Kind.Directive, min(e, s.length));
		} else {
			i = s[i] == '"' ? skipString(s, i) : i + 1;
		}
	}

	if (start < s.length) {
		ret ~= Segment(Kind.Code, s[start .. $]);
	}

	return ret;
}

// The position after the string literal at i.
size_t skipString(string s, size_t i) {
	for (i++; s[i] != '"'; i++) {
		i += s[i] == '\\';
	}

	return i + 1;
}

string codeOf(string s) {
	return scan(s).filter!(s => s.kind == Kind.Code).map!(s => s.text).join();
}

size_t columnOf(string s, size_t i) {
	return i - (s[0 .. i].lastIndexOf('\n') + 1);
}

size_t indentOf(string s) {
	return s.length - s.stripLeft(' ').length;
}

// Moves the first line to column 0, keeping the layout of the others.
string dedent(string s) {
	s = s[s[0 .. s.length - s.stripLeft().length].lastIndexOf('\n') + 1 .. $];
	auto lines = s.split('\n');
	auto n = indentOf(lines[0]);
	foreach (ref l; lines) {
		l = l[min(n, indentOf(l)) .. $];
	}

	return lines.join('\n').stripRight();
}

// The column of the last paren the line leaves open, or -1.
ptrdiff_t openParen(string line) {
	ptrdiff_t[] open;
	foreach (i, c; line) {
		if (c == '(') {
			open ~= i;
		} else if (c == ')' && !open.empty) {
			open.popBack();
		}
	}

	return open.empty ? -1 : open[$ - 1];
}

// Lines of the C code c aligned on the paren its first line leaves open stay
// so in its translation d.
string realign(string c, string d) {
	auto cl = c.split('\n');
	auto dl = d.split('\n');
	auto cp = openParen(cl[0]);
	auto dp = openParen(dl[0]);
	if (cl.length != dl.length || cp < 0 || dp < 0) {
		return d;
	}

	foreach (i; 1 .. cl.length) {
		if (indentOf(cl[i]) == cp + 1) {
			dl[i] = ' '.repeat(dp + 1).array.idup ~ dl[i].stripLeft();
		}
	}

	return dl.join('\n');
}

// The C types named differently in D. The size of long depends on the target,
// so it maps to the types of core.stdc.config.
enum Builtins = [
	"unsigned long long": "ulong",
	"long long": "long",
	"unsigned long": "c_ulong",
	"long double": "c_long_double",
	"long": "c_long",
	"unsigned short": "ushort",
	"signed char": "byte",
	"unsigned char": "ubyte",
	"unsigned int": "uint",
	"unsigned": "uint",
	"uint64_t": "ulong",
	"int64_t": "long",
	"uint32_t": "uint",
	"int32_t": "int",
	"uint16_t": "ushort",
	"int16_t": "short",
	"uint8_t": "ubyte",
	"int8_t": "byte",
];

// Longer names first, so long long is not read as long.
enum BuiltinPattern = `\b(?:`
	~ Builtins.keys.sort!((a, b) => a.length > b.length)
	          .map!(k => k.replace(" ", `\s+`)).join('|') ~ `)\b`;

immutable DKeywords = [
	"abstract", "alias", "align", "assert", "body", "bool", "byte", "cast",
	"cdouble", "cent", "cfloat", "creal", "dchar", "debug", "delegate",
	"deprecated", "export", "extern", "final", "function", "idouble", "ifloat",
	"immutable", "import", "in", "interface", "invariant", "ireal", "is",
	"lazy", "macro", "mixin", "module", "nothrow", "out", "override", "package",
	"pure", "real", "ref", "scope", "shared", "string", "synchronized",
	"template", "typeid", "typeof", "ubyte", "ucent", "uint", "ulong",
	"unittest", "ushort", "version", "wchar", "with"
];

string stars(string s) {
	return s.filter!(c => c == '*').to!string();
}

// Translates the types in the code of s, leaving its comments untouched.
string translateTypes(string s) {
	return scan(s)
		.map!(c => c.kind == Kind.Code ? translateCodeTypes(c.text) : c.text)
		.join();
}

string translateCodeTypes(string code) {
	// Tags are plain types in D.
	code = code.replaceAll(re!`\b(?:enum|struct)\s+(\w+)\s+(?=[\w*])`, "$1 ");
	code = code.replaceAll(re!`\b(?:extern|inline)\s+`, "");
	code = code
		.replaceAll!(m => Builtins[m.hit.split().join(' ')])(re!BuiltinPattern);

	code = code.replaceAll(re!`\(\s*void\s*\)`, "()");

	// Array parameters are pointers, other arrays are static arrays.
	code = code.replaceAll(re!`\b(\w+)\s+(\w+)\s*\[\s*\]`, "$1 *$2");
	code = code.replaceAll(re!`\b(\w+)\s+(\w+)\s*\[([^\]]+)\]`, "$1[$3] $2");

	code = code.replaceAll!(m => "const(" ~ m[1] ~ "*)" ~ stars(m[2]) ~ " ")(
		re!`\bconst\s+(\w+)\s*\*\s*const\s*((?:\*\s*)+)`);
	code = code.replaceAll!(m => "const(" ~ m[1] ~ ")" ~ stars(m[2]) ~ " ")(
		re!`\bconst\s+(\w+)\s*((?:\*\s*)+)`);
	code = code.replaceAll!(m => m[1] ~ stars(m[2]) ~ " ")(
		re!`([\w\]])\s*((?:\*\s*)+)`);
	code = code.replaceAll(re!`\* ([,);])`, "*$1");
	code = code.replaceAll(re!`\* \n`, "*\n");

	// Names clashing with D keywords.
	return code.replaceAll!(
		m => " " ~ m[1] ~ (DKeywords.canFind(m[1]) ? "_" : "")
	)(re!`(?<=[\w*)\]]) (\w+)(?=\s*[,);])`);
}

// Can the CamelCase or snake_case name s be cut before i?
bool isBoundary(string s, size_t i) {
	return i > 0 && i < s.length && !isLower(s[i])
		&& !(isDigit(s[i]) && isDigit(s[i - 1]));
}

// The length of the prefix all names share, cut at a word boundary.
size_t commonPrefix(string[] names) {
	auto n = names.map!(m => m.length).minElement;
	size_t p = 0;
	while (p < n && names.all!(m => m[p] == names[0][p])) {
		p++;
	}

	while (p > 0 && !names.all!(m => isBoundary(m, p))) {
		p--;
	}

	return p;
}

size_t commonSuffix(string[] names, size_t prefix) {
	if (names.length < 2) {
		return 0;
	}

	auto n = names.map!(m => m.length - prefix).minElement;
	size_t s = 0;
	while (s < n && names.all!(m => m[$ - s - 1] == names[0][$ - s - 1])) {
		s++;
	}

	while (
		s > 0 && !names
			.all!(m => s < m.length - prefix && isBoundary(m, m.length - s))) {
		s--;
	}

	return s;
}

// Members of the enums of the existing bindings, by enum.
string[][string] oldEnums;

// Enum members lose what they all share, or the name of their enum.
string[string] memberNames(string e, string[] members) {
	auto p = commonPrefix(members);
	auto s = commonSuffix(members, p);

	string[string] rests, ret;
	foreach (m; members) {
		auto start = m.startsWith(e) && isBoundary(m, e.length) ? e.length : p;
		auto rest = m[start .. $];
		auto name = rest[0 .. $ - min(s, rest.length - 1)];
		rests[m] = rest;
		ret[m] = isDigit(name[0]) || DKeywords.canFind(name) ? m : name;
	}

	// Keep the names of the bindings when they are another cut of the C name.
	auto defaults = ret.dup;
	foreach (m; members) {
		auto rest = rests[m];
		string kept;
		foreach (o; oldEnums.get(e, null)) {
			if (o.length > kept.length && rest.startsWith(o)
				    && (o.length == rest.length || isBoundary(rest, o.length))
				    && !defaults.byKeyValue
				                .any!(d => d.key != m && d.value == o)) {
				kept = o;
			}
		}

		if (!kept.empty) {
			ret[m] = kept;
		}
	}

	return ret;
}

string[] members(string body) {
	return codeOf(body).split(',').map!(e => e.strip()).filter!(e => !e.empty)
	                   .map!firstWord.array;
}

string translateEnum(string name, string body) {
	// Anonymous enums keep their names.
	auto names = name.empty ? null : memberNames(name, members(body));
	auto renamed = addTrailingComma(scan(body)
		.map!(c => c.kind != Kind.Code
			? c.text
			: c.text.replaceAll!(m => names.get(m.hit, m.hit))(re!`\b\w+\b`))
		.join());

	return layout(body, renamed,
	              member => member.length - names.get(member, member).length);
}

// Lays d out as the C list c it translates, line for line. Trailing comments
// aligned in C stay so, and continuations follow what they continue. Items
// shrink by shrink(the first word of the item).
string layout(string c, string d, ptrdiff_t delegate(string) shrink) {
	auto cLines = c.split('\n');
	auto lines = d.split('\n');
	enforce(cLines.length == lines.length, "Lines changed in " ~ c);

	auto code = scan(c)
		.map!(c => c.kind == Kind.Code
			? c.text
			: c.text.map!(c => c == '\n' ? '\n' : ' ').to!string)
		.join().split('\n');

	// Trailing comments aligned in C stay so, as far after the longest item.
	// Those which do not fit stick out, so they do not end the alignment.
	auto cComments = trailingComments(c);
	auto dComments = trailingComments(d);
	size_t[ptrdiff_t] cWidths, dWidths;
	foreach (k; 0 .. lines.length) {
		auto column = cComments[k];
		if (column >= 0) {
			auto cWidth = cLines[k][0 .. column].stripRight().length;
			auto dWidth = lines[k][0 .. dComments[k]].stripRight().length;
			cWidths[column] = max(cWidths.get(column, 0), cWidth);
			dWidths[column] = max(dWidths.get(column, 0), dWidth);
		}
	}

	ptrdiff_t target(size_t k) {
		auto column = cComments[k];
		auto gap = max(1, column - cast(ptrdiff_t) cWidths[column]);
		return dWidths[column] + gap;
	}

	// Continuations were aligned after the item as it is in C, or its comment.
	ptrdiff_t shift = 0, commentShift = 0;
	size_t indent = 0;
	bool isItem = true;
	foreach (k, o; cLines) {
		auto i = indentOf(o);
		auto t = code[k].strip();
		if (isItem && !t.empty) {
			shift = commentShift = shrink(firstWord(t));
			indent = i;

			if (cComments[k] >= 0) {
				auto e = dComments[k];
				lines[k] = lines[k][0 .. e].stripRight().leftJustify(target(k))
					~ lines[k][e .. $];
				commentShift = cComments[k] - target(k);
			}
		} else if (i > indent) {
			auto by = t.empty ? commentShift : shift;
			lines[k] = by < 0
				? ' '.repeat(-by).array.idup ~ lines[k]
				: lines[k][min(by, i - indent) .. $];
		} else if (!o.strip().empty) {
			// A comment for the next item.
			shift = commentShift = 0;
		}

		if (!t.empty) {
			isItem = t.endsWith(",") || t.endsWith(";");
		}
	}

	return alignComments(lines.join('\n'));
}

// The column of the comment following code on each line, or -1.
ptrdiff_t[] trailingComments(string s) {
	auto ret = new ptrdiff_t[](s.count('\n') + 1);
	ret[] = -1;

	size_t position = 0;
	foreach (c; scan(s)) {
		auto start = s[0 .. position].lastIndexOf('\n') + 1;
		auto line = s[0 .. position].count('\n');
		if (c.kind == Kind.Comment && ret[line] < 0
			    && !s[start .. position].strip().empty) {
			ret[line] = position - start;
		}

		position += c.text.length;
	}

	return ret;
}

// Trailing comments continue at least under their text. The continuation
// is moved as a block, as its lines may be indented relative to each other.
string alignComments(string body) {
	string ret;
	foreach (c; scan(body)) {
		auto t = c.text;
		auto line = ret[ret.lastIndexOf('\n') + 1 .. $];
		if (c.kind == Kind.Comment && t.startsWith("/*")
			    && !line.strip().empty) {
			auto column =
				line.length + t.matchFirst(re!`^/\*+<?\s*`).hit.length;
			auto lines = t.split('\n');
			auto text = lines[1 .. $].filter!(
				l => !l.strip().empty && !l.stripLeft().startsWith("*"));
			auto shift =
				text.empty ? 0 : column - min(column, indentOf(text.front));
			foreach (ref l; lines[1 .. $]) {
				if (!l.strip().empty && !l.stripLeft().startsWith("*")) {
					l = ' '.repeat(shift).array.idup ~ l;
				}
			}

			t = lines.join('\n');
		}

		ret ~= t;
	}

	return ret;
}

// D style ends multiline lists with a comma.
string addTrailingComma(string body) {
	if (!body.endsWith("\n")) {
		return body;
	}

	auto cs = scan(body);
	foreach_reverse (i, ref c; cs) {
		auto code = c.text.stripRight();
		if (c.kind != Kind.Code || code.empty) {
			continue;
		}

		if (!code.endsWith(",")) {
			c.text = code ~ "," ~ c.text[code.length .. $];
		}

		break;
	}

	return cs.map!(c => c.text).join();
}

// The identifier s starts with, if any.
string firstWord(string s) {
	auto m = s.matchFirst(re!`^\w+`);
	return m.empty ? "" : m.hit;
}

string quote(string s) {
	return '"' ~ s.replace(`\`, `\\`).replace(`"`, `\"`) ~ '"';
}

// A D string expression for code where some identifiers are variables.
string splice(string code, bool delegate(string) isVariable) {
	string[] parts;
	size_t start = 0;
	foreach (m; code.matchAll(re!`\b\w+\b`)) {
		if (isVariable(m.hit)) {
			auto i = m.pre.length;
			if (i > start) {
				parts ~= quote(code[start .. i]);
			}

			parts ~= m.hit;
			start = i + m.hit.length;
		}
	}

	if (start < code.length) {
		parts ~= quote(code[start .. $]);
	}

	return parts.join(" ~ ");
}

struct Arguments {
	string[] args;
	size_t[] starts;

	// Where the invocation ends, 0 if it is incomplete.
	size_t end;
}

// The arguments of the invocation whose paren is at i.
Arguments parseArguments(string s, size_t i) {
	Arguments ret;
	size_t start = i + 1;
	int depth = 0;
	while (i < s.length) {
		auto c = s[i];
		if (c == '"') {
			i = skipString(s, i);
			continue;
		}

		i++;
		if (c == '(') {
			depth++;
		} else if ((c == ',' && depth == 1) || (c == ')' && depth-- == 1)) {
			ret.args ~= s[start .. i - 1];
			ret.starts ~= start;
			start = i;
			if (c == ')') {
				ret.end = i;
				break;
			}
		}
	}

	return ret;
}

struct Macro {
	bool isFunction;
	string[] params;
	string body;

	// Constants are translated, so they are not expanded.
	bool isTranslated;
}

// The macros each header defines, including those of its includes.
Macro[string][string] headerMacros;

struct Condition {
	bool active;
	bool taken;
	bool isStatic;

	// Where the code of the current static if branch starts.
	size_t start;
}

struct Translator {
	string includeDir;
	string moduleName;

	// Macros of the hand written headers, only known at compile time.
	Set!string config;

	string ret;
	string pending;

	bool hasDeclarations;
	bool moduleEmitted;
	bool externC;
	bool dropNewline;
	bool usesDefFiles;

	Macro[string] macros;
	Condition[] conditions;

	bool isActive() {
		return conditions.all!(c => c.active);
	}

	bool isDefined(string name) {
		return name in macros || FeatureChecks.canFind(name);
	}

	// What follows the module prologue is extern(C).
	void emitContent(string s) {
		if (moduleEmitted && !externC) {
			externC = true;
			ret ~= "extern(C) nothrow:\n\n";
		}

		ret ~= s;
	}

	// Code generated from directives is indented as the block it is in.
	void emitIndented(string s) {
		auto depth =
			scan(ret).filter!(s => s.kind == Kind.Code)
				         .map!(s => s.text.count('{') - s.text.count('}')).sum()
				- s.startsWith('}');
		emitContent("  ".replicate(depth) ~ s);
	}

	// Static if branches are indented one more level than in C.
	void closeBranch(string s) {
		auto c = &conditions[$ - 1];
		ret = ret[0 .. c.start]
			~ ret[c.start .. $].replaceAll(re!`\n(?=[^\n])`, "\n  ");
		emitIndented(s);
		c.start = ret.length;
		dropNewline = false;
	}

	string translate(string text) {
		foreach (s; scan(text)) {
			if (s.kind == Kind.Directive) {
				directive(s.text);
			} else if (!isActive()) {
				continue;
			} else if (s.kind == Kind.Comment) {
				comment(s.text);
			} else {
				code(s.text);
			}
		}

		enforce(conditions.empty, "Unterminated conditional.");
		enforce(pending.strip().empty, "Incomplete declaration: " ~ pending);

		if (usesDefFiles) {
			ret ~= "\n\n" ~ ExpandDef;
		}

		// The C types without a D builtin come from druntime.
		if (codeOf(ret).matchFirst(re!`\bc_(?:u?long|long_double)\b`)) {
			auto e = ret.indexOf("extern(C) nothrow:");
			auto i = ret[0 .. e].lastIndexOf("public import ");
			auto at = i < 0 ? e : ret.indexOf('\n', i) + 1;
			ret = ret[0 .. at] ~ "public import core.stdc.config;\n"
				~ (i < 0 ? "\n" : "") ~ ret[at .. $];
		}

		// What is dropped leaves blank lines behind.
		return ret.replaceAll(re!`\n{3,}`, "\n\n").stripRight() ~ "\n";
	}

	void flushBlank() {
		enforce(pending.strip().empty,
		        "Unexpected in a declaration: " ~ pending);
		ret ~= pending;
		pending = "";
	}

	void comment(string s) {
		if (!pending.strip().empty) {
			pending ~= s;
			return;
		}

		flushBlank();

		// clang-format markers are meaningless in D.
		if (s.matchFirst(re!`^// clang-format (on|off)$`)) {
			dropNewline = true;
			return;
		}

		emitContent(s);
	}

	void code(string s) {
		if (dropNewline && s.startsWith("\n")) {
			s = s[1 .. $];
		}

		dropNewline = false;
		pending ~= s;

		while (true) {
			auto end = statementEnd(pending);
			if (end == 0) {
				break;
			}

			auto stmt = pending[0 .. end];
			pending = pending[end .. $];

			auto body = stmt.stripLeft();
			ret ~= stmt[0 .. $ - body.length];

			// What translates to nothing takes its line with it.
			auto d = translateStatement(body);
			if (!d.empty) {
				emitContent(d);
			} else if (pending.startsWith("\n")) {
				pending = pending[1 .. $];
			} else {
				dropNewline = pending.empty;
			}
		}
	}

	// The end of the macro invocation s starts with, or 0.
	size_t invocationEnd(string s) {
		auto name = firstWord(s);
		auto mac = name in macros;
		if (mac is null || mac.isTranslated) {
			return 0;
		}

		if (!mac.isFunction) {
			return name.length;
		}

		auto paren = s.length - s[name.length .. $].stripLeft().length;
		return paren < s.length && s[paren] == '('
			? parseArguments(s, paren).end
			: 0;
	}

	// The end of the first statement in s, or 0 if it is incomplete.
	size_t statementEnd(string s) {
		auto t = s.stripLeft();
		auto offset = s.length - t.length;

		// A macro invocation alone on its line is a statement.
		auto invocation = invocationEnd(t);
		if (invocation > 0) {
			auto rest = t[invocation .. $];
			auto newline = rest.indexOf('\n');
			if (newline >= 0 && rest[0 .. newline].strip().empty) {
				return offset + invocation;
			}
		}

		int depth = 0;
		size_t i = offset;
		foreach (c; scan(t)) {
			if (c.kind != Kind.Code) {
				i += c.text.length;
				continue;
			}

			foreach (ch; c.text) {
				i++;
				if (ch == ';' && depth == 0) {
					return i;
				}

				if (ch == '{') {
					// Function bodies are made of statements.
					auto before = codeOf(s[offset .. i - 1]).stripRight();
					if (depth == 0 && before.endsWith(")")) {
						return i;
					}

					depth++;
				}

				if (ch == '}' && depth-- == 0) {
					return i;
				}
			}
		}

		return 0;
	}

	// Substitutes the macros that have no D counterpart.
	string expand(string s) {
		size_t i = 0;
		while (true) {
			// Find the next identifier out of string literals.
			while (i < s.length && !isAlpha(s[i]) && s[i] != '_') {
				i = s[i] == '"' ? skipString(s, i) : i + 1;
			}

			if (i >= s.length) {
				return s;
			}

			auto end = invocationEnd(s[i .. $]);
			if (end == 0) {
				i += firstWord(s[i .. $]).length;
				continue;
			}

			end += i;
			auto mac = macros[firstWord(s[i .. $])];
			s = s[0 .. i] ~ substitute(s, i, end, mac) ~ s[end .. $];
		}
	}

	// The expansion of the invocation from i to end, keeping its layout.
	string substitute(string s, size_t i, size_t end, Macro mac) {
		if (!mac.isFunction) {
			return mac.body;
		}

		auto column = columnOf(s, i);
		auto arguments = parseArguments(s, s.indexOf('(', i));
		auto args = arguments.args;
		enforce(args.length == mac.params.length,
		        "Wrong arity: " ~ s[i .. end]);

		// Pasted arguments are glued, others keep their column.
		string ret;
		auto body = mac.body;
		auto params =
			regex(`(##\s*)?\b(` ~ mac.params.join('|') ~ `)\b(\s*##)?`);
		size_t last = 0;
		foreach (m; body.matchAll(params)) {
			ret ~= body[last .. m.pre.length];
			last = m.pre.length + m.hit.length;

			auto n = mac.params.countUntil(m[2]);
			auto arg = args[n];
			if (!m[1].empty || !m[3].empty) {
				ret ~= arg.strip();
				continue;
			}

			auto newline = ret.lastIndexOf('\n');
			auto landing =
				newline < 0 ? column + ret.length : ret.length - newline - 1;
			auto stripped = arg.stripLeft(' ');
			auto origin =
				columnOf(s, arguments.starts[n] + arg.length - stripped.length);
			if (!stripped.startsWith("\n") && origin > landing) {
				ret ~= ' '.repeat(origin - landing).array.idup;
			}

			ret ~= stripped;
		}

		return ret ~ body[last .. $];
	}

	string translateStatement(string s) {
		auto c = expand(s);
		if (c.strip().empty) {
			return "";
		}

		// Expanded macros may leave the declaration on its own lines.
		auto expanded = c;
		c = c.stripLeft();
		hasDeclarations = true;

		// Macros may expand to several statements.
		auto end = statementEnd(c);
		if (end > 0 && end < c.length) {
			string[] ret;
			while (!c.strip().empty) {
				end = statementEnd(c);
				enforce(end > 0, "Incomplete expansion: " ~ c);
				ret ~= translateStatement(c[0 .. end].strip());
				c = c[end .. $];
			}

			return ret.join('\n');
		}

		auto m =
			c.matchFirst(re!(`^typedef\s+enum\s*\{(.*)\}\s*(\w+)\s*;$`, "s"));
		if (m) {
			return "enum " ~ m[2] ~ " {" ~ translateEnum(m[2], m[1]) ~ "}";
		}

		m = c.matchFirst(re!(`^enum\s+(\w+)\s*\{(.*)\}\s*;$`, "s"));
		if (m) {
			return "enum " ~ m[1] ~ " {" ~ translateEnum(m[1], m[2]) ~ "}";
		}

		m = c.matchFirst(re!(`^enum\s*\{(.*)\}\s*;$`, "s"));
		if (m) {
			return "enum : uint {" ~ translateEnum("", m[1]) ~ "}";
		}

		m = c.matchFirst(
			re!(`^typedef\s+struct\s*\w*\s*\{(.*)\}\s*(\w+)\s*;$`, "s"));
		if (m) {
			return "struct " ~ m[2] ~ " {" ~ translateFields(m[1]) ~ "}";
		}

		m = c.matchFirst(re!(`^struct\s+(\w+)\s*\{(.*)\}\s*;$`, "s"));
		if (m) {
			return "struct " ~ m[1] ~ " {" ~ translateFields(m[2]) ~ "}";
		}

		m = c.matchFirst(re!`^typedef\s+struct\s+(\w+)\s*(\*?)\s*(\w+)\s*;$`);
		if (m) {
			return "struct __" ~ m[1] ~ " {}\nalias " ~ m[3] ~ " = __" ~ m[1]
				~ m[2] ~ ";";
		}

		m = c.matchFirst(
			re!(`^typedef\s+(.+?)\s*\(\s*\*\s*(\w+)\s*\)\s*\((.*)\)\s*;$`, "s")
		);
		if (m) {
			auto d =
				"alias " ~ m[2] ~ " = " ~ m[1] ~ " function(" ~ m[3] ~ ");";
			return realign(s, translateTypes(d));
		}

		m = c.matchFirst(re!(`^typedef\s+(.+?)\s*\b(\w+)\s*;$`, "s"));
		if (m) {
			return "alias " ~ m[2] ~ " = " ~ translateTypes(m[1]).strip() ~ ";";
		}

		// Deprecation is the only attribute that matters in D.
		m = expanded.matchFirst(
			re!(`^(.*?)\s*__attribute__\(\(deprecated\((.*)\)\)\)\s*;$`, "s"));
		if (m) {
			string msg;
			foreach (part; m[2].matchAll(re!`"((?:\\.|[^"\\])*)"`)) {
				msg ~= part[1];
			}

			return "deprecated(" ~ quote(msg) ~ ")\n"
				~ realign(dedent(m[1]), translateTypes(dedent(m[1]))) ~ ";";
		}

		c = c.replaceAll(re!`\s*__attribute__\(\(.*?\)\)`, "");

		auto d = translateTypes(c);
		if (codeOf(d).matchAll(re!`\w+`).any!(m => m.hit in config)) {
			return "mixin(" ~ splice(d, n => n in config) ~ ");";
		}

		return realign(s, d);
	}

	string translateFields(string body) {
		return layout(body, translateTypes(body), field => 0);
	}

	void directive(string text) {
		if (isActive()) {
			flushBlank();
		}

		auto m = text.matchFirst(re!(`^#\s*(\w+)\s*(.*)$`, "s"));
		auto name = m[1];
		auto arg = codeOf(m[2].replace("\\\n", "\n")).strip();

		dropNewline = true;
		switch (name) {
			case "if", "ifdef", "ifndef":
				if (!isActive()) {
					conditions ~= Condition(false, true);
					return;
				}

				// Config macros are only known when compiling the bindings.
				if (name != "if" && arg in config) {
					auto not = name == "ifndef" ? "!" : "";
					emitIndented("static if (" ~ not ~ "__traits(compiles, "
						~ arg ~ ")) {");
					conditions ~= Condition(true, true, true, ret.length);
					dropNewline = false;
					return;
				}

				auto v = name == "if" ? evaluate(arg) : isDefined(arg);
				v ^= name == "ifndef";
				conditions ~= Condition(v, v);

				// The include guard starts the module.
				if (name == "ifndef" && !moduleEmitted) {
					moduleEmitted = true;
					ret ~= "module " ~ moduleName ~ ";";
					dropNewline = false;
				}

				return;

			case "elif":
				auto c = &conditions[$ - 1];
				enforce(!c.isStatic, "Cannot translate #elif on " ~ arg ~ ".");
				c.active = !c.taken
					&& conditions[0 .. $ - 1].all!(c => c.active)
					&& evaluate(arg);
				c.taken |= c.active;
				return;

			case "else":
				auto c = &conditions[$ - 1];
				if (c.isStatic) {
					closeBranch("} else {");
					return;
				}

				c.active =
					!c.taken && conditions[0 .. $ - 1].all!(c => c.active);
				c.taken = true;
				return;

			case "endif":
				if (conditions[$ - 1].isStatic) {
					closeBranch("}");
				}

				conditions.popBack();
				return;

			default:
				if (isActive()) {
					activeDirective(name, arg, m[2]);
				}
		}
	}

	void activeDirective(string name, string arg, string text) {
		switch (name) {
			case "define":
				auto m =
					arg.matchFirst(re!(`^(\w+)(\(([^)]*)\))?\s*(.*)$`, "s"));
				auto mac = Macro(!m[2].empty, m[3].split(',').map!strip.array,
				                 m[4].strip());
				macros[m[1]] = mac;
				if (mac.isFunction || mac.body.empty) {
					return;
				}

				// Constants are translated, with the comment that follows them.
				auto segments = scan(text);
				auto comment = segments.length < 2 ? "" : segments[0]
						.text[segments[0].text.stripRight().length .. $]
					~ segments[1 .. $].map!(s => s.text).join();

				auto value = mac.body.replaceAll(re!`\b(\d\w*?)LL\b`, "$1L");
				emitContent("enum " ~ m[1] ~ " = " ~ value ~ ";" ~ comment);
				macros[m[1]].isTranslated = true;
				dropNewline = false;
				return;

			case "undef":
				macros.remove(arg);
				return;

			case "include":
				auto path = arg[1 .. $ - 1];
				if (arg[0] != '<') {
					include(path);
					return;
				}

				auto m = path in CLibrary;
				enforce(m !is null, "Cannot translate <" ~ path ~ ">.");
				if (!m.empty) {
					ret ~= "public import " ~ *m ~ ";";
					dropNewline = false;
				}

				return;

			// Checks of the C environment do not apply to D.
			case "error", "pragma":
				return;

			default:
				throw new Exception("Cannot translate #" ~ name ~ ".");
		}
	}

	void include(string path) {
		dropNewline = false;
		if (path.extension == ".def") {
			return includeDef(path);
		}

		ret ~= "public import " ~ moduleFor(path) ~ ";";
		if (path in HandWritten) {
			return;
		}

		if (path !in headerMacros) {
			auto t = Translator(includeDir, moduleFor(path), config);
			t.translate(readHeader(includeDir, path));

			// Headers that only define macros have no binding, so their
			// constants have no enum to refer to and are expanded.
			foreach (ref m; t.macros) {
				m.isTranslated &= t.hasDeclarations;
			}

			headerMacros[path] = t.macros;
		}

		foreach (name, m; headerMacros[path]) {
			macros[name] = m;
		}
	}

	// X-macros list their arguments in a file known at compile time.
	void includeDef(string path) {
		auto def = readHeader(includeDir, path);
		auto used = macros.keys.filter!(m => def.canFind(m ~ "(")).array;
		enforce(used.length == 1, "Cannot find the macro used by " ~ path);

		auto mac = macros[used[0]];
		auto param = mac.params[0];
		auto code = splice(translateStatement(mac.body), n => n == param);
		emitIndented("mixin(expandDef!(" ~ quote(path) ~ ", " ~ quote(used[0])
			~ ")(" ~ param ~ " => " ~ code.replaceAll(re!`\s*##\s*`, "")
			~ "));");
		usesDefFiles = true;
	}

	// Evaluates #if expressions, where undefined identifiers are 0. Config
	// macros count as undefined, as #if cannot wait for compile time.
	bool evaluate(string e) {
		e = e.replaceAll!(m => isDefined(m[1]) ? "1" : "0")(
			re!`\bdefined\s*\(?\s*(\w+)\s*\)?`);
		e = e.replaceAll!(
			m => FeatureChecks.canFind(m[1])
				? "1"
				: m[1] in macros ? macros[m[1]].body : "0"
		)(re!`\b([A-Za-z_]\w*)\b(?:\s*\([^)]*\))?`);

		auto tokens = e.matchAll(re!`\d+|&&|\|\||[!()]`).map!(m => m.hit).array;
		return Expression(tokens).or();
	}
}

// The subset of #if expressions the headers use, after macro substitution.
struct Expression {
	string[] tokens;

	bool or() {
		auto v = and();
		while (!tokens.empty && tokens[0] == "||") {
			tokens.popFront();
			v = and() || v;
		}

		return v;
	}

	bool and() {
		auto v = unary();
		while (!tokens.empty && tokens[0] == "&&") {
			tokens.popFront();
			v = unary() && v;
		}

		return v;
	}

	bool unary() {
		auto t = tokens.front;
		tokens.popFront();
		if (t == "!") {
			return !unary();
		}

		if (t != "(") {
			return t.to!long != 0;
		}

		auto v = or();
		tokens.popFront();
		return v;
	}
}

// Expands Macro on each of its invocations in the file at Path.
enum ExpandDef =
	q{private extern(D) string expandDef(string Path, string Macro)(
  string delegate(string) nothrow expand,
) {
  enum Def = import(Path);
  enum Start = Macro ~ "(";

  string ret;
  size_t start = 0;
  foreach (i, c; Def) {
    if (c != '\n') {
      continue;
    }

    auto line = Def[start .. i];
    start = i + 1;
    if (line.length > Start.length && line[0 .. Start.length] == Start
        && line[$ - 1] == ')') {
      ret ~= expand(line[Start.length .. $ - 1]) ~ "\n";
    }
  }

  return ret;
}};

// llvm-c/Transforms/PassBuilder.h is llvm.c.transforms.passBuilder.
string moduleFor(string path) {
	if (auto m = path in HandWritten) {
		return *m;
	}

	enforce(path.startsWith("llvm-c/"), "Cannot import " ~ path ~ ".");
	return "llvm.c." ~ path["llvm-c/".length .. $].stripExtension().split('/')
	                                              .map!lowerFirstWord.join('.');
}

// IRReader is irReader, OrcEE is orcEE.
string lowerFirstWord(string s) {
	auto n = s.countUntil!(c => !isUpper(c));
	if (n < 0) {
		n = s.length;
	} else if (n > 1) {
		n--;
	}

	return s[0 .. n].toLower() ~ s[n .. $];
}

// Source trees have CMake templates instead of the generated headers.
string readHeader(string includeDir, string path) {
	auto file = buildPath(includeDir, path);
	foreach (f; [file, file ~ ".cmake", file ~ ".in"]) {
		if (f.exists) {
			return readText(f);
		}
	}

	throw new Exception("Cannot find " ~ path ~ ".");
}

int main(string[] args) {
	if (args.length != 3) {
		stderr.writeln("Usage: ", args[0], " <LLVM include dir> <import dir>");
		return 1;
	}

	auto includeDir = absolutePath(args[1]);
	auto importDir = args[2];

	Set!string config;
	foreach (h; HandWritten.byKey) {
		foreach (m;
			readHeader(includeDir, h)
				.matchAll(re!`#\s*(?:define|undef|cmakedefine(?:01)?)\s+(\w+)`)
		) {
			config.insert(m[1]);
		}
	}

	auto bindings = buildPath(importDir, "llvm", "c");
	foreach (f; dirEntries(bindings, "*.d", SpanMode.depth)) {
		foreach (m;
			readText(f).matchAll(re!(`^enum (\w+)\s*\{(.*?)\}`, "sm"))
		) {
			oldEnums[m[1]] = members(m[2]);
		}
	}

	string[string] modules;
	bool[string] bound;
	auto headers =
		dirEntries(buildPath(includeDir, "llvm-c"), "*.h", SpanMode.depth)
			.map!(f => f.name).array.sort();
	foreach (h; headers) {
		auto path = relativePath(h, includeDir);
		auto t = Translator(includeDir, moduleFor(path), config);
		try {
			modules[t.moduleName] = t.translate(readText(h));
			bound[t.moduleName] = t.hasDeclarations;
		} catch (Exception e) {
			stderr.writeln(path, ": ", e.msg);
			return 1;
		}
	}

	// Headers that only define macros have no binding, so what they import
	// is imported instead.
	string[] resolve(string name) {
		return bound.get(name, true)
			? [name]
			: modules[name].matchAll(re!(`^public import ([\w.]+);\n`, "m"))
			               .map!(m => resolve(m[1])).join();
	}

	string fileFor(string name) {
		return buildPath(importDir, name.split('.').join('/')) ~ ".d";
	}

	// The bindings are written anew, so those of removed headers go away.
	auto generated = dirEntries(bindings, "*.d", SpanMode.depth)
		.map!(f => f.name)
		.filter!(f => !HandWritten.values.map!fileFor.canFind(f)).array;
	foreach (f; generated) {
		remove(f);
	}

	foreach (name, d; modules) {
		if (!bound[name]) {
			continue;
		}

		Set!string seen;
		d = d.replaceAll!(
			m => resolve(m[1]).filter!(m => seen.insert(m))
			                  .map!(m => "public import " ~ m ~ ";\n").join()
		)(re!(`^public import ([\w.]+);\n`, "m"));

		// Imports that resolve to nothing leave blank lines behind.
		d = d.replaceAll(re!`\n{3,}`, "\n\n");

		auto file = fileFor(name);
		mkdirRecurse(dirName(file));
		std.file.write(file, d);
	}

	return 0;
}
