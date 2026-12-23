module source.swar.util;

auto unalignedLoad(T)(string s) in(s.length >= T.sizeof) {
	return *(cast(T*) s.ptr);
}

auto read(T)(string s) {
	return s.length >= T.sizeof
		? unalignedLoad!T(s)
		: readSlow!T(cast(const(ubyte)[]) s);
}

auto unalignedLoad(T)(const(ubyte)[] data) in(data.length >= T.sizeof) {
	return *(cast(T*) data.ptr);
}

auto read(T)(const(ubyte)[] data) {
	return data.length >= T.sizeof ? unalignedLoad!T(data) : readSlow!T(data);
}

// Out of read, so dmd inlines read. Indexes through ptr, as readSlow is
// inferred @safe, so data[i] would be bounds checked even with -release.
private T readSlow(T)(const(ubyte)[] data) in(data.length < T.sizeof) {
	T v;
	foreach (i; 0 .. data.length) {
		v |= T(data.ptr[i]) << (8 * i);
	}

	return v;
}
