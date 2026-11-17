module d.semantic.expression;

import d.semantic.caster;
import d.semantic.semantic;

import d.ast.expression;
import d.ast.type;

import d.ir.constant;
import d.ir.error;
import d.ir.expression;
import d.ir.symbol;
import d.ir.type;
import d.ir.value;

import source.location;

import source.exception;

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

struct ExpressionVisitor {
	private SemanticPass pass;
	alias pass this;

	this(SemanticPass pass) {
		this.pass = pass;
	}

	Expression visit(AstExpression e) {
		return this.dispatch!((e) {
			import std.format;
			throw new CompileException(
				e.location, format!"%s is not supported."(typeid(e)));
		})(e);
	}

	Expression visit(ParenExpression e) {
		return visit(e.expr);
	}

	Expression visit(BooleanLiteral e) {
		return new ConstantExpression(e.location, new BooleanConstant(e.value));
	}

	Expression visit(IntegerLiteral e) {
		return new ConstantExpression(e.location,
		                              new IntegerConstant(e.value, e.type));
	}

	Expression visit(FloatLiteral e) {
		return new ConstantExpression(e.location,
		                              new FloatConstant(e.value, e.type));
	}

	Expression visit(CharacterLiteral e) {
		return new ConstantExpression(e.location,
		                              new CharacterConstant(e.value, e.type));
	}

	Expression visit(NullLiteral e) {
		return new ConstantExpression(e.location, new NullConstant());
	}

	Expression visit(StringLiteral e) {
		return new ConstantExpression(e.location, new StringConstant(e.value));
	}

	Expression visit(__File__Literal e) {
		auto location = e.location;
		auto dloc = location.start.getFullPosition(context).getDebugLocation();

		return new ConstantExpression(
			location, new StringConstant(dloc.filename.toString(context)));
	}

	Expression visit(__Line__Literal e) {
		auto location = e.location;
		auto dloc = location.start.getFullPosition(context).getDebugLocation();

		return new ConstantExpression(
			location, new IntegerConstant(dloc.line, BuiltinType.Int));
	}

private:
	ErrorExpression getError(T...)(T ts, Location location, string msg) {
		return .getError(ts, location, msg).expression;
	}

	ErrorExpression getError(Expression base, string msg) {
		return getError(base, base.location, msg);
	}

	// FIXME: Move this into ValueBuilder.
	public Value getTemporary(Location location, Value value) {
		auto type = value.type;
		if (type.kind == TypeKind.Error) {
			return value;
		}

		import source.name;
		auto v = new Variable(location, type, BuiltinName!"",
		                      value.getExpression(location));
		v.step = Step.Processed;

		return Value.withAddress(new VariableExpression(location, v));
	}

	Value getFinal(Location location, Value value) {
		auto type = value.type;
		if (type.kind == TypeKind.Error) {
			return value;
		}

		import source.name;
		auto v = new Variable(location, type.getParamType(ParamKind.Final),
		                      BuiltinName!"", value.getExpression(location));
		v.step = Step.Processed;

		return Value.withValue(new VariableExpression(location, v));
	}

	Value getReference(Location location, Value value) {
		// Ref variables store the address; provide it directly.
		auto address = value.getAddress(location);
		if (address.type.kind == TypeKind.Error) {
			return address;
		}

		import source.name;
		auto v = new Variable(location, value.type.getParamType(ParamKind.Ref),
		                      BuiltinName!"", address.getExpression(location));
		v.step = Step.Processed;

		return Value.withAddress(new VariableExpression(location, v));
	}

	/**
	 * Store a value, if what it is stored to can be written to.
	 */
	Expression buildAssign(Location location, Value lhs, Value rhs) {
		// Check what is assigned to before what is assigned to it.
		if (!lhs.hasAddress()) {
			import std.format;
			auto message =
				format!"Can't assign to the %s."(describe(location, lhs));
			return lhs.getError(location, message).getExpression(location);
		}

		auto addr = lhs.getAddress(location).getExpression(location);
		rhs = buildImplicitCast(pass, location, lhs.type, rhs);

		// The address is not a pointer if it is an error.
		auto at = addr.type.getCanonical();
		if (at.kind != TypeKind.Pointer || at.element.qualifier.isWritable()) {
			return build!StoreExpression(location, rhs.getExpression(location),
			                             addr);
		}

		import std.format;
		return getError(
			addr, location,
			format!"Can't modify %s."(at.element.toString(context)));
	}

	// What a value is, and how it is written where it is.
	private string describe(Location location, Value value) {
		// What is evaluated before the value does not change what it is.
		while (!value.isConstant()) {
			auto chained = cast(ChainedValueExpression) value.expression;
			if (chained is null) {
				break;
			}

			value = chained.value;
		}

		string kind = "temporary value";
		if (value.type.getCanonical().kind == TypeKind.Function) {
			kind = "function";
		} else if (value.isConstant()) {
			kind = "constant";
		} else if (cast(PolysemousExpression) value.expression) {
			kind = "overload set";
		} else if (auto v = cast(VariableExpression) value.expression) {
			if (v.var.isFinal) {
				kind = "final variable";
			}
		}

		return kind ~ " " ~ location.getFullLocation(context).getSlice();
	}

	/**
	 * Cast both operands of an operation to the type of the operation.
	 */
	void castOperands(alias buildCast)(Type type, ref Operand lhs,
	                                   ref Operand rhs) {
		lhs.value = buildCast(pass, lhs.location, type, lhs.value);
		rhs.value = buildCast(pass, rhs.location, type, rhs.value);
	}

