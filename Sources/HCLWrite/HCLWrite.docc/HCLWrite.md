# ``HCLWrite``

Create, edit and format files in the native syntax of HCL.

## Overview

An `HCLWrite.File` holds the syntax tree of a file. An edit of the tree keeps the comments and the layout of everything else in the file:

```swift
let file = try HCLWrite.parseConfiguration(source, filename: "service.hcl").requireValue()
try file.body.setAttribute("replicas", value: 3)
print(file)
```

To write a value of your own type, conform the type to `HCLCodable` and use an ``HCLEncoder``.

The nodes of a tree are classes that you can change. Use a tree from one task at a time. Tokens are values, and can go to other tasks.

## Topics

### Edit files

- ``HCLWrite/HCLWrite``

### Encode Swift types

- ``HCLEncoder``
