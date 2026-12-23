# Who answers a model's own methods

Rails makes a reader and a writer for each column, association, and enum of a model.
A concern, a prepended module, a parent class, or a library may answer the same name first, and then Rails' type says nothing of the value.
A model may also take part in what a caller hands to `new`, `create`, and `update`, so a value that Rails refuses there may run.

Two scripts ask a booted copy of the shop, with Ruby as the judge.
Run each with plain `ruby`, not under `bundle exec`.

- `every_name.rb` answers every typed method of one model in another place: a concern that is included or prepended, the class above, and the same for the model's class. It prints each name whose type stays. `SIGFACTORY=<checkout> ruby every_name.rb APP MODEL [WAY]`; `PART=1/8` splits the names.
- `taken_calls.rb` hands attributes to 24 models, each with one other method on the way, in 47 forms of a call. Ruby runs each call, and `sigfactory check` reads it. A call that runs and is refused is a false finding. Calls that a plain model refuses too are left out. `SIGFACTORY=<checkout> ruby taken_calls.rb APP [PATTERN]`; the pattern always has to name `Plain`, which the comparison needs.

## The conditions

1. Rails' type of a generated method stands only where the booted class answers the name with Rails' own method.
2. A keyword of `new`, `create`, `update`, and `assign_attributes` has Rails' type only where its writer is Rails' own, and where each method between the caller and the writer is Rails' own or hands its arguments on before it does anything.
3. A refusal of a name the model does not have stands only where nothing answers unknown writers. Rails 8.1 asks `attribute_writer_missing`, and Ruby asks `method_missing`.
4. A test that opens the model counts for the refusals too, as it already does for the types.

## What a run of the version with conditions 1 and 2 gave

- `every_name.rb` on `Order`, `Customer`, and `LineItem`: no type stays but that of `class`, which every one of these answers also gives.
- `taken_calls.rb`, for the 11 models run on both versions: 32 false findings fewer than the version before it, and none that the version before it had not.
- 71 false findings are left, and the version before it had each: 21 where the model answers unknown writers, 33 where a test opens the model, 16 where the model has a `public_send` of its own, 1 with `alias_attribute` and a number for a text column.
