# DJ Light Engine - developer entry points
SHELL := /bin/bash
VERSION ?= 2.0.0

.PHONY: help setup build app test soak probe snapshots install package clean clean-all

help:
	@echo "DJ Light Engine targets:"
	@echo "  make setup      Check toolchain and OS requirements (no installs)"
	@echo "  make build      Release build of the SwiftPM products"
	@echo "  make app        Build build/DJ Light Engine.app (ad-hoc signed)"
	@echo "  make test       Run the Swift Testing suite (77 tests)"
	@echo "  make snapshots  Render offscreen UI snapshots to docs/screenshots-test"
	@echo "  make soak       Short 60 s simulated pipeline soak (no LED strip needed)"
	@echo "  make probe      Run the offline WAV probe on your own WAV files (WAV=...)"
	@echo "  make install    Build and copy the app to /Applications (or ~/Applications)"
	@echo "  make package    Build ZIP + DMG + SHA256SUMS.txt into dist/"
	@echo "  make clean      Remove build/ and dist/"
	@echo "  make clean-all  Also remove .build/"

setup:
	./scripts/bootstrap.sh

build:
	swift build -c release

app:
	VERSION=$(VERSION) ./scripts/build.sh

test:
	./scripts/run_tests.sh

snapshots:
	swift build -c release
	DJLE_CONFIG_DIR="$$(mktemp -d)/Library/Application Support/DJLightEngine" \
	  .build/release/DJLightEngine --snapshot docs/screenshots-test

soak:
	swift build -c release
	.build/release/DJLightEngineSoak --seconds 60 --out dist-soak.json

probe:
	@test -n "$(WAV)" || (echo "Usage: make probe WAV='/path/a.wav /path/b.wav'" && exit 2)
	swift build -c release
	.build/release/DJLightEngineMusicProbe $(WAV) --max-seconds 120 --out music-probe.json

install: app
	./scripts/install.sh

package:
	VERSION=$(VERSION) ./scripts/package_dmg.sh

clean:
	./scripts/clean.sh

clean-all:
	./scripts/clean.sh --all