	Expression buildBinary(Location location, AstBinaryOp op, Operand lhs,
	                       Operand rhs) {
		if (op.isOpAssign()) {
			auto lhsRef = getReference(lhs.location, lhs.value);
			auto rhsFinal = getFinal(rhs.location, rhs.value);

			auto type = lhs.value.type;
			auto chained =
				build!ChainedValueExpression(location, rhsFinal, lhsRef);
			auto llhs = Operand(lhs.location, Value.withValue(chained));

			auto e = buildBinary(location, op.getBaseOp(), llhs,
			                     Operand(rhs.location, rhsFinal));

			auto result = Value.fromExpression(e);
			result = buildExplicitCast(pass, location, type, result);

			return buildAssign(location, lhsRef, result);
		}

		Type type;
		BinaryOp bop;
		ICmpOp icmpop;
		final switch (op) with (AstBinaryOp) {
			case Comma:
				return build!ChainedValueExpression(location, lhs.value,
				                                    rhs.value);

			case Assign:
				return buildAssign(lhs.location, lhs.value, rhs.value);

			case Add, Sub:
				auto isSub = op == Sub;
				auto isAdd = op == Add;

				auto lct = lhs.value.type.getCanonical();
				auto rct = rhs.value.type.getCanonical();

				auto isLPtr = lct.kind == TypeKind.Pointer;
				auto isRPtr = rct.kind == TypeKind.Pointer;

				// This is a good old add/sub.
				if (!isLPtr && !isRPtr) {
					goto TransparentBinaryOp;
				}

				// Add is commutative, put the pointer on the lhs.
				if (isAdd && !isLPtr && isRPtr) {
					import std.algorithm;
					swap(lhs, rhs);
					swap(lct, rct);
					swap(isLPtr, isRPtr);
				}

				// Pointer arithmetic.
				if (!isRPtr) {
					auto t = pass.object.getSizeT().type;
					auto offset =
						buildImplicitCast(pass, rhs.location, t, rhs.value);

					auto index = offset.getExpression(rhs.location);
					if (isSub) {
						index = build!UnaryExpression(rhs.location, t,
						                              UnaryOp.Minus, index);
					}

					return build!PointerIndexExpression(
						location, lhs.getExpression(), index);
				}

				// Pointer difference.
				if (isSub && isLPtr && isRPtr) {
					auto t = pass.object.getPtrDiffT().type;
					castOperands!buildExplicitCast(t, lhs, rhs);

					auto d = build!BinaryExpression(
						location, t, BinaryOp.Sub, lhs.getExpression(),
						rhs.getExpression());

					import d.semantic.typepromotion;
					auto etype = getPromotedType(pass, location, lct, rct);

					import d.semantic.sizeof;
					auto isize = SizeofVisitor(pass).visit(etype.element);
					auto esize = new ConstantExpression(
						location, new IntegerConstant(isize, t.builtin));

					return build!BinaryExpression(location, t, BinaryOp.SDiv, d,
					                              esize);
				}

				return getError(rhs.value, lhs.value, location,
				                "Invalid operand types.");

			case Mul, Pow:
				goto TransparentBinaryOp;

			TransparentBinaryOp:
				import d.common.binaryop;
				bop = getTransparentBinaryOp(op);
				goto PromotedBinaryOp;

			case Div, Rem:
				import d.semantic.typepromotion;
				type = getPromotedType(pass, location, lhs.value.type,
				                       rhs.value.type);

				auto bt = type.builtin;
				auto signed = isIntegral(bt) && isSigned(bt);

				import d.common.binaryop;
				bop = getSignedBinaryOp(op, signed);
				goto CastBinaryOp;

			case Or, And, Xor:
			case LeftShift, UnsignedRightShift:
				import d.common.binaryop;
				bop = getBitwizeBinaryOp(op);
				goto PromotedBinaryOp;

			PromotedBinaryOp:
				import d.semantic.typepromotion;
				type = getPromotedType(pass, location, lhs.value.type,
				                       rhs.value.type);

				goto CastBinaryOp;

			case SignedRightShift:
				import d.semantic.typepromotion;
				type = getPromotedType(pass, location, lhs.value.type,
				                       rhs.value.type);

				auto bt = type.builtin;
				bop = (isIntegral(bt) && isSigned(bt))
					? BinaryOp.SignedRightShift
					: BinaryOp.UnsignedRightShift;

				goto CastBinaryOp;

			case LogicalOr, LogicalAnd:
				type = Type.get(BuiltinType.Bool);

				import d.common.binaryop;
				bop = getLogicalBinaryOp(op);

				castOperands!buildExplicitCast(type, lhs, rhs);

				goto BuildBinaryOp;

			CastBinaryOp:
				castOperands!buildImplicitCast(type, lhs, rhs);

				goto BuildBinaryOp;

			BuildBinaryOp:
				return build!BinaryExpression(
					location, type, bop, lhs.getExpression(),
					rhs.getExpression());

			case Concat: {
				type = lhs.value.type;
				if (type.getCanonical().kind != TypeKind.Slice) {
					return
						getError(lhs.value, lhs.location, "Expected a slice.");
				}

				auto appended = buildImplicitCast(
					pass,
					rhs.location,
					(rhs.value.type.getCanonical().kind == TypeKind.Slice)
						? type
						: type.element,
					rhs.value,
				);

				auto concat = pass.object.getArrayConcat();
				auto args =
					[lhs.getExpression(), appended.getExpression(rhs.location)];
				auto callee = handleIFTI(location, concat, args);
				return callCallable(location, callee, args);
			}

			case AddAssign, SubAssign:
			case MulAssign, PowAssign:
			case DivAssign, RemAssign:
			case OrAssign, AndAssign, XorAssign:
			case LeftShiftAssign:
			case UnsignedRightShiftAssign:
			case SignedRightShiftAssign:
			case LogicalOrAssign:
			case LogicalAndAssign:
			case ConcatAssign:
				assert(0, "Assign op should not reach this point!");

			case Equal, Identical:
				icmpop = ICmpOp.Equal;
				goto HandleICmp;

			case NotEqual, NotIdentical:
				icmpop = ICmpOp.NotEqual;
				goto HandleICmp;

			case GreaterThan:
				icmpop = ICmpOp.GreaterThan;
				goto HandleICmp;

			case GreaterEqual:
				icmpop = ICmpOp.GreaterEqual;
				goto HandleICmp;

			case SmallerThan:
				icmpop = ICmpOp.SmallerThan;
				goto HandleICmp;

			case SmallerEqual:
				icmpop = ICmpOp.SmallerEqual;
				goto HandleICmp;

			HandleICmp:
				import d.semantic.typepromotion;
				type = getPromotedType(pass, location, lhs.value.type,
				                       rhs.value.type);
				castOperands!buildImplicitCast(type, lhs, rhs);

				return build!ICmpExpression(
					location, icmpop, lhs.getExpression(), rhs.getExpression());

			case In:
			case NotIn:
				assert(0, "in and !in are not implemented.");

			case LessGreater:
			case LessEqualGreater:
			case UnorderedLess:
			case UnorderedLessEqual:
			case UnorderedGreater:
			case UnorderedGreaterEqual:
			case Unordered:
			case UnorderedEqual:
				assert(0, "Unorderd comparisons are not implemented.");
		}
	}

public:
	Expression visit(AstBinaryExpression e) {
		auto lhs = Operand(e.lhs.location, Value.fromExpression(visit(e.lhs)));
		auto rhs = Operand(e.rhs.location, Value.fromExpression(visit(e.rhs)));
		return buildBinary(e.location, e.op, lhs, rhs);
	}

