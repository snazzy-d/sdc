bool isEven(uint n) {
	return n == 0 || isOdd(n - 1);
}

bool isOdd(uint n) {
	return n != 0 && isEven(n - 1);
}

auto countDown(uint n) {
	return n == 0 ? 0 : countUp(n - 1);
}

uint countUp(uint n) {
	return n == 0 ? 0 : countDown(n - 1);
}

unittest mutual_recursion {
	assert(isEven(4) && isOdd(3));
	assert(countDown(5) == 0);
}

struct Node {
	Edge* edge;
}

struct Edge {
	Node node;
}

class Left {
	Right right;
}

class Right {
	Left left;
}

unittest indirection {
	Edge e;
	e.node.edge = &e;
	assert(e.node.edge is &e);

	auto l = new Left();
	l.right = new Right();
	l.right.left = l;
	assert(l.right.left is l);
}

auto sizeOfSized() {
	return Sized.sizeof;
}

struct Sized {
	long a;

	auto size() {
		return sizeOfSized();
	}
}

unittest return_type_and_layout {
	Sized s;
	assert(s.size() == 8);
}

enum SizeOfMeasured = Measured.sizeof;

struct Measured {
	long a;

	auto size() {
		return SizeOfMeasured;
	}
}

unittest constant_and_layout {
	Measured m;
	assert(m.size() == 8);
}

size_t sizeOfCounted = Counted.sizeof;

struct Counted {
	long a;

	auto size() {
		return sizeOfCounted;
	}
}

unittest global_and_layout {
	Counted c;
	assert(c.size() == 8);
}

struct Outer {
	Inner inner;

	auto getInner() {
		return inner.getInner();
	}
}

struct Inner {
	Outer* outer;
	int value;

	auto getInner() {
		return outer.inner;
	}
}

unittest field_and_return_type {
	Outer o;
	o.inner.outer = &o;
	o.inner.value = 42;
	assert(o.getInner().value == 42);
}

struct First {
	Second second;

	auto getSecond() {
		return second.getThird();
	}
}

struct Second {
	Third third;

	auto getThird() {
		return third.getSecond();
	}
}

struct Third {
	First* first;

	auto getSecond() {
		return first.second;
	}
}

unittest field_and_return_type_chain {
	First f;
	f.second.third.first = &f;
	assert(f.getSecond().third.first is &f);
}

struct Link(T) {
	T* next;

	ref Link nextLink() {
		return next.link();
	}
}

struct Linked {
	Link!Linked _link;
	int value;

	ref Link!Linked link() {
		return _link;
	}
}

unittest template_and_layout {
	Linked a, b;
	a.link().next = &b;
	b.link().next = &a;
	a.value = 42;
	assert(a.link().nextLink().next.value == 42);
}
