# ``HCLExtensions``

Add features to a configuration language that core HCL does not have.

## Overview

Each feature is independent, and your program chooses which ones it offers:

- Type expressions, such as `list(string)`, with optional attributes and defaults. See ``HCLTypeExpression``.
- `dynamic` blocks, which make blocks from the elements of a collection.
- The functions `try` and `can`, which handle errors in an expression.
- Functions that the configuration itself defines.
- Transforms, which change a body before your program reads it. See ``HCLInvalidBody``.

## Topics

### Type expressions

- ``HCLTypeExpression``

### Dynamic blocks

- ``HCLDynamicBlockVariableScope``

### Body transforms

- ``HCLInvalidBody``