	Expression visit(AstTernaryExpression e) {
		auto condition = Value.fromExpression(visit(e.condition));
		condition = buildExplicitCast(pass, e.condition.location,
		                              Type.get(BuiltinType.Bool), condition);

		auto trueLocation = e.ifTrue.location;
		auto falseLocation = e.ifFalse.location;
		auto ifTrue = Value.fromExpression(visit(e.ifTrue));
		auto ifFalse = Value.fromExpression(visit(e.ifFalse));

		auto location = e.location;

		import d.semantic.typepromotion;
		auto t = getPromotedType(pass, location, ifTrue.type, ifFalse.type);

		ifTrue = buildExplicitCast(pass, trueLocation, t, ifTrue);
		ifFalse = buildExplicitCast(pass, falseLocation, t, ifFalse);

		auto c = condition.getExpression(e.condition.location);

		// If both branches are addressable, the conditional itself
		// is an lvalue. Build the ternary over the branches'
		// addresses and load through it.
		auto hasAddress = ifTrue.hasAddress() && ifFalse.hasAddress();
		if (hasAddress) {
			ifTrue = ifTrue.getAddress(trueLocation);
			ifFalse = ifFalse.getAddress(falseLocation);
			t = t.getPointer();
		}

		auto ternary = build!TernaryExpression(
			location, t, c, ifTrue.getExpression(trueLocation),
			ifFalse.getExpression(falseLocation));
		return hasAddress
			? Value.withAddress(ternary).getExpression(location)
			: ternary;
	}

	/**
	 * Lower ++/-- to assignment:
	 *  - ++e => e = e + 1,
	 *  - e++ => (tmp = e, e = e + 1, tmp).
	 * This avoids needing a dedicated IR node and backend support.
	 */
	private auto buildIncDecImpl(bool isPre, AstBinaryOp op)(Location loc,
	                                                         Expression expr) {
		// FIXME: check that type is integer or pointer.
		auto type = expr.type;
		auto location = expr.location;

		// Bind the operand's address once, in a reference. The load
		// and the store below both go through it, so the address is
		// computed exactly once, however complex the operand is.
		auto operand = getReference(location, Value.fromExpression(expr));

		import d.ir.constant;
		auto one = new IntegerConstant(1, BuiltinType.Int);

		// Post-inc/dec: snapshot the old value, then assign
		// e = old +/- 1, returning the old value.
		auto old = isPre ? operand : getFinal(location, operand);
		auto add = buildBinary(loc, op, Operand(location, old),
		                       Operand(loc, Value.withValue(one)));

		auto sum = Value.fromExpression(add);
		sum = buildExplicitCast(pass, loc, type, sum);

		auto inc = buildAssign(loc, operand, sum);

		if (isPre) {
			return inc;
		}

		return build!ChainedValueExpression(loc, Value.withValue(inc), old);
	}

	Expression buildPreInc(Location loc, Expression expr) {
		return buildIncDecImpl!(true, AstBinaryOp.Add)(loc, expr);
	}

	Expression buildPreDec(Location loc, Expression expr) {
		return buildIncDecImpl!(true, AstBinaryOp.Sub)(loc, expr);
	}

	Expression buildPostInc(Location loc, Expression expr) {
		return buildIncDecImpl!(false, AstBinaryOp.Add)(loc, expr);
	}

	Expression buildPostDec(Location loc, Expression expr) {
		return buildIncDecImpl!(false, AstBinaryOp.Sub)(loc, expr);
	}

