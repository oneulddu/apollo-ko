.PHONY: build test
build:
	scripts/build.sh

test:
	python3 tests/test_dictionary.py
	scripts/build.sh test
