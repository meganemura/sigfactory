# Which type has `Book.find(params[:id])`?

## What is unsure

`find` gives one record for one id, and an Array of records for an Array of ids.

```ruby
def set_book
  @book = Book.find(params[:id])
end
```

A caller of the action can send `?id[]=1`, and `params[:id]` is then an Array, unless the route itself gives `:id`.
So the true type is `Book | Array[Book]`, and with it the checker refuses `@book.title` in an app that is right.

## What the code does now

A key that every route to the read gives is a `String`, unless a text of the app may write another value ([the note on who writes the request](../research/2026-12/24-route-keys-again.md)), and `find` gives one record for it.
Any other `params[:id]` is `untyped`, so the checker cannot tell the overloads of `find` apart (`Registry`, the `:key` kind), and the value stays `untyped`, as does every variable that holds it.

## Size

`find` was given one record for any argument by hand, with types from bodies and interfaces on, at 060a506b3 on 2026-12-23.

| Application | Untyped places | Findings of `sigfactory check` |
|---|---|---|
| Writebook, with `accessable_or_published_books` typed by hand too | 443 to 433 | 39 to 47 |
| Campfire | 1,012 to 1,005 | 2 more |
| CodeTriage | 367 to 367 | none more |

The findings that Writebook gains are nils: `@user` is `User | nil` in an action that a callback guards.

## What would settle it

For a key that comes from the query or the body, a type that says "one record, or a list where the caller sends one" and that the checker does not hold against `@book.title`.
