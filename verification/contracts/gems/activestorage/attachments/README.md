# Attachments

`has_one_attached` and `has_many_attached` on a model: the reader each
macro makes, and `attached?` on the proxy it returns.

## What it writes

- `ActiveStorage::Attached::One` and `::Many`, with `attached?` as
  `() -> bool` and every other name the conformance saw the proxy
  answer, including those it answers through `method_missing`, untyped.
- For each model whose class body calls a macro with a literal name,
  and that does not define that reader itself, the reader as
  `() -> ::ActiveStorage::Attached::One` or `::Many`. A reader the
  model surface already declared untyped is rewritten.

It leaves out a name that is no literal, a reader the class body
defines, and a model the signatures do not declare. The writer, the
attachment associations, and `with_attached_*` stay untyped.

## What it stands on

- The marker lines of `stands_on` in the locked Active Storage: each
  macro defines a reader that keeps `Attached::One.new` or
  `Attached::Many.new` on the record; `One#attached?` is
  `attachment.present?`; `Many#attached?` is `attachments.any?`.
- `attachments_conformance.rb` builds a made-up Rails application
  around the locked gems, with variant processing disabled, calls the
  two macros on a model of its own, and reads the proxies before and
  after attach.

## Why it is right

`Attachments.lean` says the reader of each macro is that macro's
proxy and is never missing, and that `attached?` is presence for one
and any for many. `certify` hands Lean what the conformance saw
(`agrees`), each written `attached?` (`attachedWritten`), and each
written reader (`readerWritten`).
`attachments_certificate_test.rb` shows that Lean refuses a nil
reader, a filled attach that stayed empty, a written reader that still
admits nil, and a reader written with the other macro's proxy.

## What it assumes

- No application file defines the reader again on a model that calls
  the macro.
- `ActiveStorage::Attached::Model` is among the model's ancestors.
- The generated reader keeps the proxy in `@active_storage_attached`.
- The Active Storage tables hold the columns of Active Storage's own
  migration. The conformance reads the methods the proxies forward from
  such tables, so a column an app adds there is not declared.

## Reproducing the fixture

The archive check boots a small Rails application with railties and
activestorage. Resolve their complete dependencies from the target lock.
The Rails metagem would also pull in components the check never loads.

The in-memory test needs SQLite even for a PostgreSQL application.
When the target locks sqlite3, verify its archive and dependency closure
and activate the locked version. Otherwise the verification environment
must supply the adapter. A missing required dependency or a checksum
mismatch still stops the check. This exercise provides no evidence about
the target database adapter.

## What the gem ships

The gem ships the reader of `has_one_attached` alone, as
`() -> ::ActiveStorage::Attached::One`. The booted app names each such
reader (the `attachment_readers` expansion) where the model and every
model below it answer the name with the method that the macro defined
in the model's own module of generated methods. A name that a store
gives too is left out.

The type goes where a text of the app names `@active_storage_attached`,
may define the reader after the boot, or may give it another one then
with a macro such as `has_many`, `composed_of`, or `has_rich_text`. It
also goes where a text spells the name of an attachment macro in a
string or a symbol, or calls one anywhere but as a statement that the
boot ran: in the body of a class, or in the `included` block of a
concern that no code mixes in later, directly or through another module.
The premise that no file of the application defines the reader again
covers what these guards do not see, such as a macro that takes a
computed name on a value whose class the text does not show.
The proxy hands every
other name to its attachment, so `sigfactory check` reports no unknown
method on it.
