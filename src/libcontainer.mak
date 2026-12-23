LIBCONTAINER_SRC = $(wildcard src/container/*.d)

LIBCONTAINER = lib/libcontainer.a

obj/container.o: $(LIBCONTAINER_SRC)
	@mkdir -p lib obj
	$(DMD) -c -of"$@" $(LIBCONTAINER_SRC) -makedeps="$@.deps" $(DFLAGS)

$(LIBCONTAINER): obj/container.o
	ar rcs "$@" $^

check-container: $(LIBCONTAINER_SRC)
	$(RDMD) $(DFLAGS) -unittest -i $(addprefix --extra-file=, $^) --eval="assert(true)"

check: check-container
.PHONY: check-container
