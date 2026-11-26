# ``CtyMessagePack``

Encode cty values as MessagePack, and decode them again.

## Overview

MessagePack is a compact binary format. Unlike JSON, the encoding of cty in this format can hold unknown values. Programs that use the Go version of cty can read it:

```swift
let value: CtyValue = ["name": "web"]
let bytes = try value.messagePackEncoded()
let copy = try CtyValue(messagePack: bytes, as: value.type)
```

A value with marks does not encode. Remove the marks first.
