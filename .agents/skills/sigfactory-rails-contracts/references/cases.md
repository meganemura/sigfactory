# Field notes

## Find out why it is untyped

Before you write anything, look for a contract that already types the method (`grep -rn "Owner#name" verification/contracts`, and `ruby verification/contracts/list.rb --index`). Often one exists and does not stand in the app:

- A premise does not hold: the app's lock holds a body that the reviewed list does not (`verification/dependencies/method_review.rb diff`), or another class or module answers the name ahead of the owner. `sigfactory untyped` in the app gives the reason with each member.
- The contract types the method, and the value is lost one call later, at a method it does not type.
- The type the code needs is not the one the contract writes, such as a hash argument that the contract leaves untyped on purpose.

Fix the existing contract in those cases. Write a new one only for a method that no contract types.

## Read the library

- Read the method in the gem's source at the version of the lock, and every method its body calls that decides the value: the owner Ruby names (`Owner#name` is the module or class that defines it, not a class that includes it), the overloads, the hooks that run first, and what an app can change.
- Write down the premises: each body the type stands on, each value read at run time, and what an app may do to break it (reopen the owner, prepend a module, define the name on a subclass, set a config value).
- Choose the cases you will type as an allowlist: the call shapes and argument types whose result the bodies settle. Every other shape stays `untyped`. Removing bad shapes one by one does not converge against a soundness review; listing the good ones does.

## Write the folder

Follow the README: one folder under `verification/contracts/gems/<gem>/<contract>/`, with `README.md`, the contract class, its Lean model, its conformance, and tests. Copy [strong_parameters](../../../../verification/contracts/gems/actionpack/strong_parameters/), the folder the README names as the example.

- `stands_on` names each marker line by its method, and each method's body goes on the reviewed list with a claim (`method_review.rb accept ... --note`). Read every body before you accept it: never add one unread.
- `at_run_time` names each value the bodies read while they run. `assumes` says, in one sentence each, what the contract takes for true without a check; `sigfactory assumed` prints those sentences to users.
- A type every app gets goes through `gives` (the shipped form). Then run `ruby verification/contracts/shipped.rb --cache DIR` to write `lib/sigfactory/contracts/`, with `DIR` from `ruby verification/dependencies/cache_shop.rb DIR`.
- `examples` must refuse a wrong use as well as accept the right one.

## Check it at run time

- The conformance runs the gem's own code on each case of the model, in the shop or the target's bundle, and the contract writes only when the gems agree.
- Add the shapes that should stay untyped, and the ways an app can break a premise, as cases in `test/probes/` (a file that sets `SHOP` boots the fixture shop). See [sigfactory-soundness-hunt](../../sigfactory-soundness-hunt/SKILL.md) for the form.
- Run the folder's tests, `bundle exec ruby verification/contracts/contracts_test.rb`, and `bundle exec bin/test`.

## Traps

