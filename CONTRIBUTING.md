# Contributing

## Build and test

You need Swift 6.2 or later. Build the package and run the tests:

```sh
swift build
swift test
```

CI builds with warnings as errors. To do the same, add `-Xswiftc -warnings-as-errors` to both commands.

## Hooks

The repository uses [prek](https://github.com/j178/prek) for the hooks that run before each commit. They format and lint Swift files with `swift format`, and check scripts and data files. Install [shellcheck](https://www.shellcheck.net) and prek. Then install the hooks:

```sh
prek install
```

To run the hooks on all files, use `prek run --all-files`. CI does the same.

## Rules for the code

- The behavior follows the Go implementations of HCL and cty. The same input gives the same value, or an error at the same source range. The text of an error does not have to match.
- If the behavior has to differ, describe the difference in the README, in "Differences from the Go libraries".
- The API follows the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).
- Do not use `@unchecked Sendable` or `nonisolated(unsafe)`. A hook rejects them.
- Prefer value types over reference types, unless the type needs identity or shared state. In that case, write the reason in a comment.
- A function that follows the nesting of its input must not recurse, because deep input then overflows the stack. Use `Trampoline` and `Deferred`, which keep the pending work on the heap. Use `ReleaseSlot` for a type that can nest deeply, so that its release does not recurse either.
- Every public declaration has a documentation comment. It states the behavior, not the history of the code.

## Tests

Add a test for each change of behavior. The tests in `Tests/Vendor` come from the Go repository. Do not edit them. To update them, change the commit in the scripts, and run both:

```sh
Scripts/vendor-specsuite.sh
Scripts/vendor-hclsimple-testdata.sh
```

Then change the commit in `NOTICE` and in the documentation overview of `SwiftHCL`.

The fuzz tests are short in a normal run. `Tests/FuzzTests/Mutator.swift` tells you how to run a longer search.

The test of the README examples compares the Swift code in the README with its own code. If you change an example, change `Tests/HCLMacrosTests/ReadmeExamplesTests.swift` too.

## Commits

Write the subject as an instruction, such as "Add a profile". Use the body to explain why the change is necessary. End with a `Type` trailer that names the kind of change: `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `build`, `ci`, `style` or `chore`. If callers must change their code, add a `BREAKING-CHANGE` trailer that tells them how.

## Security

Do not report a vulnerability in a public issue. See [SECURITY.md](SECURITY.md).