	Expression visit(AstUnaryExpression e) {
		auto expr = visit(e.expr);

		UnaryOp op;
		Type type;
		final switch (e.op) with (AstUnaryOp) {
			case AddressOf:
				static Value getAddress(Location location, Value value) {
					if (value.hasAddress()) {
						return value.getAddress(location);
					}

					// The address of a function is the function itself.
					if (value.isConstant()) {
						auto f = cast(FunctionConstant) value.constant;
						return f is null ? Value() : value;
					}

					// The address of an overload set is the overload set of
					// the addresses of its members.
					auto pe = cast(PolysemousExpression) value.expression;
					if (pe is null) {
						return Value();
					}

					Value[] addrs;
					foreach (candidate; pe.expressions) {
						auto l = candidate.location;
						auto addr =
							getAddress(l, Value.fromExpression(candidate));
						if (!addr.isNull()) {
							addrs ~= addr;
						}
					}

					switch (addrs.length) {
						case 0:
							return Value();

						case 1:
							return addrs[0];

						default:
							import std.algorithm, std.array;
							auto exprs =
								addrs.map!(a => a.getExpression(location))
								     .array();
							return Value.withValue(
								new PolysemousExpression(pe.location, exprs));
					}
				}

				auto location = e.expr.location;
				auto value = Value.fromExpression(expr);
				auto address = getAddress(location, value);
				if (!address.isNull()) {
					return address.getExpression(location);
				}

				import std.format;
				auto message = format!"Can't take the address of the %s."(
					describe(location, value));
				return
					value.getError(location, message).getExpression(location);

			case Dereference:
				auto c = expr.type.getCanonical();
				if (c.kind == TypeKind.Pointer) {
					return build!LoadExpression(e.location, c.element, expr);
				}

				return getError(expr, e.location,
				                "Only pointers can be dereferenced.");

			case PreInc:
				return buildPreInc(e.location, expr);

			case PreDec:
				return buildPreDec(e.location, expr);

			case PostInc:
				return buildPostInc(e.location, expr);

			case PostDec:
				return buildPostDec(e.location, expr);

			case Plus:
				op = UnaryOp.Plus;
				goto IntegralOp;

			case Minus:
				op = UnaryOp.Minus;
				goto IntegralOp;

			case Complement:
				op = UnaryOp.Complement;
				goto IntegralOp;

			IntegralOp:
				import d.semantic.typepromotion;
				type = getPromotedType(pass, expr.location, expr.type,
				                       Type.get(BuiltinType.Int));
				break;

			case Not:
				op = UnaryOp.Not;
				type = Type.get(BuiltinType.Bool);
				break;
		}

		auto operand = Value.fromExpression(expr);
		operand = buildExplicitCast(pass, expr.location, type, operand);

		return build!UnaryExpression(e.location, type, op,
		                             operand.getExpression(expr.location));
	}

	Expression visit(AstCastExpression e) {
		import d.semantic.type;
		auto type = TypeVisitor(pass).visit(e.type);
		auto value = Value.fromExpression(visit(e.expr));
		return buildExplicitCast(pass, e.location, type, value)
			.getExpression(e.location);
	}

	Expression visit(AstArrayLiteral e) {
		import std.algorithm, std.array;
		auto values = e.values.map!(v => visit(v)).array();

		// The type of the first element determine the type of the array.
		auto type =
			values.length > 0 ? values[0].type : Type.get(BuiltinType.Void);

		// Cast all the value to the proper type.
		foreach (ref v; values) {
			auto element = Value.fromExpression(v);
			element = buildImplicitCast(pass, v.location, type, element);

			v = element.getExpression(v.location);
		}

		return build!ArrayLiteral(e.location, type.getSlice(), values);
	}

	Expression buildArgument(Location location, Value arg, ParamType pt) {
		arg = buildImplicitCast(pass, location, pt, arg);

		// Ref parameters take the address of the argument.
		if (pt.isRef) {
			arg = arg.getAddress(location);
		}

		return arg.getExpression(location);
	}

	enum MatchLevel {
		Not,
		TypeConvert,
		QualifierConvert,
		Exact,
	}

	private auto matchArgument(Expression arg, ParamType param) {
		// What has an address can be passed by ref.
		auto value = Value.fromExpression(arg);
		auto kind = value.hasAddress() ? ParamKind.Ref : ParamKind.Regular;
		return matchArgument(value.type.getParamType(kind), param);
	}

	private auto matchArgument(ParamType type, ParamType param) {
		return matchLevel(implicitCastFrom(pass, type, param));
	}

	import d.ir.common;
	private auto matchLevel(CastKind flavor) {
		final switch (flavor) with (CastKind) {
			case Invalid:
				return MatchLevel.Not;

			case UnsignedToPointer, SignedToPointer, PointerToInt:
			case Down, IntToBool, PointerToBool, Trunc:
			case FloatToSigned, FloatToUnsigned:
				assert(0, "Not an implicit cast!");

			case FloatExtend, FloatTrunc:
			case SignedToFloat, UnsignedToFloat:
				return MatchLevel.TypeConvert;

			case UPad, SPad, Bit:
				return MatchLevel.TypeConvert;

			case Qual:
				return MatchLevel.QualifierConvert;

			case Exact:
				return MatchLevel.Exact;
		}
	}

	Expression getFrom(Location location, Function f) {
		import d.semantic.identifier;
		return IdentifierResolver(pass).buildFunValue(location, f)
		                               .getExpression(location);
	}

	Expression getFrom(Location location, Value thisValue, Function f) {
		import d.semantic.identifier;
		return IdentifierResolver(pass).buildFunValue(location, thisValue, f)
		                               .getExpression(location);
	}

