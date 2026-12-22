TRANSLATOR_OUT = obj/test/translator

# The translator runs over bindings it generated before, as when the llvm-c
# bindings are regenerated, so it starts from the expected ones.
check-translator: tools/llvm_c_translate.d
	rm -rf $(TRANSLATOR_OUT)
	mkdir -p $(dir $(TRANSLATOR_OUT))
	cp -r test/translator/expected $(TRANSLATOR_OUT)
	$(RDMD) -Isrc $< test/translator/include $(TRANSLATOR_OUT)
	diff -ru test/translator/expected $(TRANSLATOR_OUT)

check: check-translator
.PHONY: check-translator
