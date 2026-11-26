# Security

## Report a vulnerability

Please do not open a public issue for a security vulnerability.

Instead, report it through GitHub private vulnerability reporting: [open a private report](https://github.com/jen20/swift-hcl/security/advisories/new). Give the version or commit, the input that causes the problem, and what happens.

## Untrusted Input

Large input can result in a lot of memory being allocated. Guard against this earlier in the pipeline than this library if accepting untrusted user input.

The regular expression functions of `CtyStdlib` use Swift `Regex`, which searches with backtracking. Some patterns take a time that grows exponentially with the length of the string. If parsing untrusted input, do not offer `regex`, `regexAll` and `regexReplace`, or make them use a different `CtyRegexEngine` that works in linear time (such as RE2).
