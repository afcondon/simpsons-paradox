# Simpson's Paradox, recreated. See REPORT.md.
#
#   make build       compile (the compiler is the check)
#   make page        compile and bundle public/bundle.js
#   make check-page  bundle, then drive headless Chrome over the mirrored
#                    original and the recreation: screenshots/ and a verdict
#   make serve       serve the recreation on 4203 and the original on 4201
#   make stop        stop what `make serve` started

RECREATION_PORT = 4203
ORIGINAL_PORT = 4201

.PHONY: build page check-page serve stop

build:
	spago build

page:
	spago bundle

check-page: page
	node check.mjs

serve: page
	@python3 -m http.server $(RECREATION_PORT) --bind 127.0.0.1 --directory public >/dev/null 2>&1 & echo $$! > .serve-recreation.pid
	@python3 -m http.server $(ORIGINAL_PORT) --bind 127.0.0.1 --directory reference/original >/dev/null 2>&1 & echo $$! > .serve-original.pid
	@echo "recreation  http://127.0.0.1:$(RECREATION_PORT)/"
	@echo "original    http://127.0.0.1:$(ORIGINAL_PORT)/"
	@echo "(make stop to end both)"

stop:
	@for f in .serve-recreation.pid .serve-original.pid; do \
		if [ -f $$f ]; then kill `cat $$f` 2>/dev/null; rm -f $$f; fi; \
	done
