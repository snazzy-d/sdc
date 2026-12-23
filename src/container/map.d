module container.map;

/**
 * A map from keys of type K to values of type V.
 *
 * Maps are values: changing a copy does not change the original.
 * For now, the entries are held in a builtin associative array.
 */
struct Map(K, V) {
private:
	V[K] entries;

public:
	this(this) {
		entries = entries.dup;
	}

	size_t length() const {
		return entries.length;
	}

	inout(V)* opBinaryRight(string op : "in")(K key) inout {
		return key in entries;
	}

	inout(V) get(K key, inout(V) fallback) inout {
		auto v = key in entries;
		return v is null ? fallback : *v;
	}

	void opIndexAssign(V value, K key) {
		entries[key] = value;
	}

	auto byKeyValue() inout {
		return entries.byKeyValue;
	}
}

unittest {
	Map!(string, uint) m;
	assert(m.length == 0);
	assert(("a" in m) is null);
	assert(m.get("a", 42) == 42);

	m["a"] = 1;
	m["b"] = 2;
	assert(m.length == 2);
	assert(*("a" in m) == 1);
	assert(("c" in m) is null);
	assert(m.get("b", 42) == 2);

	m["a"] = 3;
	assert(m.length == 2);
	assert(*("a" in m) == 3);

	uint sum = 0;
	foreach (e; m.byKeyValue) {
		assert(m.get(e.key, 0) == e.value);
		sum += e.value;
	}

	assert(sum == 5);
}

unittest {
	Map!(uint, uint) a;
	a[1] = 1;

	// Copies are independent of each other.
	auto b = a;
	b[1] = 2;
	b[2] = 2;
	assert(a.length == 1);
	assert(*(1 in a) == 1);

	a[3] = 3;
	assert((3 in b) is null);

	const c = a;
	a[1] = 5;
	assert(*(1 in c) == 1);
}
