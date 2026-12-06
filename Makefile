.PHONY: test integration smoke fmt check ts-test

test: ts-test
	nvim --headless -u NONE -l tests/run.lua spec

# Runs against a throwaway XDG tree so a bug can never touch real user data.
integration:
	@tmp=$$(mktemp -d) && \
	  XDG_DATA_HOME=$$tmp/data XDG_STATE_HOME=$$tmp/state XDG_CACHE_HOME=$$tmp/cache \
	  nvim --headless -u NONE -l tests/run.lua integration; rc=$$?; rm -rf $$tmp; exit $$rc

# The preview app's pure TypeScript (opentui/model.ts). Needs bun; skips without it.
ts-test:
	@if command -v bun >/dev/null 2>&1; then bun test opentui/; else echo "skip  bun is not installed"; fi

smoke:
	@for t in tests/smoke/*.sh; do [ -e "$$t" ] || continue; echo "== $$t"; bash "$$t" || exit 1; done

fmt:
	stylua .

check:
	stylua --check .
