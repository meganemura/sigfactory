# What type has a rest that no call fills?

## What is unsure

```ruby
def render_page(name, **options)
  render(name, **options)
end
```

Where every call of `render_page` is seen and none passes an option, the hash is empty on every run.
Any type of its values then holds, `bot` too: `**bot options` refuses every keyword, and no call that is there breaks it.
The goals ask for the narrowest type that is true. They also ask that a type says something of the code, and `bot` here says only that nobody has used the rest yet.

## What the code does now

The rest stays `untyped`, and results.json gives the reason "no call that sigfactory reads passes a value to it" (`Parameters`).
The body then reads values of an unknown type, which is what it would get from the first call that passes one.

## Size

None on the four target applications, with inference, interfaces, and handed-on types on (December 23, 2026). The question stands for the method that comes next.

## What would settle it

- A decision on whether a type that only the absence of callers makes true counts as one. An optional parameter that no call passes is the same case, and it has the type of its default.
- Or a rule that says the rest can go, which is a finding on the code and no type.
