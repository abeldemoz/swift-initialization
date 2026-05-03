# Initialization Macros

`Initialization` provides macros for generating memberwise initializers with light customization.

## Usage

Import the module, annotate a type with `@Initializable`, and optionally customize property behavior.

```swift
import Initialization

@Initializable(.public)
struct User {
    let id: Int

    @ArgumentLabel("_")
    var displayName: String

    @ArgumentDefault(0)
    var loginCount: Int

    @InitializationIgnored
    var cacheKey: String = ""
}
```

The generated initializer is equivalent to:

```swift
public init(
    id: Int,
    _ displayName: String,
    loginCount: Int = 0
) {
    self.id = id
    self.displayName = displayName
    self.loginCount = loginCount
}
```

## Macro Summary

- `@Initializable`: Synthesizes a memberwise initializer for `struct`, `class`, and `actor`.
- `@Initializable(.accessLevel)`: Overrides synthesized initializer access.
- `@InitializationIgnored`: Skips a property during parameter synthesis.
- `@ArgumentLabel("...")`: Changes the external argument label for a property parameter.
- `@ArgumentDefault(...)`: Sets a default argument expression for a property parameter.

## Notes

The macro intentionally relies on Swift compiler diagnostics for many semantic conflicts
(for example, duplicate initializers or invalid generated signatures).
