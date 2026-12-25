.PHONY: build serve clean prebuild lint fmt favicons

NIX = nix develop --command

# Build the site: run pre-build math script, then zola build
build: prebuild
	$(NIX) zola build

# Serve the site locally with live reload.
# A watchexec process re-runs the prebuild whenever src/ changes; zola serve
# watches content/ and rebuilds from the regenerated files. Without this,
# editing src/ during `make serve` would show no change (zola does not watch
# src/, and it cannot run the prebuild itself). The EXIT trap tears down
# watchexec when zola exits (including on Ctrl-C); errors are suppressed in
# case watchexec already died.
serve: prebuild
	@$(NIX) sh -c 'trap "kill $$! 2>/dev/null || true" EXIT; \
		watchexec -w src --postpone --debounce 500 --shell none -- cargo run --manifest-path scripts/prebuild/Cargo.toml & \
		zola serve'

# Run the pre-build math rendering script
prebuild:
	$(NIX) cargo run --manifest-path scripts/prebuild/Cargo.toml

# Lint everything: clippy on the prebuild script, markdownlint on content
lint:
	$(NIX) cargo clippy --manifest-path scripts/prebuild/Cargo.toml --all-targets -- -D warnings
	$(NIX) markdownlint-cli2

# Format everything: cargo fmt on the prebuild script, markdownlint --fix on content
fmt:
	$(NIX) cargo fmt --manifest-path scripts/prebuild/Cargo.toml
	$(NIX) markdownlint-cli2 --fix

# Regenerate the raster icons from static/favicon.svg, the one source:
# favicon.ico holds 16 and 32 px (base.html links it as the 32x32 fallback);
# apple-touch-icon.png is Apple's 180 px home-screen size, flattened onto the
# parchment colour because iOS shows transparency as black.
favicons:
	$(NIX) sh -c 'set -e; d=$$(mktemp -d); \
		rsvg-convert -w 16 -h 16 static/favicon.svg -o $$d/16.png; \
		rsvg-convert -w 32 -h 32 static/favicon.svg -o $$d/32.png; \
		magick $$d/16.png $$d/32.png static/favicon.ico; \
		rsvg-convert -w 180 -h 180 -b "#F5F4ED" static/favicon.svg -o static/apple-touch-icon.png; \
		rm -r $$d'

# Clean build artifacts
clean:
	rm -rf public content
