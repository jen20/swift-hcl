# ``Cty``

Work with the dynamic types and values that HCL uses.

## Overview

A ``CtyValue`` is a value whose type you can find out when the program runs. Its type is a ``CtyType``, such as a number, a list of strings, or an object with certain attributes. Literals make values:

```swift
let service: CtyValue = ["name": "web", "port": 8080]
print(service.type)
```

A value has two properties that most type systems do not have. It can be unknown: the value is not available yet, but its type is, and perhaps some limits. An operation on an unknown value gives an unknown result. It can also have marks, which are labels, such as "sensitive", that follow the value through each operation. See ``CtyValueRange`` and ``CtyMark``.

To go between values and your own types, use ``CtyValueEncoder`` and ``CtyValueDecoder``, which work with `Codable`.

## Topics

### Types and values

- ``CtyType``
- ``CtyValue``
- ``CtyCapsule``

### Unknown values and marks

- ``CtyValueRange``
- ``CtyRefinements``
- ``CtyMark``
- ``CtyValueMarks``
- ``CtyPathValueMarks``

### Convert values

- ``CtyConversion``
- ``CtyValueEncoder``
- ``CtyValueDecoder``

### Find values inside other values

- ``CtyPath``
- ``CtyPathStep``
- ``CtyPathSet``
- ``CtyValueSet``

### Functions

- ``CtyFunction``

### Errors

- ``CtyError``
- ``CtyPathError``
