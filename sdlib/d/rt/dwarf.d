module d.rt.dwarf;

import d.rt.unwind;

alias uintptr_t = size_t;

enum Format {
	Absptr = 0x00,
	Uleb128 = 0x01,
	Udata2 = 0x02, // unsigned 2-byte
	Udata4 = 0x03,
	Udata8 = 0x04,
	Sleb128 = 0x09,
	Sdata2 = 0x0a,
	Sdata4 = 0x0b,
	Sdata8 = 0x0c,
}

enum Base {
	Absptr = 0x00,
	Pcrel = 0x10, // relative to program counter
	Textrel = 0x20, // relative to .text
	Datarel = 0x30, // relative to .got or .eh_frame_hdr
	Funcrel = 0x40, // relative to beginning of function
	Aligned = 0x50, // is an aligned void*
}

struct Encoding {
	private ubyte encoding;

	enum Omit = 0xff;
	enum Indirect = 0x80;

	this(ubyte encoding) {
		this.encoding = encoding;
	}

	Format getFormat() {
		return cast(Format) (encoding & 0x0f);
	}

	Base getBase() {
		return cast(Base) (encoding & 0x70);
	}

	bool isIndirect() {
		return !!(encoding & Indirect);
	}

	bool isOmit() {
		return encoding == Omit;
	}

	uint getSize() {
		if (isOmit()) {
			return 0;
		}

		switch (encoding & 0x07) {
			case Format.Absptr:
				// XXX: remove cast when VRP is in.
				return cast(uint) size_t.sizeof;

			case Format.Udata2:
				return 2;

			case Format.Udata4:
				return 4;

			case Format.Udata8:
				return 8;

			default:
				assert(0);
		}
	}
}

uintptr_t read_uleb128(ref const(ubyte)* p) {
	uintptr_t result = 0;
	uint shift = 0;
	ubyte b;

	do {
		b = *p++;
		result |= (cast(uintptr_t) (b & 0x7f) << shift);
		shift += 7;
	} while (b & 0x80);

	return result;
}

ptrdiff_t read_sleb128(ref const(ubyte)* p) {
	uint shift = 0;
	ubyte b;
	ptrdiff_t result = 0;

	do {
		b = *p++;
		result |= (cast(long) (b & 0x7f) << shift);
		shift += 7;
	} while (b & 0x80);

	// Sign-extend if the value is negative.
	if (shift < 8 * result.sizeof && (b & 0x40) != 0) {
		result |= -(1L << shift);
	}

	return result;
}

ubyte read_ubyte(ref const(ubyte)* p) {
	return *p++;
}

T read_unaligned(T)(ref const(ubyte)* p) {
	import core.stdc.string;

	T value;
	memcpy(&value, p, T.sizeof);

	p += T.sizeof;
	return value;
}

uintptr_t read_encoded(ref const(ubyte)* p, _Unwind_Context* ctx,
                       Encoding encoding) {
	if (encoding.isOmit()) {
		import core.stdc.stdlib, core.stdc.stdio;
		printf("Encoding specifies omit flag, should not read.\n");
		exit(-1);
	}

	if (encoding.getBase() == Base.Aligned) {
		// Aligned values are pointers stored at the next aligned address.
		enum Mask = uintptr_t.sizeof - 1;
		p = cast(const(ubyte)*) ((cast(uintptr_t) p + Mask) & ~Mask);
	}

	uintptr_t base;
	switch (encoding.getBase()) {
		case Base.Absptr:
		case Base.Aligned:
			break;

		case Base.Pcrel:
			base = cast(uintptr_t) p;
			break;

		case Base.Textrel:
			base = cast(uintptr_t) _Unwind_GetTextRelBase(ctx);
			break;

		case Base.Datarel:
			base = cast(uintptr_t) _Unwind_GetDataRelBase(ctx);
			break;

		case Base.Funcrel:
			base = cast(uintptr_t) _Unwind_GetRegionStart(ctx);
			break;

		default:
			import core.stdc.stdlib, core.stdc.stdio;
			printf("BASE NOT SUPPORTED %d\n", encoding.getBase());
			exit(-1);
	}

	uintptr_t offset;
	switch (encoding.getFormat()) {
		case Format.Uleb128:
			offset = read_uleb128(p);
			break;

		case Format.Sleb128:
			offset = read_sleb128(p);
			break;

		case Format.Absptr:
			offset = read_unaligned!uintptr_t(p);
			break;

		case Format.Udata2:
			offset = read_unaligned!ushort(p);
			break;

		case Format.Udata4:
			offset = read_unaligned!uint(p);
			break;

		case Format.Udata8:
			offset = read_unaligned!ulong(p);
			break;

		case Format.Sdata2:
			offset = read_unaligned!short(p);
			break;

		case Format.Sdata4:
			offset = read_unaligned!int(p);
			break;

		case Format.Sdata8:
			offset = read_unaligned!long(p);
			break;

		default:
			import core.stdc.stdlib, core.stdc.stdio;
			printf("FORMAT NOT SUPPORTED %d\n", encoding.getFormat());
			exit(-1);
	}

	// Catch-all clauses have a null type, which compilers write as 0 whatever
	// the encoding. Adding the base would turn a PC-relative null into the
	// address of its own entry in the type table.
	if (offset == 0) {
		return 0;
	}

	auto result = base + offset;
	if (encoding.isIndirect()) {
		result = *(cast(uintptr_t*) result);
	}

	return result;
}

