# Infinite times on Postgres

Postgres holds `infinity` in a timestamp or a date, and Active Record gives a Float for it. A rule on paper would give such a column its usual type where no text shows a way in for an infinite value. `ways.rb` runs ways that the rule's six questions do not see (Ruby 3.4.10, Active Record 8.1.4.1, pg 1.6.2, PostgreSQL 16).

```bash
DATABASE_URL=postgres://... ruby ways.rb
```

## Ways in, each gives Infinity

| Way | What closes it |
|---|---|
| `t.datetime "expires_at", default: ::Float::INFINITY`, as the schema dumper writes it | ask the booted app for the column's default |
| `def sent_at=(value); super(value \|\| Float::INFINITY); end` | a def of the writer opens the column |
| `touch(time: v)`, `touch_all(time: v)` | `time:` is a write of `updated_at` and of the names beside it |
| `update!("#{step}_at": v)` | a hash with a computed key shows no keys |
| `public_send(name, v)` where the whole name is a value | a computed name with or without `=` |
| `UPDATE posts SET closed_at = expires_at`, or from a text column, or `to_timestamp('inf'::float8)` | SQL that is written out and names the column opens it, but for `now()` and a closed column |
| `where(held).create!`, `create_with(held)`, `from_json` | they belong to the calls that take a hash |
| `sent_at: plan.created_at` where `plan` is no record | a read counts as a column only where the receiver's type is a model |
| `Post.new(params)` where `params` is a plain hash (an API library, a method's own parameter) | the type of the value, not its name |
| `permit_all_parameters = true` | opens every column |
| `permit(post: {})` | keys that no text names |
| `delegate :sent_at=, to: :post, prefix: true` | the symbol `:sent_at=` opens, too |
| `1e999` | a number written out is no value of the list |
| `.inf` in a YAML file | the word has a second spelling |

`alias_attribute` is seen: its call is no reader.

## Holds

No sum gives infinity: a Time, a TimeWithZone, a Date, `since`, `ago`, `advance`, `change`, and `Time.at` raise FloatDomainError. In memory only the texts `infinity` and `-infinity` give a Float; `Infinity`, a space before it, or a plus give nil. Raw parameters of a controller raise.
