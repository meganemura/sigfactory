# Where untyped values start

Tools that say, for each untyped value of a Rails app, which declaration it starts at, with the name of a library method where it is one. They are for research and no part of the gem.

The rows name files, lines and code of the application, so keep them private. Only the totals of `split.rb` and `ceiling.rb` may be public.

## Run

In the app's root and bundle, isolated as [the targets](../targets/README.md) require, with `Sigfactory.infer_types = true`:

```
export SIGFACTORY_CHECKER=scarp SIGFACTORY_BOT_RESULTS=1 SIGFACTORY_TUPLE_RESULTS=1 SIGFACTORY_LITERAL_RESULTS=1
export RUBY_THREAD_VM_STACK_SIZE=16777216
bundle exec sigfactory rbs
bundle exec ruby <checkout>/verification/value_origins/dump.rb > rows/<app>/orig.jsonl
```

`dump.rb` prints the totals by state on stderr. They are the ones of `sigfactory stats`: no literals, no class names. `XFLAGS` adds flags of scarp, and `SCARP_EXECUTABLE` names another scarp, so one set of signatures can be read with and without a flag:

```
XFLAGS="--past-nil --untyped-answers=present?:bool,blank?:bool,nil?:bool,is_a?:bool,kind_of?:bool,instance_of?:bool,==:bool,!=:bool,!:bool,equal?:bool,eql?:bool" SCARP_EXECUTABLE=<scarp> bundle exec ruby .../dump.rb > rows/<app>/both.jsonl
```

Then, over any number of apps:

```
ruby split.rb rows/*/orig.jsonl      # origins by kind: the receiver has a type and the signature lacks one, or the receiver itself has none
ruby methods.rb rows/*/both.jsonl    # the library methods that hold the most untyped values (N=75)
ruby ceiling.rb rows/*/both.jsonl    # how much new contracts could give at most
```

## Read the numbers with care

- An untyped value is followed back inside one def. A parameter, an instance variable, or a method of the app is where it stops, though a library method may stand behind that too.
- A number is a ceiling. A signature for `Parameters#[]` could only name many classes.
- The time is spent in `sigfactory rbs`: 7 to 36 minutes for an app. A dump takes under a minute, so keep the written signatures and the results beside the rows.
- The eleven names of `--untyped-answers` above are the most that can hold. In an app, `EveryValue` says which of them do.