	Expression visit(AstCallExpression c) {
		import std.algorithm, std.array;
		auto args = c.arguments.map!(a => visit(a)).array();

		auto location = c.location;
		auto callee = c.callee;

		// FIXME: Have a ThisCallExpression.
		auto te = cast(ThisExpression) callee;
		if (te is null) {
			return handleCall(location, visit(callee), args);
		}

		// FIXME: check if we are in a constructor.
		auto t = thisType.getType().getCanonical();
		if (!t.isAggregate()) {
			assert(0, "ctor on non aggregate not implemented!");
		}

		auto loc = callee.location;
		auto thisValue = getThis(loc);

		auto ctor = findCtor(location, loc, thisValue, args);
		auto thisKind = ctor.type.asFunctionType().contexts[0].paramKind;
		auto call = callCallable(location, ctor, args);

		final switch (thisKind) with (ParamKind) {
			case Regular:
				// Value type, by value.
				return buildAssign(location, thisValue,
				                   Value.fromExpression(call));

			case Final:
				// Classes.
				return call;

			case Ref:
				// Value type, by ref.
				return build!ChainedValueExpression(
					location, Value.withValue(call), thisValue);
		}
	}

	Expression visit(IdentifierCallExpression c) {
		import std.algorithm, std.array;
		auto args = c.arguments.map!(a => visit(a)).array();

		// XXX: Why are doing this here ?
		// Shouldn't this be done in the identifier module ?
		Expression postProcess(T)(T identified) {
			static if (is(T : Value)) {
				auto callee = identified.getExpression(c.callee.location);
				return handleCall(c.location, callee, args);
			} else {
				static if (is(T : Symbol)) {
					if (auto s = cast(OverloadSet) identified) {
						return callOverloadSet(c.location, s, args);
					}
				}

				static if (is(T : Type)) {
					return callType(c.location, c.callee.location, identified,
					                args);
				} else {
					import std.format;
					return getError(
						identified,
						c.location,
						format!"%s isn't callable."(
							c.callee.toString(pass.context))
					);
				}
			}
		}

		// XXX: For some reason this need to be passed a lambda.
		import d.semantic.identifier;
		return IdentifierResolver(pass).buildCall(c.location, c.callee, args)
		                               .apply!(i => postProcess(i))();
	}

	Expression visit(TypeCallExpression e) {
		import d.semantic.type;
		auto t = TypeVisitor(pass).visit(e.type);

		import std.algorithm, std.array;
		auto args = e.arguments.map!(a => visit(a)).array();

		return callType(e.location, e.location, t, args);
	}

	private Expression callType(Location location, Location calleeLoc,
	                            Type callee, Expression[] args) {
		auto t = callee.getCanonical();
		switch (t.kind) with (TypeKind) {
			case Builtin:
				if (args.length == 1) {
					auto arg = args[0];

					auto argument = Value.fromExpression(arg);
					argument = buildImplicitCast(pass, location, t, argument);

					return argument.getExpression(arg.location);
				}

				return getError(t, location, "Expected one argument.");

			case Struct:
				auto s = t.dstruct;
				scheduler.require(s, Step.Signed);

				import d.semantic.defaultinitializer;
				auto di = InstanceBuilder(pass, calleeLoc).visit(s);

				Value instance;
				if (s.isSmall) {
					auto call = callCtor(location, calleeLoc, di, args);
					instance = Value.fromExpression(call);
				} else {
					auto temporary = getTemporary(calleeLoc, di);
					auto call = callCtor(location, calleeLoc, temporary, args);
					instance = Value.withValue(build!ChainedValueExpression(
						location, Value.withValue(call), temporary));
				}

				// The instance is built unqualified, then qualified as t.
				instance = buildExplicitCast(pass, location, t, instance);
				return instance.getExpression(location);

			default:
				return getError(t, location, "Cannot build this type.");
		}
	}

	private
	Expression callCtor(Location location, Location calleeLoc, Value thisValue,
	                    Expression[] args) in(thisValue.type.isAggregate()) {
		auto ctor = findCtor(location, calleeLoc, thisValue, args);
		return callCallable(location, ctor, args);
	}

	// XXX: factorize with NewExpression
	private Expression findCtor(Location location, Location calleeLoc,
	                            Value thisValue, Expression[] args) in {
		import std.format;
		assert(thisValue.type.isAggregate(),
		       format!"%s is not an aggregate!"(thisValue.toString(context)));
	} do {
		auto agg = thisValue.type.aggregate;

		import source.name, d.semantic.identifier;
		return IdentifierResolver(pass)
			.resolveIn(location, agg, BuiltinName!"__ctor")
			.apply!(delegate Expression(i) {
				alias T = typeof(i);
				static if (is(T : Symbol)) {
					if (auto f = cast(Function) i) {
						return getFrom(calleeLoc, thisValue, f);
					}

					if (auto s = cast(OverloadSet) i) {
						// FIXME: overload resolution doesn't do alias this
						// or VRP trunc, so we need a workaround here.
						if (s.set.length == 1) {
							if (auto f = cast(Function) s.set[0]) {
								return getFrom(calleeLoc, thisValue, f);
							}
						}

						import std.algorithm, std.array;
						return chooseOverload(
							location, s.set.map!(delegate Expression(s) {
								if (auto f = cast(Function) s) {
									return getFrom(calleeLoc, thisValue, f);
								}

								// XXX: Template ??!?!!?
								assert(0, "Not a constructor!");
							}).array(), args);
					}
				}

				import std.format;
				return getError(
					i,
					location,
					format!"%s isn't callable."(agg.name.toString(pass.context))
				);
			})();
	}

	private
	Expression handleIFTI(Location location, Template t, Expression[] args) {
		import d.semantic.dtemplate;
		auto i = TemplateInstancier(pass, location, [], args).visit(t);

		import d.semantic.identifier;
		return IdentifierResolver(
			pass
		).buildIn(location, i, t.name).apply!(delegate Expression(identified) {
			alias T = typeof(identified);
			static if (is(T : Value)) {
				return identified.getExpression(location);
			} else {
				import std.format;
				return getError(
					identified, location,
					format!"%s isn't callable."(t.name.toString(pass.context)));
			}
		})();
	}

