# umpire-blood

Blood-native Umpire semantics: a live runtime evaluator for Umpire availability
schemas. Rules stay data, so a binary can load a schema it has never seen without
a rebuild.

It mirrors the `umpire-go` and TypeScript `@umpire/core` + `@umpire/json`
semantics, matching the
[`umpire-spec`](https://github.com/umpire-tools/umpire-spec) conformance suite
(version `v1.2.0`).

## Status

Conforming: the full pinned `umpire-spec` conformance suite passes — all 13
availability fixtures (45 cases), the schema round-trip of each fixture, and all
39 validate/evaluate failure cases.

## Quick Start

### From a JSON schema (the live path)

```blood
// Needs `std.sys.Random` (`provide { std.sys.Host }` in an app, `std.sys.Random.Fixed` in tests); `std.SecureMap.new` fails `std.sys.IoError`.
let checkoutSchema = "{\"version\":1,\"fields\":{\"email\":{\"isEmpty\":\"string\"},\"plan\":{\"default\":\"basic\",\"isEmpty\":\"string\"},\"company\":{\"isEmpty\":\"string\"}},\"rules\":[{\"type\":\"requires\",\"field\":\"company\",\"dependency\":\"plan\"},{\"type\":\"check\",\"field\":\"email\",\"op\":\"email\"}],\"validators\":{\"email\":{\"op\":\"email\",\"error\":\"Enter a valid email address\"}}}"

let schema = parse_schema(checkoutSchema)?
let engine = Engine.from_schema(schema)?
let values = std.SecureMap.new<str, std.json.Value>()?
values.insert("email", .Str { value: "nope" })
values.insert("plan", .Str { value: "business" })
let availability = engine.check(values, std.SecureMap.new()?, .None)?
```

`availability` holds a `FieldAvailability` per field with the contract's
`enabled`, `satisfied`, `fair`, `required`, `reason`, `reasons`, and conditional
`valid`/`error` members. Use `FieldAvailability.to_value` to emit the exact JSON
shape. `std.SecureMap.new()` fails `std.sys.IoError`, so the enclosing function
lists it in its `fails` row or catches it.

### From programmatic rules

```blood
let engine = Engine.new(
    [
        FieldEntry { name: "email", def: FieldDef.new() },
        FieldEntry { name: "company", def: FieldDef.new() },
    ],
    [
        requires_dependency("company", "email", ""),
        enabled_when(
            "company",
            Expr.Eq { field: "plan", value: .Str { value: "business" } },
            "Business accounts only",
        ),
    ],
    std.SecureMap.new()?,
)?
```

`Engine.new` also needs `std.sys.Random` (see above), and the `std.SecureMap.new()` argument fails `std.sys.IoError`.

## API Overview

| Symbol | Purpose |
|--------|---------|
| `parse_schema` / `schema_from_value` / `validate_schema` | Validate + hydrate a JSON schema (strict, closed-member) |
| `Schema.to_value` | Serialize a hydrated schema back to JSON, carrying `excluded` metadata |
| `Engine.new` / `Engine.from_schema` | Build an engine |
| `Engine.check(values, conditions, prev)` | Evaluate all rules → per-field availability |
| `Engine.play(before, after, values)` | Foul recommendations for a before → after transition |
| `Engine.init(overrides)` | Starting values from field defaults |
| `enabled_when` / `fair_when` / `requires_dependency` / `requires_predicate` / `disables_field` / `disables_when` / `one_of` / `any_of` / `either_of` / `check_rule` | Rule constructors |
| `email` / `url` / `matches` / `min_length` / `max_length` / `min` / `max` / `range` / `integer` | Portable check constructors |

Semantic notes:

- Schema and runtime maps are `std.SecureMap` (SipHash-keyed) so untrusted
  field, condition, and validator keys cannot drive hash-flooding. Building a
  schema or engine, and seeding a new `SecureMap`, need `std.sys.Random`
  (`provide { std.sys.Host }` in an app, `std.sys.Random.Fixed` in tests).
  Insertion order is preserved, but `SecureMap.remove` moves the last key into
  the gap; avoid removing from a hydrated `Schema` map when declaration order
  matters.
- `prev` assists `oneOf` branch resolution (newly-satisfied branch wins over the
  ambiguous first-satisfied fallback), matching the TS core.
- Satisfaction is computed from the values you pass — defaults are **not**
  seeded into `Check`.
- Expression predicates fail on missing runtime conditions; `Engine.check`
  surfaces those as errors.
- Schema validation is closed-member: unexpected keys fail at parse time with
  the same messages as `@umpire/json`.
- Runtime values are JSON-decoded `std.json.Value`s: a `List` counts as an
  array and a `Number` as a number. A missing field is absent, not an inserted
  `null`: `eq(null)` and `in([null])` are false for an absent field, while
  `neq(null)` and `notIn([null])` are true (V1-07).
- String length checks (`minLength`, `maxLength`) measure UTF-8 byte length,
  matching Go's `len` semantics; `"é"` is 2 bytes and `"😀"` is 4 bytes.
- Blood has no closures in struct fields, so rules and checks are algebraic ASTs
  (`Expr`, `Rule`, `CheckOp`) evaluated by pattern matching.

## Conformance

```bash
make test        # syncs pinned spec fixtures, then blood test
```

Fixtures sync from the pinned `umpire-spec` tag (SHA-verified in the
`Makefile`). Point `UMPIRE_SPEC_CONFORMANCE_DIR` at a local checkout for spec
development.

## Project Layout

| File | Purpose |
|------|---------|
| `error.blood` | The public `Error` type |
| `values.blood` | JSON equality, numeric parsing/formatting, emptiness strategies |
| `field.blood` | Field definitions, status, and foul recommendation types |
| `checkops.blood` | Named portable check validators (`regex` + `std.url`) |
| `expr.blood` | Expression DSL AST, evaluator, and serializer |
| `rule.blood` | Rule AST, constructors, and `oneOf`/`anyOf`/`eitherOf` evaluation |
| `graph.blood` | Dependency graph, cycle detection, topological sort |
| `schema.blood` | Schema types and JSON round-trip |
| `schema_validate.blood` | Strict closed-member validation and hydration |
| `evaluator.blood` | Two-phase (gate/fair) topological evaluation |
| `umpire.blood` | Engine: `new`, `from_schema`, `check`, `play`, `init` |
| `conformance_tests.blood` | Spec conformance harness (positive + failure fixtures) |
| `umpire_tests.blood` | Unit tests for programmatic rules, `Play`, `Init`, round-trip |
