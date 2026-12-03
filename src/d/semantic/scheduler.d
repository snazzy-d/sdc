module d.semantic.scheduler;

import d.ir.symbol;

import d.semantic.semantic;
import d.semantic.symbol;

import std.algorithm;
import std.range;
import std.traits;

import core.thread;

final class Scheduler {
	SemanticPass pass;

	Process[Symbol] processes;

	private Process[] pool;

	// The executing process that analyzes what the last process to yield
	// needs. It waits, directly or not, on the process that needs it.
	private Process blocker;

	this(SemanticPass pass) {
		this.pass = pass;
	}

	void terminate() {
		auto f = new Fiber({
			while (processes.length) {
				foreach (s; processes.keys) {
					require(s);
				}
			}
		});

		while (f.state != Fiber.State.TERM) {
			f.call();
		}
	}

	void require(Symbol s, Step step = LastStep) {
		if (s.step >= step) {
			return;
		}

		// Overloadset sadness...
		if (auto os = cast(OverloadSet) s) {
			require(os, step);
			return;
		}

		auto state = pass.state;
		scope(exit) pass.state = state;

		while (s.step < step) {
			auto p = s in processes;
			assert(p, "No Fiber found for " ~ s.name.toString(pass.context));

			auto f = *p;
			if (f.state == Fiber.State.EXEC) {
				blocker = f;
			}

			if (f.state == Fiber.State.HOLD) {
				f.call();
			}

			if (f.state == Fiber.State.TERM) {
				processes.remove(s);

				pool ~= f;
			}

			if (s.step >= step) {
				return;
			}

			// Each process that does not have what it waits for yields to the
			// one waiting on it. If this reaches the blocker, none of them
			// ever will.
			auto current = cast(Process) Fiber.getThis();
			assert(current !is null, "Only processes wait on processes.");

			auto requirement = Requirement(s, step);
			if (blocker is current) {
				throw getLoopError(current, requirement);
			}

			current.requirement = requirement;

			/+
			import std.stdio;
			writefln("%s (%s) %s", s.name.toString(pass.context), typeid(s).toString(), step);
			//+
			try {
				throw new Exception("Require call stack");
			} catch(Exception e) {
				writeln(e);
			}
			// +/
			writeln("Yield !");
			
			Thread.sleep(dur!"seconds"(1));
			// +/
			Fiber.yield();
		}
	}

	// What depends on itself, and through what, in the order each depends on
	// the next. Each process in the loop waits for what the next one analyzes,
	// so following the requirements from the current process leads back to
	// it.
	private auto getLoopError(Process current, Requirement r) {
		string[] through;
		for (auto p = processes[r.symbol]; p !is current;
		     p = processes[r.symbol]) {
			through ~= describe(r);
			r = p.requirement;
		}

		import std.format;
		auto message = format!"%s depends on itself"(describe(r));
		if (through.length == 0) {
			message = capitalize(message) ~ ".";
		} else {
			auto last = through[$ - 1];
			auto list = (through.length == 1)
				? last
				: through[0 .. $ - 1].join(", ") ~ " and " ~ last;

			message = format!"%s, through %s."(capitalize(message), list);
		}

		import source.exception;
		return new CompileException(r.symbol.location, message);
	}

	// What is worked out for the symbol to reach the step.
	private string describe(Requirement r) {
		auto s = r.symbol;
		auto name = s.name.toString(pass.context);
		if (cast(Function) s) {
			return (r.step == Step.Signed)
				? "the return type of " ~ name
				: "the function " ~ name;
		}

		if (cast(Aggregate) s) {
			return (r.step == Step.Signed)
				? "the layout of " ~ name
				: "the members of " ~ name;
		}

		if (cast(Field) s) {
			return "the field " ~ name;
		}

		if (cast(ManifestConstant) s) {
			return "the constant " ~ name;
		}

		if (cast(Variable) s || cast(GlobalVariable) s) {
			return "the variable " ~ name;
		}

		return name;
	}

	private static string capitalize(string s) {
		import std.ascii;
		return toUpper(s[0]) ~ s[1 .. $];
	}

	void require(R)(R syms, Step step = LastStep) if (isSymbolRange!R) {
		foreach (s; syms) {
			require(s, step);
		}
	}

	void require(OverloadSet os, Step step = LastStep) {
		if (os.step >= step) {
			return;
		}

		foreach (s; os.set) {
			require(s, step);
			os.hasContext = os.hasContext || s.hasContext;
			os.hasThis = os.hasThis || s.hasThis;
		}

		os.step = step;
	}

	private Process getProcess() {
		Process p;

		// XXX: it seems that if(pool) test for the pointer, not the content.
		// Seems to me like a weird conflation of identity and value.
		if (pool.length) {
			p = pool[$ - 1];

			pool = pool[0 .. $ - 1];
			pool.assumeSafeAppend();
		} else {
			p = new Process(pass);
		}

		return p;
	}

	void schedule(D, S)(D d, S s) if (isSchedulable!(D, S))
			in(s.step == SemanticPass.Step.Parsed,
			   "Symbol processing already started.") {
		auto p = getProcess();
		p.init(d, s);

		processes[s] = p;
	}

	void schedule(Template t, TemplateInstance i)
			in(i.step == SemanticPass.Step.Parsed,
			   "Symbol processing already started.") {
		auto p = getProcess();
		p.init(t, i);

		processes[i] = p;
	}

	// FIXME: We should consider a generic way to get things in there.
	// It is clearly not going to scale that way.
	import d.ast.expression;
	void schedule(AstExpression e, ManifestConstant m)
			in(m.step == SemanticPass.Step.Parsed,
			   "Symbol processing already started.") {
		auto p = getProcess();
		p.init(e, m);

		processes[m] = p;
	}
}

private:
final class Process : Fiber {
	enum StackSize = 32 * 4096;

	SemanticPass pass;

	// What this process requires, when it yielded.
	Requirement requirement;

	this(SemanticPass pass) {
		this.pass = pass;

		super(function() {
			assert(0, "You must initialize process before using it.");
		}, StackSize);
	}

	void init(D, S)(D d, S s) {
		auto state = pass.state;
		reset({
			pass.state = state;
			SymbolAnalyzer(pass).analyze(d, s);
		});
	}
}

struct Requirement {
	import std.bitmanip;
	mixin(taggedClassRef!(
		// sdfmt off
		Symbol, "symbol",
		Step, "step", 2,
		// sdfmt on
	));

	this(Symbol symbol, Step step) {
		this.symbol = symbol;
		this.step = step;
	}
}

alias Step = SemanticPass.Step;
enum LastStep = EnumMembers!Step[$ - 1];

bool checkEnumElements() {
	uint i;
	foreach (s; EnumMembers!Step) {
		if (s != i++) {
			return false;
		}
	}

	return i > 0;
}

static assert(is(Step : uint) && checkEnumElements(),
              "Step enum is ill defined.");

enum isSymbolRange(R) = isInputRange!R && is(ElementType!R : Symbol);