	private Expression callOverloadSet(Location location, OverloadSet s,
	                                   Expression[] args) {
		import std.algorithm, std.array;
		return callCallable(location, chooseOverload(location, s.set.map!((s) {
			pass.scheduler.require(s, Step.Signed);
			if (auto f = cast(Function) s) {
				return getFrom(location, f);
			} else if (auto t = cast(Template) s) {
				return handleIFTI(location, t, args);
			}

			import std.format;
			throw new CompileException(
				s.location,
				format!"%s is not supported in overload set."(typeid(s))
			);
		}).array(), args), args);
	}

	private static bool checkArgumentCount(bool isVariadic, size_t argCount,
	                                       size_t paramCount) {
		return isVariadic ? argCount >= paramCount : argCount == paramCount;
	}

	// XXX: Take a range instead of an array.
	private
	Expression chooseOverload(Location location, Expression[] candidates,
	                          Expression[] args) {
		import std.algorithm, std.range;
		auto cds =
			candidates.map!(e => findCallable(location, e, args)).filter!((e) {
				auto t = e.type.getCanonical();

				import std.format;
				assert(
					t.kind == TypeKind.Function,
					format!"%s is not a function type."(
						e.type.toString(pass.context))
				);

				auto ft = t.asFunctionType();
				return checkArgumentCount(ft.isVariadic, args.length,
				                          ft.parameters.length);
			});

		auto level = MatchLevel.Not;
		Expression match;
		CandidateLoop: foreach (candidate; cds) {
			auto t = candidate.type.getCanonical();
			assert(t.kind == TypeKind.Function,
			       "We should have filtered function at this point.");

			auto funType = t.asFunctionType();

			auto candidateLevel = MatchLevel.Exact;
			foreach (arg, param; lockstep(args, funType.parameters)) {
				auto argLevel = matchArgument(arg, param);

				// If we don't match high enough.
				if (argLevel < level) {
					continue CandidateLoop;
				}

				final switch (argLevel) with (MatchLevel) {
					case Not:
						// This function don't match, go to next one.
						continue CandidateLoop;

					case TypeConvert, QualifierConvert:
						candidateLevel = min(candidateLevel, argLevel);
						continue;

					case Exact:
						// Go to next argument
						continue;
				}
			}

			if (candidateLevel > level) {
				level = candidateLevel;
				match = candidate;
			} else if (candidateLevel == level) {
				// Check for specialization.
				auto mt = match.type.getCanonical();
				assert(mt.kind == TypeKind.Function,
				       "We should have filtered function at this point.");

				auto prange = lockstep(funType.parameters,
				                       mt.asFunctionType().parameters);

				bool candidateFail;
				bool matchFail;
				foreach (param, matchParam; prange) {
					if (matchArgument(param, matchParam) == MatchLevel.Not) {
						candidateFail = true;
					}

					if (matchArgument(matchParam, param) == MatchLevel.Not) {
						matchFail = true;
					}
				}

				if (matchFail == candidateFail) {
					return getError(candidate, location,
					                "Ambiguous function call.");
				}

				if (matchFail) {
					match = candidate;
				}
			}
		}

		if (match) {
			return match;
		}

		return getError(location, "No candidate for function call.");
	}

	private Expression findCallable(Location location, Expression callee,
	                                Expression[] args) {
		if (auto asPolysemous = cast(PolysemousExpression) callee) {
			return chooseOverload(location, asPolysemous.expressions, args);
		}

		auto type = callee.type.getCanonical();
		if (type.kind == TypeKind.Function) {
			return callee;
		}

		import std.algorithm, std.array;
		import d.semantic.aliasthis;
		auto ar = AliasThisResolver!((identified) {
			alias T = typeof(identified);
			static if (is(T : Value)) {
				return findCallable(location,
				                    identified.getExpression(location), args);
			} else {
				return cast(Expression) null;
			}
		})(pass);

		auto results = ar
			.resolve(location, Value.fromExpression(callee))
			.filter!(e => e !is null && typeid(e) !is typeid(ErrorExpression))
			.array();

		if (results.length == 1) {
			return results[0];
		}

		import std.format;
		return getError(
			callee,
			location,
			format!"You must call function or delegates, not %s."(
				callee.type.toString(context))
		);
	}

	private Expression handleCall(Location location, Expression callee,
	                              Expression[] args) {
		return
			callCallable(location, findCallable(location, callee, args), args);
	}

	private static Function matchFunction(Expression e) {
		if (auto ce = cast(ConstantExpression) e) {
			if (auto fc = cast(FunctionConstant) ce.value) {
				return fc.fun;
			}
		}

		return null;
	}

	private static Function matchFunctionOrDelegate(Expression e) {
		if (auto f = matchFunction(e)) {
			return f;
		}

		if (auto dge = cast(DelegateExpression) e) {
			return dge.method;
		}

		return null;
	}

