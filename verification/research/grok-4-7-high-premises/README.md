# Attack on Writebook premises

Writebook is read at commit 45422f2. The 83 premises are the table on
the notes branch. N12, N13, N16, and N17 were read first. The runs
below use small Ruby stand-ins of the methods; Rails was not booted.

## N12 stood

`EmbedProvider.match` is a singleton method
(`app/models/embed_provider.rb`). The callers in that tree are
`EmbedProvider.match(...)`. `String#match` is a different method.
`ruby verification/research/grok-4-7-high-premises/n12_n13.rb`

```
String#match -> MatchData
EmbedProvider-like match -> "src"
```

No call was found that sends Ruby's `match` to `EmbedProvider`.

## N13 stood

`readable?` is a private method of `ActiveStorageAuthorization`. The
only call in the tree is `readable?(blob_for_authorization)` in that
file. Ruby's `File.readable?` takes a path. No call of `readable?` on
a blob or a path was found that would enter the controller method.

## N16 stood as a name premise; the row type is still open

N16 says StandardError's `new` is not a way into
`Oauth::Error#initialize`. The Writebook callers found all use
factories such as `Oauth::Error.invalid_grant`, which pass a Symbol.

The row types `code` as `::Symbol`. In Ruby, `raise Oauth::Error, "boom"`
calls `initialize` with a String. `code.to_sym` then stores `:boom`.
That caller was not found in Writebook 45422f2. The missing premise
for the row is: every caller passes a Symbol. N16 alone does not say
that.

`ruby verification/research/grok-4-7-high-premises/n16_initialize.rb`

```
factory code=:invalid_grant class=Symbol
raise initialize arrived code="boom" class=String
```

## N17 stood as a name premise; the row type is false

N17 says Redcarpet's `new` is not a way into
`MarkdownRenderer#initialize`. Writebook also calls
`Redcarpet::Render::HTML.new` in `lib/rails_ext/action_text_markdown.rb`
and `app/models/page.rb`. Those calls construct HTML, not
`MarkdownRenderer`. `MarkdownRenderer.build` calls
`MarkdownRenderer.new`.

The row types `args` as `::Hash[::Symbol, bool]`. The method is
`def initialize(*args)`. `args` is an Array. The Hash is the first
element.

`ruby verification/research/grok-4-7-high-premises/n17_args.rb`

```
args=[{filter_html: false}] class=Array first=Hash
```

T07 says a splat handed on counts as a value. It does not say that
`args` is the Hash.

## Other premises looked at

- L06: `Array(params[key]).map(&:to_i)`. A Hash becomes an Array of
  pairs, and `Array#to_i` raises. The premise says Integer or raises.
  Stood for that case.
- L32: `to_s` of a Hash or an Array is a String. A custom `to_s` can
  return another class. No such object was shown to arrive at
  `normalize_code` or `api_token_name`.
- Q01: `redirect_uris_are_safe` requires an Array of safe URI Strings.
  A row written without that validation was not produced; the database
  was not opened.

## Not tried

- Booting Writebook, Campfire, CodeTriage, or Lobsters.
- Reading every one of the 83 premises against a running app.