struct LsdHeaderInfo {
	_Unwind_Ptr start;
	_Unwind_Ptr lpStart;

	Encoding callSiteEncoding;
	Encoding typeEncoding;

	const(ubyte)* typeTable;
	const(ubyte)* actionTable;
}

auto parseLsdHeader(ref const(ubyte)* p, _Unwind_Context* ctx) {
	LsdHeaderInfo infos;

	// infos.start = ctx ? _Unwind_GetRegionStart(ctx) : null;
	if (ctx !is null) {
		infos.start = _Unwind_GetRegionStart(ctx);
	}

	auto encoding = Encoding(*p++);
	/+
	info.lpStart = encoding.isOmit()
		? infos.start
		: read_encoded_value(p, ctx, encoding);
	+/
	if (encoding.isOmit()) {
		infos.lpStart = infos.start;
	} else {
		auto encoded = read_encoded(p, ctx, encoding);
		infos.lpStart = cast(void*) encoded;
	}

	infos.typeEncoding = Encoding(*p++);
	if (!infos.typeEncoding.isOmit()) {
		auto tmp = read_uleb128(p);
		infos.typeTable = p + tmp;
	}

	infos.callSiteEncoding = Encoding(*p++);
	auto tmp = read_uleb128(p);
	infos.actionTable = p + tmp;

	return infos;
}

unittest read_uleb128 {
	static check(ubyte[] data, size_t expected) {
		const(ubyte)* p = data.ptr;
		assert(read_uleb128(p) == expected);
		assert(p == data.ptr + data.length);
	}

	check([0x00], 0);
	check([0x7f], 127);
	check([0x80, 0x01], 128);
	check([0xe5, 0x8e, 0x26], 624485);
}

unittest read_sleb128 {
	static check(ubyte[] data, ptrdiff_t expected) {
		const(ubyte)* p = data.ptr;
		assert(read_sleb128(p) == expected);
		assert(p == data.ptr + data.length);
	}

	check([0x02], 2);
	check([0x7e], -2);
	check([0xff, 0x00], 127);
	check([0x81, 0x7f], -127);
	check([0x80, 0x01], 128);
	check([0x80, 0x7f], -128);
	check([0xc0, 0xbb, 0x78], -123456);
}

unittest getSize {
	static check(uint encoding, uint expected) {
		auto e = Encoding(cast(ubyte) encoding);
		assert(e.getSize() == expected);
	}

	check(Encoding.Omit, 0);
	check(Format.Absptr, size_t.sizeof);
	check(Format.Udata2, 2);
	check(Format.Sdata2, 2);
	check(Format.Udata4, 4);
	check(Format.Sdata4, 4);
	check(Format.Udata8, 8);
	check(Format.Sdata8, 8);
	check(Encoding.Indirect | Base.Pcrel | Format.Sdata4, 4);
}

