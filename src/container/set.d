module container.set;

/**
 * A set of keys of type K.
 *
 * Sets are values: changing a copy does not change the original.
 * For now, the keys are held in a builtin associative array.
 */
struct Set(K) {
private:
	bool[K] keys;

public:
	this(this) {
		keys = keys.dup;
	}

	size_t length() const {
		return keys.length;
	}

	bool opBinaryRight(string op : "in")(K key) const {
		return (key in keys) !is null;
	}

	// Returns whether key was not in the set already.
	bool insert(K key) {
		auto length = keys.length;
		keys[key] = true;
		return keys.length > length;
	}

	// Iteration order is unspecified.
	auto opSlice() inout {
		return keys.byKey;
	}
}

unittest {
	Set!string s;
	assert(s.length == 0);
	assert("a" !in s);
	assert(s[].empty);

	assert(s.insert("a"));
	assert(s.insert("b"));
	assert(!s.insert("a"));
	assert(s.length == 2);
	assert("a" in s);
	assert("c" !in s);

	import std.algorithm, std.array;
	assert(s[].array.sort.equal(["a", "b"]));

	// Copies are independent of each other.
	auto t = s;
	t.insert("c");
	assert("c" !in s);
	assert("c" in t);

	const u = s;
	s.insert("d");
	assert("d" !in u);
}
