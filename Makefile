# closeos. Code is plain Lua (needs `lua` and `luac` 5.3 or newer on the host).
#   make check                      syntax check and host tests (the merge gate)
#   make image M=reactor            build/reactor/: the disk of machines/reactor.lua
#   make eeprom M=bare              build/bare.eeprom.lua: one file for an EEPROM
#   make install M=reactor DISK=dir write the disk into dir (an Ocelot disk folder, say), keeping /etc and /var
#   make images                     build every machine
.DEFAULT_GOAL := help
LUA ?= lua
SRC := $(wildcard os/*.lua os/lib/*.lua os/mcu/*.lua os/svc/*.lua tools/*.lua tests/*.lua machines/*.lua machines/*/*.lua)
MACHINES := $(patsubst machines/%.lua,%,$(wildcard machines/*.lua machines/*/*.lua))

.PHONY: help build test lint fmt fmt-check check clean image images eeprom install
help: ; @sed -n 's/^#   //p' Makefile
build: images
test: ; $(LUA) tests/kernel_test.lua && $(LUA) tests/build_test.lua && $(LUA) tests/mcu_test.lua
lint: ; luac -p $(SRC)
fmt fmt-check: ; @echo "no Lua formatter configured"
check: lint test
clean: ; rm -rf build
image: ; @test -n "$(M)" || (echo "give M=<machine>" && false); $(LUA) tools/build.lua $(M)
eeprom: ; @test -n "$(M)" || (echo "give M=<machine>" && false); $(LUA) tools/build.lua $(M) --eeprom
images: ; @for m in $(filter-out installer,$(MACHINES)) installer; do $(LUA) tools/build.lua $$m || exit 1; done
install: image
	@test -n "$(DISK)" && test -d "$(DISK)" || (echo "give DISK=<existing folder>" && false)
	@if [ -f "$(DISK)/current" ]; then cp "$(DISK)/current" "$(DISK)/previous"; fi
	cp -r build/$(M)/. "$(DISK)/"
	@echo "installed generation $$(cat $(DISK)/current) into $(DISK)"