unittest read_encoded_formats {
	static check(Format format, ubyte[] data, long expected) {
		// Values are not aligned in exception tables.
		size_t[3] buffer;
		foreach (offset; 0 .. 2) {
			auto start = cast(ubyte*) buffer.ptr + offset;
			foreach (i, b; data) {
				start[i] = b;
			}

			const(ubyte)* p = start;
			auto e = Encoding(cast(ubyte) format);
			assert(cast(long) read_encoded(p, null, e) == expected);
			assert(p == start + data.length);
		}
	}

	check(Format.Absptr, [0x01, 0x02, 0, 0, 0, 0, 0, 0x80], 0x8000000000000201);
	check(Format.Uleb128, [0xe5, 0x8e, 0x26], 624485);
	check(Format.Sleb128, [0xc0, 0xbb, 0x78], -123456);
	check(Format.Udata2, [0xfe, 0x7f], 0x7ffe);
	check(Format.Udata2, [0xfe, 0xff], 0xfffe);
	check(Format.Sdata2, [0xfe, 0x7f], 0x7ffe);
	check(Format.Sdata2, [0xfe, 0xff], -2);
	check(Format.Udata4, [0xfe, 0xff, 0xff, 0x7f], 0x7ffffffe);
	check(Format.Udata4, [0xfe, 0xff, 0xff, 0xff], 0xfffffffe);
	check(Format.Sdata4, [0xfe, 0xff, 0xff, 0x7f], 0x7ffffffe);
	check(Format.Sdata4, [0xfe, 0xff, 0xff, 0xff], -2);
	check(Format.Udata8, [0xfe, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x7f],
	      0x7ffffffffffffffe);
	check(Format.Udata8, [0xfe, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], -2);
	check(Format.Sdata8, [0xfe, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x7f],
	      0x7ffffffffffffffe);
	check(Format.Sdata8, [0xfe, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], -2);
}

unittest read_encoded_pcrel {
	int[2] table = [-4, 42];
	auto p = cast(const(ubyte)*) table.ptr;
	auto e = Encoding(cast(ubyte) (Base.Pcrel | Format.Sdata4));

	assert(read_encoded(p, null, e) == cast(size_t) table.ptr - 4);
	assert(read_encoded(p, null, e) == cast(size_t) &table[1] + 42);
	assert(p == cast(const(ubyte)*) &table[1] + 4);
}

unittest read_encoded_indirect {
	size_t value = 42;
	size_t[1] slot = [cast(size_t) &value];

	auto p = cast(const(ubyte)*) slot.ptr;
	auto e = Encoding(cast(ubyte) (Encoding.Indirect | Format.Absptr));
	assert(read_encoded(p, null, e) == 42);
	assert(p == cast(const(ubyte)*) &slot[0] + size_t.sizeof);

	// Position independent code points to a slot relatively to the entry.
	int[1] table;
	table[0] = cast(int) (cast(ptrdiff_t) slot.ptr - cast(ptrdiff_t) table.ptr);

	p = cast(const(ubyte)*) table.ptr;
	e = Encoding(cast(ubyte) (Encoding.Indirect | Base.Pcrel | Format.Sdata4));
	assert(read_encoded(p, null, e) == cast(size_t) &value);
}

unittest read_encoded_null {
	// Type tables encode the type that catches everything as null.
	int[2] table = [0, 42];
	auto p = cast(const(ubyte)*) table.ptr;

	auto e = Encoding(cast(ubyte) (Base.Pcrel | Format.Sdata4));
	assert(read_encoded(p, null, e) == 0);

	p = cast(const(ubyte)*) table.ptr;
	e = Encoding(cast(ubyte) (Encoding.Indirect | Base.Pcrel | Format.Sdata4));
	assert(read_encoded(p, null, e) == 0);
}

unittest read_encoded_aligned {
	size_t[3] table;
	table[1] = 0x0123456789abcdef;
	auto e = Encoding(Base.Aligned);

	auto p = cast(const(ubyte)*) &table[1];
	assert(read_encoded(p, null, e) == 0x0123456789abcdef);
	assert(p == cast(const(ubyte)*) &table[2]);

	p = cast(const(ubyte)*) table.ptr + 1;
	assert(read_encoded(p, null, e) == 0x0123456789abcdef);
	assert(p == cast(const(ubyte)*) &table[2]);

	// Only DW_EH_PE_aligned itself is aligned.
	size_t value = 42;
	auto address = cast(size_t) &value;

	size_t[3] slot;
	import core.stdc.string;
	memcpy(cast(ubyte*) slot.ptr + 1, &address, size_t.sizeof);

	// FIXME: This reads the slot at the next aligned address.
	p = cast(const(ubyte)*) slot.ptr + 1;
	e = Encoding(cast(ubyte) (Encoding.Indirect | Base.Aligned));
	assert(read_encoded(p, null, e) == 0);
	assert(p == cast(const(ubyte)*) &slot[2]);
}
