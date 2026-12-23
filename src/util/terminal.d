module util.terminal;

import std.stdio;

import source.context;
import source.location;

version(Windows) {
	import core.sys.windows.windows;
}

void outputCaretDiagnostics(Context context, Location location,
                            string fixHint) {
	writeCaretDiagnostics(stderr, context, location, fixHint);
}

void writeCaretDiagnostics(File output, Context context, Location location,
                           string fixHint) {
	auto floc = location.getFullLocation(context);
	auto source = floc.getSource();
	auto content = source.getContent();

	auto first = floc.getStartOffset();
	if (first >= content.length) {
		/**
		 * This typically happens when the input ends unexpectedly.
		 * In this situation, we want to display the last line of the input
		 * and put the carret at the end of that line.
		 */
		first = cast(uint) content.length - 1;
	}

	auto startp = source.getWithOffset(first);
	auto nline = startp.getLineNumber();
	uint current = source.getLineOffset(nline).getSourceOffset();

	uint column = first - current;
	assert(column == startp.getColumn());

	output.write(location.isMixin() ? "mixin" : source.getFileName().toString(),
	             ":", nline + 1, ":", column + 1, ":");

	output.writeColouredText(ConsoleColour.Red, " error: ");
	output.writeColouredText(ConsoleColour.White, fixHint, "\n");

	uint last = floc.getStopOffset();
	if (last > content.length) {
		/**
		 * FIXME: I'm pretty sure we should consider this happening a bug.
		 *        As far as I'm aware, the only case it is happening is when
		 *        we generate an End token in the lexer, and we could make
		 *        it zero length and avoid this special case.
		 */
		last = cast(uint) content.length;
	}

	while (current < last) {
		uint next = source.getLineOffset(++nline).getSourceOffset();
		scope(success) current = next;

		// Trim end of line if apropriate.
		uint end = backTrackLineBreak(content, next);
		auto line = content[current .. end];

		auto c = current < first ? first - current : 0;
		auto length = end > last ? last - current : line.length;

		char[] underline;
		underline.length = length;

		foreach (i; 0 .. c) {
			underline[i] = (line[i] == '\t') ? '\t' : ' ';
		}

		auto printCarret = current <= first;
		if (printCarret) {
			underline[c] = '^';
		}

		foreach (i; c + printCarret .. length) {
			underline[i] = '~';
		}

		output.writeln(line);
		output.writeColouredText(ConsoleColour.Green, underline, "\n");
	}

	if (location.isMixin()) {
		writeCaretDiagnostics(output, context, source.getImportLocation(),
		                      "mixed in at");
	}
}

template LineBreaksOfLength(uint N) {
	import source.lexwhitespace;
	import std.array, std.algorithm;
	enum LineBreaksOfLength = LineBreaks.filter!(op => op.length == N).array();
}

uint backTrackLineBreak(string content, uint index)
		in(index <= content.length && content.length < uint.max) {
	static foreach_reverse (N; 1 .. 4) {
		if (index >= N) {
			auto suffix = content[index - N .. index];
			static foreach (op; LineBreaksOfLength!N) {
				if (suffix == op) {
					return index - N;
				}
			}
		}
	}

	// No match.
	return index;
}

unittest {
	void check(string s) {
		auto l = cast(uint) s.length;
		assert(backTrackLineBreak(s, l) == l);

		import source.lexwhitespace;
		foreach (op; LineBreaks) {
			auto c = s ~ op;
			auto cl = cast(uint) c.length;

			assert(backTrackLineBreak(c, cl) == l);
			assert(backTrackLineBreak(c, cl - 1) == cl - 1 - (op == "\r\n"));

			c ~= '0';
			assert(backTrackLineBreak(c, cl) == l);
			assert(backTrackLineBreak(c, cl + 1) == cl + 1);
		}
	}

	check("");
	check("0");
	check("00");
}

/**
 * ANSI colour codes per ECMA-48 (minus 30).
 * e.g., Yellow = 3 + 30 = 33.
 */
enum ConsoleColour {
	Black = 0,
	Red = 1,
	Green = 2,
	Yellow = 3,
	Blue = 4,
	Magenta = 5,
	Cyan = 6,
	White = 7,
}

void writeColouredText(T...)(File pipe, ConsoleColour colour, T t) {
	bool coloursEnabled = true; // XXX: Fix me!

	if (!coloursEnabled) {
		pipe.write(t);
	}

	char[5] ansiSequence = [0x1b, '[', '3', '0', 'm'];
	ansiSequence[3] = cast(char) (colour + '0');

	// XXX: use \e]11;?\a to get the color to restore
	pipe.write(ansiSequence, t, "\x1b[0m");
}

