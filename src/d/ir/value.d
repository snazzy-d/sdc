module d.ir.value;

import d.ir.constant;
import d.ir.error;
import d.ir.expression;
import d.ir.type;

import source.context;
import source.location;

/**
 * A value, in a single pointer-sized word: a payload that is
 * either an expression or a constant, plus two flag bits
 * stored in the low bits of the payload pointer (class
 * objects are always aligned enough to leave them free).
 *
 * Bit 0: the payload is a constant, not an expression.
 * Bit 1: the payload is the address of the value, not the
 *        value itself, so the value has an address.
 * Bit 2 is unused.
 *
 * The payload is recovered by masking the flags out.
 */
struct Value {
private:
	enum ConstantBit = 1;
	enum AddressBit = 2;
	enum FlagMask = ConstantBit | AddressBit;

	void* payload;

	this(void* value, bool constant, bool hasAddress) {
		auto raw = cast(size_t) value;
		assert((raw & FlagMask) == 0, "Value not properly aligned");
		payload = cast(void*) (raw | (constant ? ConstantBit : 0)
			| (hasAddress ? AddressBit : 0));
	}

	void* pointer() const {
		return cast(void*) (cast(size_t) payload & ~FlagMask);
	}

public:
	static Value withValue(Expression expression) {
		return Value(cast(void*) expression, false, false);
	}

	static Value withValue(Constant constant) {
		return Value(cast(void*) constant, true, false);
	}

	static Value withAddress(Expression expression) {
		return Value(cast(void*) expression, false, true);
	}

	static Value withAddress(Constant constant) {
		return Value(cast(void*) constant, true, true);
	}

	// The value an expression evaluates to. A load is the value at
	// its address, and a constant expression is its constant.
	static Value fromExpression(Expression expression) {
		if (auto l = cast(LoadExpression) expression) {
			auto ce = cast(ConstantExpression) l.address;
			return ce is null ? withAddress(l.address) : withAddress(ce.value);
		}

		auto ce = cast(ConstantExpression) expression;
		return ce is null ? withValue(expression) : withValue(ce.value);
	}

	bool isConstant() const {
		return (cast(size_t) payload & ConstantBit) != 0;
	}

	bool hasAddress() const {
		return (cast(size_t) payload & AddressBit) != 0;
	}

	// Whether there is no value, as in a Value that was never set.
	bool isNull() const {
		return pointer is null;
	}

	@property
	auto expression() inout in(!isConstant(), "Not an expression.") {
		return cast(inout Expression) pointer;
	}

	@property
	auto constant() inout in(isConstant(), "Not a constant.") {
		return cast(inout Constant) pointer;
	}

	@property
	auto type() inout in(!isNull()) {
		// The type sits at the same offset in Constant and
		// Expression, so both branches below read the same
		// address and the optimizer can collapse them into
		// a single load.
		static assert(
			Constant.type.offsetof == Expression.type.offsetof,
			"Expected the type of Value and Expression to be at the same offset.",
		);

		auto found = isConstant() ? constant.type : expression.type;
		if (!hasAddress()) {
			return found;
		}

		auto canonical = found.getCanonical();

		// The type of an error is the error type itself.
		if (canonical.kind == TypeKind.Error) {
			return found;
		}

		return canonical.element;
	}

	// The value as an expression. A constant becomes a ConstantExpression.
	// A value that has an address is loaded. A constant address is both.
	Expression getExpression(Location location) {
		auto value = isConstant()
			? build!ConstantExpression(location, constant)
			: expression;
		if (!hasAddress()) {
			return value;
		}

		auto canonical = value.type.getCanonical();
		if (canonical.kind != TypeKind.Pointer) {
			return .getError(value, location,
			                 "Only pointers can be dereferenced.").expression;
		}

		return build!LoadExpression(location, type, value);
	}

	// The address of the value, as a value. A value with no address
	// is an error. The address bit is cleared: the result is the pointer.
	Value getAddress(Location location) {
		if (hasAddress()) {
			Value address = this;
			address.payload = cast(void*) (cast(size_t) payload & ~AddressBit);
			return address;
		}

		return getError(location, "Expected an lvalue.");
	}

