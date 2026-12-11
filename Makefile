# Canonical Vlang Science Makefile (delegates to bin/test and repository gates)
# Note: Run local V compiler commands from parent ~/.vmodules/ under flock + systemd-run on constrained Linux hosts.

REPO_NAME := $(notdir $(CURDIR))
VMOD_PARENT := $(abspath $(CURDIR)/..)

.PHONY: help test test-prod examples audit-docs danger-test fmt-verify check-md check

help:
	@echo "Targets: test, test-prod, examples, audit-docs, danger-test, fmt-verify, check-md, check"

test:
	./bin/test

test-prod:
	./bin/test --prod

examples:
	./bin/test --examples-only

audit-docs:
	python3 tools/audit_public_docs.py --summary

danger-test:
	node --test .github/danger/dangerfile.test.mjs

fmt-verify:
	cd $(VMOD_PARENT) && v -no-parallel -cc gcc fmt -verify ./$(REPO_NAME)

check-md:
	cd $(VMOD_PARENT) && v -no-parallel -cc gcc check-md -hide-warnings $$(git -C $(CURDIR) ls-files '*.md' | sed 's|^|./$(REPO_NAME)/|')

check: audit-docs danger-test fmt-verify check-md test