unittest {
	auto context = new Context();

	string writeDiagnostics(Location location) {
		auto file = File.tmpfile();
		writeCaretDiagnostics(file, context, location, "message");

		file.rewind();
		auto output = file.rawRead(new char[cast(size_t) file.size]);

		// Remove the colours.
		import std.regex;
		return output.replaceAll(regex("\x1b\\[[0-9]+m"), "").idup;
	}

	void check(Location location, string[] expected) {
		auto output = writeDiagnostics(location);

		import std.array;
		assert(output == join(expected, "\n") ~ "\n", output);
	}

	// Lex the file, so its #line directives are registered.
	Position registerFile(string content) {
		auto base =
			context.registerFile(Location.init, "test.d", null, content);

		import source.dlexer;
		auto lexer = lex(base, context);
		while (!lexer.empty) {
			lexer.popFront();
		}

		return base;
	}

	void checkFile(string content, uint start, uint stop, string[] expected) {
		check(registerFile(content).getWithOffsets(start, stop), expected);
	}

	// sdfmt off
	checkFile("int a = b + c;\n", 8, 13, [
		"test.d:1:9: error: message",
		"int a = b + c;",
		"        ^~~~~",
	]);

	// Tabs are kept, so the caret lines up with the source.
	checkFile("\tint a = b;\n", 9, 10, [
		"test.d:1:10: error: message",
		"\tint a = b;",
		"\t        ^",
	]);

	checkFile("foo(a,\n    b);\n", 0, 12, [
		"test.d:1:1: error: message",
		"foo(a,",
		"^~~~~~",
		"    b);",
		"~~~~~",
	]);

	checkFile("foo(a,\r\n    b);\r\n", 0, 13, [
		"test.d:1:1: error: message",
		"foo(a,",
		"^~~~~~",
		"    b);",
		"~~~~~",
	]);

	// A line break ending the span does not show the next line.
	checkFile("int a;\nint b;\n", 0, 7, [
		"test.d:1:1: error: message",
		"int a;",
		"^~~~~~",
	]);

	checkFile("int a = b + \n\tc;\n", 8, 15, [
		"test.d:1:9: error: message",
		"int a = b + ",
		"        ^~~~",
		"\tc;",
		"~~",
	]);

	enum Function = "void foo() {\n\tint a;\n\tint b;\n\n\tint c;\n"
		~ "\tint d;\n\tint e;\n}\n";
	checkFile(Function, 0, Function.length - 1, [
		"test.d:1:1: error: message",
		"void foo() {",
		"^~~~~~~~~~~~",
		"\tint a;",
		"~~~~~~~",
		"\tint b;",
		"~~~~~~~",
		"",
		"",
		"\tint c;",
		"~~~~~~~",
		"\tint d;",
		"~~~~~~~",
		"\tint e;",
		"~~~~~~~",
		"}",
		"~",
	]);

	// An empty span at the start of a line.
	checkFile("int a;\nint b;\n", 7, 7, [
		"test.d:2:1: error: message",
	]);

	auto file = registerFile("int a = mixin(\"b + c\");\n");
	auto m = context.registerMixin(file.getWithOffsets(8, 22), "b + c");
	check(m.getWithOffsets(2, 3), [
		"mixin:1:3: error: message",
		"b + c",
		"  ^",
		"test.d:1:9: error: mixed in at",
		"int a = mixin(\"b + c\");",
		"        ^~~~~~~~~~~~~~",
	]);

	// #line directives set the line and file name shown.
	checkFile("#line 10 \"other.d\"\nint a = b + c;\n", 27, 32, [
		"test.d:2:9: error: message",
		"int a = b + c;",
		"        ^~~~~",
	]);

	checkFile("foo(a,\n#line 20\n    b);\n", 0, 21, [
		"test.d:1:1: error: message",
		"foo(a,",
		"^~~~~~",
		"#line 20",
		"~~~~~~~~",
		"    b);",
		"~~~~~",
	]);

	checkFile("foo(a,\n#line 5 \"other.d\"\n    b);\n", 0, 30, [
		"test.d:1:1: error: message",
		"foo(a,",
		"^~~~~~",
		"#line 5 \"other.d\"",
		"~~~~~~~~~~~~~~~~~",
		"    b);",
		"~~~~~",
	]);

	enum Directives = "void foo() {\n\tint a;\n#line 100\n\tint b;\n\tint c;\n"
		~ "#line 200 \"other.d\"\n\tint d;\n\tint e;\n#line 300\n}\n";
	checkFile(Directives, 0, Directives.length - 1, [
		"test.d:1:1: error: message",
		"void foo() {",
		"^~~~~~~~~~~~",
		"\tint a;",
		"~~~~~~~",
		"#line 100",
		"~~~~~~~~~",
		"\tint b;",
		"~~~~~~~",
		"\tint c;",
		"~~~~~~~",
		"#line 200 \"other.d\"",
		"~~~~~~~~~~~~~~~~~~~",
		"\tint d;",
		"~~~~~~~",
		"\tint e;",
		"~~~~~~~",
		"#line 300",
		"~~~~~~~~~",
		"}",
		"~",
	]);

	file = registerFile("#line 30 \"other.d\"\nint a = mixin(\"b + c\");\n");
	m = context.registerMixin(file.getWithOffsets(27, 41), "b + c");
	check(m.getWithOffsets(2, 3), [
		"mixin:1:3: error: message",
		"b + c",
		"  ^",
		"test.d:2:9: error: mixed in at",
		"int a = mixin(\"b + c\");",
		"        ^~~~~~~~~~~~~~",
	]);

	file = registerFile("mixin(q{int a;\nint b = mixin(\"c\");});\n");
	m = context.registerMixin(file.getWithOffsets(0, 36),
	                          "int a;\nint b = mixin(\"c\");");
	m = context.registerMixin(m.getWithOffsets(15, 25), "c");
	check(m.getWithOffsets(0, 1), [
		"mixin:1:1: error: message",
		"c",
		"^",
		"mixin:2:9: error: mixed in at",
		"int b = mixin(\"c\");",
		"        ^~~~~~~~~~",
		"test.d:1:1: error: mixed in at",
		"mixin(q{int a;",
		"^~~~~~~~~~~~~~",
		"int b = mixin(\"c\");});",
		"~~~~~~~~~~~~~~~~~~~~~",
	]);
	// sdfmt on
}
