Tags label object types and states in 20px chips. Status dots mark live state next to a word.

## Use when
- Showing an object's type (neutral `mer-tag`) or its state (intent tags).
- Showing live state in a list with `mer-dot` plus a word.

## Don't use when
- The tag would be clickable. Use a small button or a filter control instead.
- The text is longer than two or three words. Use a callout or helper text.
- Don't use `accent` or brand colors for state. Success is teal, warning is amber, danger is red, always.

## States
Tags are static. Intent comes from the `-bg` and `-text` pair, which passes 4.5:1 in both themes.

## Accessibility
Color is never the only signal. The word inside the tag carries the meaning. A dot always sits next to text.
