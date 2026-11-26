# ``CtyStdlib``

Give expressions the functions of the cty standard library.

## Overview

The functions are static members of `CtyFunction`. An expression can call only the functions that you put in its context, under the names that you choose:

```swift
let context = HCLEvaluationContext(functions: ["upper": .upper, "join": .join])
```

You can also call a function from Swift:

```swift
let name = try CtyFunction.upper("web")
```

The functions for regular expressions use ``CtySwiftRegexEngine``. Its syntax is close to the one of Go, but not the same, and some patterns take a very long time. To use another engine, conform a type to ``CtyRegexEngine``.

## Topics

### Regular expressions

- ``CtyRegexEngine``
- ``CtyCompiledRegex``
- ``CtyRegexMatch``
- ``CtyRegexError``
- ``CtySwiftRegexEngine``
