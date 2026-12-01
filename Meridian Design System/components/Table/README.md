Tables list objects in 28px rows so analysts can scan, compare and select many at once.

## Use when
- Comparing many objects on the same properties.

## Don't use when
- Showing one object's details. Use `mer-props` in an inspector.
- There are fewer than three rows and two columns. Use a list.

## Layout rules
- Wrap the table in a `mer-panel`.
- The first column is the object name as a `mer-link`. Order the rest by what people decide on first: status before metadata.
- Numbers right-align (`num`) in mono (`mono`) with units, so digits line up.
- Use `—` for missing values, never blank cells.
- Headers use `<th scope="col">`.

## States
| State | How | Rule |
| --- | --- | --- |
| Hover | `tr:hover` | `surface-raised`. |
| Selected | `aria-selected="true"` | `selection-bg`. Persists until cleared. |
| Empty | `mer-empty` | Say what's missing and give the next step as a button. |
| Loading | rows of `surface-raised` bars | Keep headers visible so the layout doesn't jump. |