	// XXX: This assume that callable is the right one,
	//      but not all call sites do the check.
	private Expression callCallable(Location location, Expression callee,
	                                Expression[] args) in {
		auto k = callee.type.getCanonical().kind;
		assert(k == TypeKind.Function || k == TypeKind.Error,
		       callee.toString(context));
	} do {
		auto t = callee.type.getCanonical();
		if (t.kind == TypeKind.Error) {
			return callee;
		}

		auto f = t.asFunctionType();

		auto paramTypes = f.parameters;
		auto returnType = f.returnType;

		// If we don't have enough parameters, try to find default
		// values in the function declaration.
		if (args.length < paramTypes.length) {
			Function fun = matchFunctionOrDelegate(callee);
			if (fun is null) {
				// Can't find the function, error.
				return getError(callee, location,
				                "Cannot identify called function.");
			}

			auto start = args.length + f.contexts.length;
			auto stop = paramTypes.length + f.contexts.length;
			auto params = fun.params[start .. stop];
			foreach (p; params) {
				if (p.value is null) {
					return getError(callee, location,
					                "Insufficient parameter count.");
				}

				args ~= p.value;
			}
		} else if (args.length > paramTypes.length && !f.isVariadic) {
			return getError(callee, location, "Too many parameters.");
		}

		import std.range;
		foreach (ref arg, pt; lockstep(args, paramTypes)) {
			arg = buildArgument(arg.location, Value.fromExpression(arg), pt);
		}

		// If this is an intrinsic, create an intrinsic expression.
		if (auto fun = matchFunction(callee)) {
			if (auto i = fun.intrinsicID) {
				return build!IntrinsicExpression(location, returnType.getType(),
				                                 i, args);
			}
		}

		return buildCall(location, callee, args);
	}

	public Expression buildCall(Location location, Expression callee,
	                            Expression[] args) {
		bool refReturn = false;
		auto call = build!CallExpression(location, callee, args);
		if (auto c = cast(CallExpression) call) {
			refReturn = c.refReturn;
		}

		if (!refReturn) {
			return call;
		}

		return build!LoadExpression(location, call.type.element, call);
	}

	// XXX: factorize with findCtor
	Expression visit(AstNewExpression e) {
		import std.algorithm, std.array;
		auto args = e.arguments.map!(a => visit(a)).array();

		import d.semantic.type;
		auto type = TypeVisitor(pass).visit(e.type);

		import d.semantic.defaultinitializer;
		auto di =
			NewBuilder(pass, e.location).visit(type).getExpression(e.location);
		auto hackForDg = (&di)[0 .. 1];

		import source.name, d.semantic.identifier;
		auto ctor = IdentifierResolver(pass)
			.resolveIn(e.location, type, BuiltinName!"__ctor")
			.apply!(delegate Function(identified) {
				static if (is(typeof(identified) : Symbol)) {
					if (auto f = cast(Function) identified) {
						pass.scheduler.require(f, Step.Signed);
						return f;
					}

					if (auto s = cast(OverloadSet) identified) {
						auto m = chooseOverload(
							e.location, s.set.map!(delegate Expression(s) {
								if (auto f = cast(Function) s) {
									return new DelegateExpression(e.location,
									                              hackForDg, f);
								}

								assert(0, "Not a constructor!");
							}).array(), args);

						// XXX: find a clean way to achieve this.
						return (cast(DelegateExpression) m).method;
					}
				}

				assert(0, "Gimme some constructor!");
			})();

		// First parameter is compiler magic.
		auto parameters = ctor.type.parameters[1 .. $];

		import std.range;
		assert(args.length >= parameters.length);
		foreach (ref arg, pt; lockstep(args, parameters)) {
			arg = buildArgument(arg.location, Value.fromExpression(arg), pt);
		}

		if (type.getCanonical().kind != TypeKind.Class) {
			type = type.getPointer();
		}

		return build!NewExpression(e.location, type, di, ctor, args);
	}

	Value getThis(Location location) {
		import d.semantic.identifier;
		return IdentifierResolver(pass).getThis(location);
	}

	Expression visit(ThisExpression e) {
		auto location = e.location;
		return getThis(location).getExpression(location);
	}

	Value getIndex(Location location, Value indexed, Value index) {
		index = buildImplicitCast(pass, location, pass.object.getSizeT().type,
		                          index);
		auto i = index.getExpression(location);

		Expression addr;
		auto t = indexed.type.getCanonical();
		switch (t.kind) with (TypeKind) {
			case Pointer:
				auto ptr = indexed.getExpression(location);
				addr = build!PointerIndexExpression(location, ptr, i);
				break;

			case Slice:
				auto slice = indexed.getExpression(location);
				addr = build!SliceIndexExpression(location, slice, i);
				break;

			case Array:
				// If the array has no address, extract the element.
				if (!indexed.hasAddress()) {
					auto array = indexed.getExpression(location);
					auto extract =
						build!ArrayExtractExpression(location, t.element, array,
						                             i);
					return Value.withValue(extract);
				}

				auto base =
					indexed.getAddress(location).getExpression(location);
				addr = build!ArrayIndexExpression(location, base, i);
				break;

			default:
				import std.format;
				auto message =
					format!"Can't index %s."(indexed.type.toString(context));
				return indexed.getError(location, message);
		}

		return Value.withAddress(addr);
	}

	Expression visit(AstIndexExpression e) {
		auto location = e.location;
		auto indexed = Value.fromExpression(visit(e.indexed));

		import std.algorithm, std.array;
		auto arguments = e.arguments.map!(e => visit(e)).array();
		assert(arguments.length == 1,
		       "Multiple argument index are not supported!");

		auto index = Value.fromExpression(arguments[0]);
		return getIndex(location, indexed, index).getExpression(location);
	}

