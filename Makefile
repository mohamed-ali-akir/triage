# One command to check the whole repository before a commit: make check
# It returns 0 only if everything passes. The iOS application itself (Xcode, simulator) is only
# checked by the CI on macOS: see ios/README.md.

SWIFT_PACKAGE := ios/TriageKit
SWIFT_FORMAT_PATHS := Sources Tests ../TriageApp ../TriageAppTests ../TriageAppUITests

.PHONY: check check-php check-ios

check: check-php check-ios

# Laravel: style, static analysis, tests.
check-php:
	vendor/bin/pint --test
	vendor/bin/phpstan analyse --no-progress --memory-limit=1G
	php artisan test --compact

# Core of the iOS application: build with the dependency rule enforced, tests, style.
# Without a Swift toolchain on this machine, the CI job "iOS — cœur (Linux)" does the same checks.
check-ios:
	@python3 ios/scripts/check-strings.py
	@python3 ios/scripts/check-logs.py
	@if command -v swift >/dev/null 2>&1; then \
		cd $(SWIFT_PACKAGE) \
		&& swift build --build-tests --explicit-target-dependency-import-check error \
		&& swift ../scripts/check-architecture.swift \
		&& swift test --skip-build \
		&& swift format lint --strict --recursive $(SWIFT_FORMAT_PATHS); \
	else \
		echo "check-ios : Swift absent ici. Le cœur iOS est vérifié par la CI : ios/scripts/ci-status.sh --wait"; \
	fi