	// An error value. If this value already is an error, it is
	// propagated, so the original diagnostic is not lost.
	Value getError(Location location, string message) {
		return Value.withValue(.getError(this, location, message).constant);
	}

	string toString(const Context c) const {
		auto s = isConstant() ? constant.toString(c) : expression.toString(c);
		return hasAddress() ? "*" ~ s : s;
	}
}

/**
 * An operand of an operation, with where it is.
 */
struct Operand {
	Location location;
	Value value;

	Expression getExpression() {
		return value.getExpression(location);
	}
}

unittest {
	import d.ir.symbol, source.name;

	static assert(Value.sizeof == size_t.sizeof);

	// A Value that was never set is null, whatever it was flagged as.
	assert(Value.init.isNull());
	assert(Value.withValue(cast(Expression) null).isNull());
	assert(Value.withValue(cast(Constant) null).isNull());
	assert(Value.withAddress(cast(Expression) null).isNull());
	assert(Value.withAddress(cast(Constant) null).isNull());

	auto location = Location.init;
	auto intType = Type.get(BuiltinType.Int);
	auto ptrType = intType.getPointer();

	// Expression rvalue: returned as-is. It has no address.
	auto rvalue =
		new ConstantExpression(location,
		                       new IntegerConstant(7, BuiltinType.Int));
	auto fromExpr = Value.withValue(rvalue);
	assert(!fromExpr.isNull());
	assert(!fromExpr.isConstant());
	assert(!fromExpr.hasAddress());
	assert(fromExpr.type == rvalue.type);
	assert(fromExpr.getExpression(location) is rvalue);

	auto missing = fromExpr.getAddress(location);
	assert(!missing.hasAddress());
	auto missingExpr = cast(ErrorExpression) missing.getExpression(location);
	assert(missingExpr !is null);
	assert(missingExpr.error.message == "Expected an lvalue.");

	// Constant rvalue: wrapped, and still has no address.
	auto constant = new IntegerConstant(42, BuiltinType.Int);
	auto fromConstant = Value.withValue(constant);
	assert(!fromConstant.isNull());
	assert(fromConstant.isConstant());
	assert(!fromConstant.hasAddress());
	assert(fromConstant.type == intType);

	auto wrapped =
		cast(ConstantExpression) fromConstant.getExpression(location);
	assert(wrapped !is null);
	assert(wrapped.value is constant);
	assert(wrapped.type == intType);

	auto constantAddress = cast(ErrorExpression)
		fromConstant.getAddress(location).getExpression(location);
	assert(constantAddress !is null);
	assert(constantAddress.error.message == "Expected an lvalue.");

	// Expression that has an address: load the pointer element.
	auto variable = new Variable(location, intType, BuiltinName!"", null);
	auto addr = new VariableExpression(location, variable);
	assert(addr.type == ptrType);

	auto fromAddr = Value.withAddress(addr);
	assert(!fromAddr.isConstant());
	assert(fromAddr.hasAddress());
	assert(fromAddr.type == intType);
	auto addrOf = fromAddr.getAddress(location);
	assert(!addrOf.hasAddress());
	assert(!addrOf.isConstant());
	assert(addrOf.expression is addr);

	auto loaded = cast(LoadExpression) fromAddr.getExpression(location);
	assert(loaded !is null);
	assert(loaded.address is addr);
	assert(loaded.type == intType);

	// Constant address: ConstantExpression, then LoadExpression.
	auto nullPtr = new NullConstant(ptrType);
	auto fromNull = Value.withAddress(nullPtr);
	assert(fromNull.isConstant());
	assert(fromNull.hasAddress());
	assert(fromNull.type == intType);

	auto nullAddr = fromNull.getAddress(location);
	assert(nullAddr.isConstant());
	assert(!nullAddr.hasAddress());
	assert(nullAddr.constant is nullPtr);

	auto nullLoad = cast(LoadExpression) fromNull.getExpression(location);
	assert(nullLoad !is null);
	assert(nullLoad.type == intType);
	auto nullLoadAddr = cast(ConstantExpression) nullLoad.address;
	assert(nullLoadAddr !is null);
	assert(nullLoadAddr.value is nullPtr);

	// An expression is its value.
	auto fromVariable = Value.fromExpression(addr);
	assert(!fromVariable.isConstant());
	assert(!fromVariable.hasAddress());
	assert(fromVariable.expression is addr);

	// A constant expression is its constant.
	auto fromLiteral = Value.fromExpression(rvalue);
	assert(fromLiteral.isConstant());
	assert(!fromLiteral.hasAddress());
	assert(fromLiteral.constant is rvalue.value);

	// A load is the value at its address.
	auto fromLoad = Value.fromExpression(loaded);
	assert(!fromLoad.isConstant());
	assert(fromLoad.hasAddress());
	assert(fromLoad.getAddress(location).expression is addr);

	// A load from a constant is the value at that constant.
	auto fromNullLoad = Value.fromExpression(nullLoad);
	assert(fromNullLoad.isConstant());
	assert(fromNullLoad.hasAddress());
	assert(fromNullLoad.getAddress(location).constant is nullPtr);

	// Has an address, but the payload is not a pointer.
	auto notPointer = Value.withAddress(constant);
	auto deref = cast(ErrorExpression) notPointer.getExpression(location);
	assert(deref !is null);
	assert(deref.error.message == "Only pointers can be dereferenced.");
	auto raw = notPointer.getAddress(location);
	assert(raw.isConstant());
	assert(raw.constant is constant);

	// Existing errors win over a newly generated diagnostic.
	auto boom = new CompileError(location, "boom");
	auto errorValue = Value.withValue(boom.expression);
	assert(errorValue.type.kind == TypeKind.Error);
	auto propagated = cast(ErrorExpression)
		errorValue.getAddress(location).getExpression(location);
	assert(propagated !is null);
	assert(propagated.error.message == "boom");

	// Errors are created, unless one is already there.
	auto created = fromExpr.getError(location, "created");
	assert(!created.hasAddress());
	assert(created.type.kind == TypeKind.Error);
	assert(created.type.error.message == "created");

	auto existing = new CompileError(location, "existing");
	foreach (v; [
		Value.withValue(existing.expression),
		Value.withValue(existing.constant),
		Value.withAddress(existing.expression),
		Value.withAddress(existing.constant)
	]) {
		auto e = v.getError(location, "ignored");
		assert(!e.hasAddress());
		assert(e.type.error is existing);
	}

	// Errors are found whatever the payload is.
	assert(errorize(Value.withValue(boom.expression)) is boom);
	assert(errorize(Value.withValue(boom.constant)) is boom);
	assert(errorize(Value.withAddress(boom.expression)) is boom);
	assert(errorize(Value.withAddress(boom.constant)) is boom);
	assert(errorize(fromExpr) is null);
	assert(errorize(fromConstant) is null);
	assert(errorize(fromAddr) is null);
	assert(errorize(fromNull) is null);

	auto errorExprAddress = Value.withAddress(boom.expression);
	assert(errorExprAddress.type.kind == TypeKind.Error);
	assert(errorExprAddress.type.error.message == "boom");

	auto errorAddress = Value.withAddress(boom.constant);
	assert(errorAddress.type.kind == TypeKind.Error);
	assert(errorAddress.type.error.message == "boom");
	auto propagatedLoad =
		cast(ErrorExpression) errorAddress.getExpression(location);
	assert(propagatedLoad !is null);
	assert(propagatedLoad.error.message == "boom");
	auto propagatedAddr = cast(ErrorExpression)
		errorAddress.getAddress(location).getExpression(location);
	assert(propagatedAddr !is null);
	assert(propagatedAddr.error.message == "boom");
}

unittest {
	auto context = new Context();

	auto location = Location.init;
	auto i = new IntegerConstant(42, BuiltinType.Int);

	// A value is printed as the expression it evaluates to.
	auto e = new ConstantExpression(location, i);
	assert(Value.withValue(i).toString(context) == e.toString(context));
	assert(Value.withValue(e).toString(context) == e.toString(context));

	// A value at an address is printed as a load from it.
	auto load = new LoadExpression(location, i.type, e);
	assert(Value.withAddress(e).toString(context) == load.toString(context));
	assert(Value.withAddress(i).toString(context) == load.toString(context));
}