- `probe.accepts ... as:` passes when the result is `untyped`, so it shows nothing about a type that went missing. Show a type by refusing it as a wrong class (`probe.refuses ..., as: "::Integer"` for a String).
- A type that names a class with a `method_missing` of its own refuses every name the class answers there, such as `Time.current.monday?` once `Time.current` is an `ActiveSupport::TimeWithZone`. Read that `method_missing` before you ship the type. Where the booted app can list the names, declare them untyped with `answers` and an expansion, as [forwarded_time_methods](../../../../verification/contracts/gems/activesupport/forwarded_time_methods/) does.
- `premises.rb --check` can count a new marker as bare although its method is on the list: the entry holds the old spelling with no owner. `method_review.rb baseline LOCK CACHE` adds the named marker to it.
- A contract can stand and free nothing. Check the booted app's ancestors and loaded gems. For example, `bundle exec bin/probe --checker steep,scarp test/probes/expect-owners` loads `rspec/expectations` in the shop. Check that the value and block controls get their respective target types before interpreting the override cases. An untyped control can hide an inactive contract.
- A value that only the booted app can settle, such as a renderer an app adds, is a gate through an expansion with an empty value (`at_run_time ..., guarded:`), not an assumption.
- A member the checked code may answer ahead of after the boot (a mixin inside a def, a definition outside the boot) is marked `closed: true` in `gives`: Workspace withholds it where `ClosedWorld` or `Redefined` finds such a place. Count a definition only where it can be ahead: one on a class whose ancestors, as the facts give them in full, hold none of the member's modules is behind them (`Workspace#aside`). A rule keyed on the owner alone ("skip models") breaks on the first prepend onto a library class.
- An app on an older Rails loses a type for one of three reasons, and each has its own way out. Its body is not on the reviewed list: `method_review.rb diff LOCK CACHE` lists it, for a lock of that version alone with a CHECKSUMS section. Its line has another text: such a method is on no list, so look for the marker in the older file and name the older line beside the newer one, `[newer, older]`. It takes other parameters: only a missing optional keyword is taken care of. To see the whole of it, set the Rails of a copy of `test/fixture/shop` to that version, run `sigfactory rbs` there, and compare its `sig/sigfactory/` with the fixture's. Then run the conformances of the gems on that copy: they found a public method of the older tag builder that no reading had.
- A contract that stands on a library's git checkout (the 8.2.0.alpha bundle of application C) needs its bodies accepted from that checkout: `method_review.rb accept` with `--stops FILE` and the checkout's digest. A body that changed there fails the Targets run on main with "ran with a body that is not on the list"; fix it on its own branch, since main is broken.
- A member made for each value the booted app holds, on a class the app or a library makes (`%{controller}#params`, `%{model}::ActiveRecord_Relation#first`), is written with `answered_by:` naming the module whose def answers, and Signatures writes it only on owners it accepts (`Writer#contracted`: a model's made class, the configured application, a controller with route parameters). A new fill needs its form in `Reflect::EXPANSION_FORMS` and `EXPANSION_FILLS`, in `Facts::EXPANSION_KEYS`, and a stand-in in `Shipped::STAND_INS`; a class its type names needs `Writer#known?` to say so, or the member stays untyped with "no signature the app reads declares".
- A pipeline-only contract that a booted app can settle ships by moving its rule into `lib/` (pure, Prism only, so Reflect can load it inside the app) and leaving a constant in the contract folder that names it, so the pipeline and the gem run one rule. Its stands_on markers then name their methods, and each method's lock entry needs the named markers too, or `premises.rb --check` counts them as bare.
- Name a contract by what it types. A name that is a Ruby constant such as `numeric` or `time` is refused, since inside `module Contracts` it hides Ruby's class.
- Fixtures and probes use the invented shop. Write no real app's names, code, or schema in a contract, its README, its tests, or the issue.
- An untyped slot whose reason names a typed method may be lost elsewhere. A model's `where` gives the union of its relation and its association relation, so a method typed on the relation alone stays untyped on the union: type it on `ActiveRecord_AssociationRelation` too when the same defs answer. A generic method whose type parameter only its block binds, such as `transaction`, is untyped where its call ends a def, because the checker solves the parameter from the skeleton's `-> untyped` result: that is an inference rule, not a contract. Probe both forms (`def m = call { 1 }` and `v = call { 1 }; v`) before you write anything.
- A value the library hands to a method of the argument, as Rack calls `status.to_i`, lets an object of the app choose the result. Type it with two overloads: the first takes only the argument classes whose method core Ruby settles, and no Hash that may carry the option, and a second `(*untyped, **untyped) -> untyped` takes the rest. Probe an object of the app, the option inside a Hash, and `**options` of a `Hash[Symbol, untyped]`, which Steep fits to any keyword.
- `bin/regen-fixture` writes the shop's signatures only on the Ruby that wrote the committed ones (`SIGNATURES_RUBY` in `test/shop_facts.rb`). The tests that read the shop with a collection skip until it is installed. Install the collection first (`BUNDLE_GEMFILE=../../../Gemfile bundle exec rbs collection install --frozen` in `test/fixture/collection`), or CI's collection job fails on counts that the local run skipped. Run `SIGFACTORY_COLLECTION=required bundle exec bin/test test/shop_test.rb test/cli_test.rb test/shop_collection_test.rb test/cli_collection_test.rb` after a new `gives`.
- A contract can stand on what a library hands back rather than what it returns, as the mailer action parameters stand on `deliver_later` handing the arguments through Active Job. Write the allowlist of classes that come back as themselves (a String of another class comes back as a String, so a type that names it is not carried), and read what an app can register at run time (the delivery job, Global ID locators, Active Job serializers) as a boot fact, not an assumption. `bin/probe --ref HEAD` runs the last commit, not the working tree: run without `--ref` for uncommitted work.
- A rule on what a job or a mail gets depends on what gems put in front of Active Job's own methods: an error tracker prepends `deserialize`, `serialize`, and `perform_now` on every job. Ask the booted app for the whole `super_method` chain and read each def in front (`Reflect#displacing`, `HandsOn`); measure on an app that has such a gem, since the shop has none and its tests pass while the app gains nothing.
- One way to reach a job hides the others in a `SHOP` probe: a string `"arguments"`, or a call on a receiver of no known type, leaves every job of the file untyped, and a row that is untyped for another way's reason proves nothing. Run each new way in a file of its own first and read the reason it gives, then put together the ones that reach their own class alone, with a control that keeps its type.
- A gate that lists the classes allowed to override a method is empty in most apps until it knows the gems': `Rack::Headers`, `Hashie::Mash`, and `Sinatra::IndifferentHash` each have a `reject`, and `GlobalID::Verifier` an `encode`. Ask each target which singleton classes answer the name (`ObjectSpace.each_object(Hash.singleton_class)`) before you write the gate, read those bodies, and name them in `by:`. A gem the shop's lock lacks goes in with `part: :gem_name, loaded: false, where_loaded: true`. Accept its body with a small `Gemfile.lock` of your own that names the gem and its line under `CHECKSUMS`.
- Overloads that return different types cost something elsewhere: a def that calls the method with an untyped argument loses its result, whatever the call's value is used for. Compare the target's results before and after, both ways.

## Interpreting the comparison

- Compare the two `results.json` files with `bin/typediff BEFORE AFTER` to see which members gained a type, and check that none lost one or changed to a wider type.
- A gain much smaller than the cause's count has a reason, usually the next call in the chain. Keep the next blocking cause in private notes.

## When a Rails inline signature differs

- Pin the annotated commit and the application's locked revision. A matching method name can hide a different call shape.
  Run `ruby verification/signatures/rails_inline.rb --local-calls --local-constants REPO ANNOTATED LOCKED`. Read both definitions, defaults and helpers, then check the actual owner and `super_method` in the bundle.
  `Parameters#merge` takes one hash on Rails 8.1.4.1. A later definition takes several and forwards a block. Even when `Request#fullpath` matches, a mixin can change where `super` goes.
- Compare inputs, block arguments and results separately. An intended input domain can omit calls that Ruby accepts.
  Try one example within both domains and one at each boundary. Keep accepted arguments and blocks when only the result is established.
  `"paper".pluralize(1.0) {}` returns a copy without yielding. Dropping the existing optional block would reject working code.
- For a claimed result, follow every return through conversions and writers. An example outside the declared inputs cannot disprove that signature.
  Run a minimal example and a control on each affected revision. Give both checkers the proposed declaration and include a typo to confirm they checked the expression.
  `["a"].including(Article.all)` adds records through `to_ary`. Wrapping the relation in an array adds the relation. These calls need different element types.
- If both signatures hold, keep the conditions that justify the narrower one. If either fails, save the witness and leave the shipped type alone pending review.
  Check the counterexample against regenerated Shop signatures, including a visible replacement. Separate version differences from application assumptions.
  `Time.current` can return a plain Time without a zone. A booted default zone supports a narrower result only while the zone and its dispatch remain valid.

## When the annotated body matches

- Check the helpers of the actual receiver. A subclass can keep the public method and change a private method it calls.
  For example, define `BufferText < ActiveSupport::SafeBuffer` with `private def string_into_safe_buffer(*) = 42`.
  Try `BufferText.new("Orders::Item").demodulize`. The Inflector calls `to_s`, which keeps the buffer, then takes a slice.
  The owner of `[]` stays the same, but the result is now 42.
  Compare with a plain String subclass. Check the inherited signature as well as the type inferred for the caller.
- Check constant assignments even when every local call matches. The same lookup in `Request#request_method_symbol` can
  see different supported verbs. Try `QUERY` on both versions. The inventory compares syntax in one file and cannot tell
  what other code writes to a constant at runtime.
- Count unique declarations on the revision the app uses. In `rails_inline_calls.rb`, a site can require both a helper review
  and a constant review. Count it once. Keep an absent report separate from an empty list.
  A change to one generated signature can show whether the checker propagates a result. Run the contract against fresh facts
  separately to see whether its premises hold. A change to a library return need not change any inferred application signature.
