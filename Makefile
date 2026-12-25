# Blood 0.0.22 is expected on PATH; override with `make BLOOD=/path/to/blood`.
BLOOD ?= blood
# The patched Blood that explores schedules: https://github.com/leynos/bloom
BLOOM ?= bloom

WGPU_VERSION := v29.0.1.1
WGPU_SHA256 := 95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a
WGPU_URL := https://github.com/gfx-rs/wgpu-native/releases/download/$(WGPU_VERSION)/wgpu-linux-x86_64-release.zip
WGPU := $(CURDIR)/.deps/wgpu

# Blood refuses inline assembly in fetched packages, and its own `ui` needs some on Linux
# (anomalyco/blood#229). Workspace members are exempt, so `ui` and friends are checked out,
# unmodified, at the release commit, and copied to `pkg`, the only path their manifests accept.
BLOOD_SRC := .deps/blood-src
BLOOD_TAG := v0.0.22
BLOOD_COMMIT := 0d07ddcf89721ce27cff19f8a346029fc0f28937

export BLOOD_CC := $(CURDIR)/tools/wgpu-cc

.PHONY: all build run check lint test schedules deps

all: check lint test build

build: deps
	$(BLOOD) build manday.main -o ./manday

run: build
	./manday

check: deps
	$(BLOOD) check app

lint: deps
	$(BLOOD) lint app

test: deps
	$(BLOOD) test app

# The renderer under every schedule, then the window loop and the worker under every schedule that
# preempts at most PREEMPTIONS times. One takes seconds; two takes about five minutes.
PREEMPTIONS ?= 1
BOUNDED = --explore --max-preemptions $(PREEMPTIONS) --max-schedules 1000000
schedules: deps
	$(BLOOM) test app -k "a render that calls itself complete" --explore
	$(BLOOM) test app -k "manday.desk.tests.closing" $(BOUNDED)
	$(BLOOM) test app -k "manday.desk.tests.input" $(BOUNDED)

deps: $(WGPU)/lib/libwgpu_native.so pkg/.ready

$(WGPU)/lib/libwgpu_native.so:
	mkdir -p $(WGPU)
	curl -fsSL -o $(WGPU)/wgpu.zip $(WGPU_URL)
	echo "$(WGPU_SHA256)  $(WGPU)/wgpu.zip" | sha256sum -c -
	unzip -oq $(WGPU)/wgpu.zip 'include/*' 'lib/libwgpu_native.so' -d $(WGPU)
	touch $@

pkg/.ready:
	git -c advice.detachedHead=false clone -q --depth 1 --filter=blob:none --sparse \
		--branch $(BLOOD_TAG) https://github.com/anomalyco/blood.git $(BLOOD_SRC)
	test "$$(git -C $(BLOOD_SRC) rev-parse HEAD)" = $(BLOOD_COMMIT)
	git -C $(BLOOD_SRC) sparse-checkout set pkg/abi pkg/ui pkg/verify
	cp -r $(BLOOD_SRC)/pkg .
	touch $@