	Expression visit(AstSliceExpression e) {
		auto sliced = visit(e.sliced);
		auto t = sliced.type.getCanonical();

		if (e.first.length != 1 || e.second.length != 1) {
			return getError(sliced, e.location,
			                "Slice needs one lower and one upper bound.");
		}

		auto sizeType = pass.object.getSizeT().type;
		auto firstExpr = e.first[0];
		auto secondExpr = e.second[0];
		auto firstBound =
			Operand(firstExpr.location, Value.fromExpression(visit(firstExpr)));
		auto secondBound = Operand(secondExpr.location,
		                           Value.fromExpression(visit(secondExpr)));
		castOperands!buildImplicitCast(sizeType, firstBound, secondBound);

		auto first = firstBound.getExpression();
		auto second = secondBound.getExpression();

		switch (t.kind) with (TypeKind) {
			case Pointer:
				return build!PointerSliceExpression(e.location, sliced, first,
				                                    second);

			case Slice:
				return build!SliceSliceExpression(e.location, sliced, first,
				                                  second);

			case Array:
				auto sloc = sliced.location;
				auto base = Value.fromExpression(sliced).getAddress(sloc);

				sliced = base.getExpression(sloc);
				return build!ArraySliceExpression(e.location, sliced, first,
				                                  second);

			default:
				import std.format;
				return getError(sliced, e.location,
				                format!"Can't slice %s."(t.toString(context)));
		}
	}

	private Expression handleTypeid(Location location, Expression e) {
		auto c = e.type.getCanonical();
		if (c.kind != TypeKind.Class) {
			return getTypeInfo(location, e.type);
		}

		return build!DynamicTypeidExpression(
			location, Type.get(pass.object.getClassInfo()), e);
	}

	Expression getTypeInfo(Location location, Type t) {
		t = t.getCanonical();
		if (t.kind == TypeKind.Class) {
			return getClassInfo(location, t.dclass);
		}

		// FIXME: Have some kind of builder for constant, and make
		//        ErrorExpression a Constant.
		if (auto e = errorize(t)) {
			return e.expression;
		}

		return new ConstantExpression(
			location,
			new TypeidConstant(Type.get(pass.object.getTypeInfo()), t)
		);
	}

	auto getClassInfo(Location location, Class c) {
		return new ConstantExpression(
			location,
			new TypeidConstant(Type.get(pass.object.getClassInfo()),
			                   Type.get(c))
		);
	}

	Expression visit(AstTypeidExpression e) {
		return handleTypeid(e.location, visit(e.argument));
	}

	Expression visit(AstStaticTypeidExpression e) {
		import d.semantic.type;
		return getTypeInfo(e.location, TypeVisitor(pass).visit(e.argument));
	}

	Expression visit(IdentifierTypeidExpression e) {
		import d.semantic.identifier;
		return IdentifierResolver(pass)
			.build(e.argument).apply!(delegate Expression(identified) {
				alias T = typeof(identified);
				static if (is(T : Type)) {
					return getTypeInfo(e.location, identified);
				} else static if (is(T : Value)) {
					return handleTypeid(e.location,
					                    identified.getExpression(e.location));
				} else {
					import std.format;
					return getError(
						identified,
						e.location,
						format!"Can't get typeid of %s."(
							e.argument.toString(pass.context))
					);
				}
			})();
	}

	Expression visit(IdentifierExpression e) {
		import d.semantic.identifier;
		return IdentifierResolver(pass)
			.build(e.identifier).apply!(delegate Expression(identified) {
				alias T = typeof(identified);
				static if (is(T : Value)) {
					return identified.getExpression(e.location);
				} else {
					static if (is(T : Symbol)) {
						if (auto s = cast(OverloadSet) identified) {
							return buildPolysemous(e.location, s);
						}
					}

					import std.format;
					return getError(
						identified,
						e.location,
						format!"%s isn't an expression."(
							e.identifier.toString(pass.context))
					);
				}
			})();
	}

	private Expression buildPolysemous(Location location, OverloadSet s) {
		import std.algorithm, std.array;
		import d.semantic.identifier;
		auto exprs = s
			.set
			.map!(s => IdentifierResolver(pass)
				.postProcess(location, s)
				.apply!(delegate Expression(identified) {
					alias T = typeof(identified);
					static if (is(T : Value)) {
						return identified.getExpression(location);
					} else static if (is(T : Type)) {
						assert(0, "Type can't be overloaded!");
					} else {
						// TODO: handle templates.
						import std.format;
						throw new CompileException(
							identified.location,
							format!"%s is not supported in overload set."(
								typeid(identified))
						);
					}
				})())
			.array();
		return new PolysemousExpression(location, exprs);
	}

	import d.ast.declaration, d.ast.statement;
	private auto handleDgs(Location location, string prefix, ParamDecl[] params,
	                       bool isVariadic, BlockStatement fbody) {
		// FIXME: can still collide with mixins,
		// but that should rare enough for now.
		import std.conv;
		auto offset = location.getFullLocation(context).getStartOffset();
		auto name = context.getName(prefix ~ offset.to!string());

		auto d = new FunctionDeclaration(
			location,
			defaultStorageClass,
			AstType.getAuto().getParamType(ParamKind.Regular),
			name,
			params,
			isVariadic,
			fbody
		);

		auto f =
			new Function(location, currentScope, FunctionType.init, name, []);

		f.hasContext = true;

		import d.semantic.symbol;
		SymbolAnalyzer(pass).analyze(d, f);
		scheduler.require(f);

		return getFrom(location, f);
	}

	Expression visit(DelegateLiteral e) {
		return handleDgs(e.location, "__dg", e.params, e.isVariadic, e.fbody);
	}

	Expression visit(Lambda e) {
		auto v = e.value;
		return handleDgs(
			e.location,
			"__lambda",
			e.params,
			false,
			new BlockStatement(v.location, [new ReturnStatement(v.location, v)])
		);
	}

	import d.ast.conditional;
	Expression visit(Mixin!AstExpression e) {
		auto value = Value.fromExpression(visit(e.value));
		auto str = evalString(value);
		auto pos = context.registerMixin(e.location, str);

		import source.dlexer;
		auto trange = lex(pos, context);

		import d.parser.base, d.parser.expression;
		trange.match(TokenType.Begin);
		return visit(trange.parseExpression());
	}
}
