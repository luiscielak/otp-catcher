.PHONY: test extract

test:
	swift test

extract:
	swift run otp-extract "$(MSG)"
