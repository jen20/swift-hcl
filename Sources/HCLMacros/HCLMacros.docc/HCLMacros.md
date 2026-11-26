# ``HCLMacros``

Let the compiler write the code that decodes and encodes your types.

## Overview

Add ``HCLDecodable()`` to a structure, and a field macro to each stored property:

```swift
@HCLDecodable
struct Service {
  @HCLLabel let name: String
  @HCLAttribute let image: String
  @HCLAttribute(default: 1) let replicas: Int
}
```

For a type that also encodes, use ``HCLCodable()`` in place of ``HCLDecodable()``.
