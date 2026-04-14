MSG ?= update

.PHONY: build release run push

build:
	swift build

release:
	swift build -c release

run:
	swift run MacCacheCleaner

push:
	git add -A
	git diff --cached --quiet || git commit -m "$(MSG)"
	git push origin main
