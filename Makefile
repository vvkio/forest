install:
	cargo install --locked --path . --force

install-quick:
	cargo install --profile quick --locked --path . --force

install-slim:
	cargo install --no-default-features --features slim --locked --path . --force

install-slim-quick:
	cargo install --profile quick --no-default-features --features slim --locked --path . --force

install-minimum:
	cargo install --no-default-features --locked --path . --force

install-lto-fat:
	cargo install --locked --force --profile release-lto-fat --path .

install-minimum-quick:
	cargo install --profile quick --no-default-features --locked --path . --force

# Installs Forest binaries with default rust global allocator
install-with-rustalloc:
	cargo install --locked --path . --force --no-default-features --features rustalloc

# Installs Forest binaries with MiMalloc global allocator
install-with-mimalloc:
	cargo install --locked --path . --force --no-default-features --features mimalloc

# ============================================================================
# Resource-Efficient Build Targets
# ============================================================================
# These targets optimize for minimal resource usage (memory, disk, bandwidth)
#
# Build Comparison (approximate):
#   install                     - ~120MB, full features, jemalloc
#   install-resource-efficient  - ~80MB,  size-optimized, rustalloc, no tracing
#   install-minimal             - ~70MB,  smallest possible, no F3 sidecar
#   install-minimal-quick       - ~85MB,  fast compile, slim features
#
# Runtime Environment Variables for Resource Optimization:
#   FOREST_CAR_LOADER_FILE_IO=true              - Use file I/O instead of mmap (saves RAM)
#   FOREST_STATE_MIGRATION_THREADS=2            - Limit migration parallelism
#   FOREST_STATE_MIGRATION_DB_WRITE_BUFFER=5000 - Reduce DB buffer (~5MB vs default)
#   FOREST_SNAPSHOT_GC_INTERVAL_EPOCHS=10080    - More frequent GC (3.5 days vs 7 days)
# ============================================================================

# Balanced resource-efficient build: good size/performance trade-off
# Best for: cloud VMs, containers, resource-constrained servers
install-resource-efficient:
	cargo install --profile release-resource-efficient --locked --path . --force --no-default-features --features slim

# Absolute minimal build: smallest possible binary, no F3 sidecar
# Best for: minimal containers, embedded deployments, bandwidth-limited transfers
# Note: Disables F3 consensus sidecar - only use if F3 is not required
install-minimal:
	FOREST_F3_SIDECAR_FFI_BUILD_OPT_OUT=1 cargo install --profile release-minimal --locked --path . --force --no-default-features --features slim,no-f3-sidecar

# Quick minimal build: faster compilation with slim features
# Best for: development iteration on resource-constrained targets
install-minimal-quick:
	FOREST_F3_SIDECAR_FFI_BUILD_OPT_OUT=1 cargo install --profile quick-resource-efficient --locked --path . --force --no-default-features --features slim,no-f3-sidecar

# Resource-efficient with mimalloc: alternative allocator that may perform better for some workloads
# Best for: workloads with many small allocations
install-resource-efficient-mimalloc:
	cargo install --profile release-resource-efficient --locked --path . --force --no-default-features --features mimalloc

install-lint-tools:
	cargo install --locked taplo-cli
	cargo install --locked cargo-deny
	cargo install --locked cargo-spellcheck

# Denotes the architecture of the machine. This is required for direct binary downloads.
# Note that some repositories might use different names for the same architecture.
CPU_ARCH := $(shell \
  ARCH=$$(uname -m); \
  if [ "$$ARCH" = "arm64" ]; then \
    ARCH="aarch64"; \
  fi; \
  echo "$$ARCH" \
)

install-cargo-binstall:
	wget https://github.com/cargo-bins/cargo-binstall/releases/latest/download/cargo-binstall-$(CPU_ARCH)-unknown-linux-musl.tgz
	tar xzf cargo-binstall-$(CPU_ARCH)-unknown-linux-musl.tgz
	cp cargo-binstall ~/.cargo/bin/cargo-binstall

install-lint-tools-ci: install-cargo-binstall
	cargo binstall --no-confirm taplo-cli cargo-spellcheck cargo-deny

clean:
	cargo clean

# Lints with everything we have in our CI arsenal
lint-all: lint deny spellcheck

deny:
	cargo deny check bans licenses sources || (echo "See deny.toml"; false)

spellcheck:
	cargo spellcheck --code 1 || (echo "See .config/spellcheck.md for tips"; false)

lint: license clean lint-clippy
	cargo fmt --all --check
	taplo fmt --check
	taplo lint

# Don't bother linting different allocators
# --quiet: don't show build logs
lint-clippy:
	cargo clippy --all-targets --quiet --no-deps -- --deny=warnings
	cargo clippy --all-targets --no-default-features --features slim --quiet --no-deps -- --deny=warnings
	cargo clippy --all-targets --no-default-features --quiet --no-deps -- --deny=warnings
	cargo clippy --benches --features benchmark-private --quiet --no-deps -- --deny=warnings
	# check docs.rs build
	DOCS_RS=1 cargo clippy --all-targets --quiet --no-deps -- --deny=warnings

DOCKERFILES=$(wildcard Dockerfile*)
lint-docker: $(DOCKERFILES)
	docker run --rm -i hadolint/hadolint < $<

# Formats Rust, TOML and Markdown files.
fmt:
	cargo fmt --all
	taplo fmt
	corepack enable && yarn && yarn md-fmt

md-check:
	corepack enable && yarn && yarn md-check

build:
	cargo build

release:
	cargo build --release

docker-run:
	docker build -t forest:latest -f ./Dockerfile . && docker run forest

test:
	cargo nextest run --workspace --no-fail-fast

	# nextest doesn't run doctests https://github.com/nextest-rs/nextest/issues/16
	# see also lib.rs::doctest_private
	cargo test --doc --features doctest-private

test-release:
	cargo nextest run --cargo-profile quick --workspace --no-fail-fast

test-all: test test-release

# Checks if all headers are present and adds if not
license:
	./scripts/add_license.sh

docs:
	cargo doc --no-deps

.PHONY: $(MAKECMDGOALS)
