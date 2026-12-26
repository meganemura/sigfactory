---
name: sigfactory-rails-contracts
description: Add or fix a contract that types a method of Rails or another gem in sigfactory, from reading the gem's source to the slots it frees. Use when a value stays untyped because a library method has no type, when you take an issue of the `contract` queue, or when a shipped contract does not stand in an app.
---

# Write a contract for a library method

Work from the sigfactory root. Read [the repository instructions](../../../AGENTS.md), then [the contracts README](../../../verification/contracts/README.md), which holds the form of a contract folder, every word of its head, the shipped form (`gives`), and the conformance. This skill is the order of work around that form, and what earlier contracts taught. The Lean side is in [sigfactory-lean-verification](../sigfactory-lean-verification/SKILL.md).

## 1. Choose the work

- The open issues with the label `queue: contract` are the list, the largest gain first. Each names the library method, the slots it holds untyped in the measured apps, and the contracts near it.
- The queue of this skill is `contract`. Take an item so no other agent takes it, and end the hold when you finish or stop:

  ~~~sh
  ruby bin/queue contract next --claim --as NAME   # take and hold the oldest free issue; exits 3 when none is free
  ruby bin/queue contract done NUMBER --as NAME --pr N --note "+S slots"   # at the end; held until PR N merges, whose "Closes #NUMBER" closes the issue
  ~~~

  If it exits 4, the token may not write the claim comment: stop and tell your user what it printed, and never work on an item without a claim that succeeded. The head of `bin/queue` gives the rest: how long a hold lasts, and how to give an item back (`release`) when you stop before the end. A hold runs out, so claim again (`claim NUMBER --as NAME`) while you still work on it.
- When the queue is empty, refill it from the cause tables: `ruby bin/queue contract fill SLOTS.json...` prints one issue per top `library method with no type` row, and `--open` opens them (`--only` picks the rows; some name an app's own method). Its head has the options.
- With no issue, start from the cause table of a Targets run (`kpi.slots.causes` in the `numbers-*` artifact, written by `verification/targets/slots.rb`): a row `library method with no type: NAME` counts the slots that lose their type at a call of NAME and that no app method answers. Read the reasons in the `untyped.jsonl` of the `signatures-*` artifact to see the expressions, and so the receiver and the library that owns the method. A row can name an app's own method on an untyped receiver; that is no contract's work.

## 2. Find out why it is untyped

Before you write anything, look for a contract that already types the method (`grep -rn "Owner#name" verification/contracts`, and `ruby verification/contracts/list.rb --index`). Often one exists and does not stand in the app:

- A premise does not hold: the app's lock holds a body that the reviewed list does not (`verification/dependencies/method_review.rb diff`), or another class or module answers the name ahead of the owner. `sigfactory untyped` in the app gives the reason with each member.
- The contract types the method, and the value is lost one call later, at a method it does not type.
- The type the code needs is not the one the contract writes, such as a hash argument that the contract leaves untyped on purpose.

Fix the existing contract in those cases. Write a new one only for a method that no contract types.

## 3. Read the library

- Read the method in the gem's source at the version of the lock, and every method its body calls that decides the value: the owner Ruby names (`Owner#name` is the module or class that defines it, not a class that includes it), the overloads, the hooks that run first, and what an app can change.
- Write down the premises: each body the type stands on, each value read at run time, and what an app may do to break it (reopen the owner, prepend a module, define the name on a subclass, set a config value).
- Choose the cases you will type as an allowlist: the call shapes and argument types whose result the bodies settle. Every other shape stays `untyped`. Removing bad shapes one by one does not converge against a soundness review; listing the good ones does.

## 4. Write the folder

Follow the README: one folder under `verification/contracts/gems/<gem>/<contract>/`, with `README.md`, the contract class, its Lean model, its conformance, and tests. Copy [strong_parameters](../../../verification/contracts/gems/actionpack/strong_parameters/), the folder the README names as the example.

- `stands_on` names each marker line by its method, and each method's body goes on the reviewed list with a claim (`method_review.rb accept ... --note`). Read every body before you accept it: never add one unread.
- `at_run_time` names each value the bodies read while they run. `assumes` says, in one sentence each, what the contract takes for true without a check; `sigfactory assumed` prints those sentences to users.
- A type every app gets goes through `gives` (the shipped form). Then run `ruby verification/contracts/shipped.rb --cache DIR` to write `lib/sigfactory/contracts/`, with `DIR` from `ruby verification/dependencies/cache_shop.rb DIR`.
- `examples` must refuse a wrong use as well as accept the right one.

## 5. Check it at run time

- The conformance runs the gem's own code on each case of the model, in the shop or the target's bundle, and the contract writes only when the gems agree.
- Add the shapes that should stay untyped, and the ways an app can break a premise, as cases in `test/probes/` (a file that sets `SHOP` boots the fixture shop). See [sigfactory-soundness-hunt](../sigfactory-soundness-hunt/SKILL.md) for the form.
- Run the folder's tests, `bundle exec ruby verification/contracts/contracts_test.rb`, and `bundle exec bin/test`.

## 6. Show the gain

- Dispatch the Targets workflow on your branch (`gh api -X POST repos/meganemura/sigfactory/actions/workflows/targets.yml/dispatches -f ref=BRANCH`) and compare its `kpi.slots` with the same day's run on main: the slots for your cause and the total typed. Give both run URLs.
- Compare the two `results.json` files with `bin/typediff BEFORE AFTER` to see which members gained a type, and check that none lost one or changed to a wider type.
- A gain much smaller than the cause's count has a reason, usually the next call in the chain. Name it on the issue, so the next contract starts there.

## 7. Hand it on

- A contract that changes the default output, such as a new `gives`, changes what users get: it adds a file under `changelog/unreleased/`, and the review that follows a merge checks it at run time.
- Keep one open pull request at a time. Put this issue's work on it as its own commits, and add `Closes #NUMBER` with the gain in slots and the run URLs to its description. Open a new pull request only after it merges.

## 8. Take the next one

Go back to step 1 and take the next item of the `contract` queue. Stop when `bin/queue contract next` exits 3 (the queue is empty), or when you cannot go on: then give the item back with a note on where you stopped.

## Traps

- `probe.accepts ... as:` passes when the result is `untyped`, so it shows nothing about a type that went missing. Show a type by refusing it as a wrong class (`probe.refuses ..., as: "::Integer"` for a String).
- A type that names a class with a `method_missing` of its own refuses every name the class answers there, such as `Time.current.monday?` once `Time.current` is an `ActiveSupport::TimeWithZone`. Read that `method_missing` before you ship the type. Where the booted app can list the names, declare them untyped with `answers` and an expansion, as [forwarded_time_methods](../../../verification/contracts/gems/activesupport/forwarded_time_methods/) does.
- `premises.rb --check` can count a new marker as bare although its method is on the list: the entry holds the old spelling with no owner. `method_review.rb baseline LOCK CACHE` adds the named marker to it.
- A contract can stand and free nothing: another module answers the method ahead of the owner, as a form builder's tag helpers answer `content_tag` ahead of Action View's. Check the ancestors in the app before you count on a gain.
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
- `bin/regen-fixture` writes the shop's signatures only on the Ruby that wrote the committed ones (`/opt/hostedtoolcache/Ruby/4.0.6` where 3.4 is the default). The tests that read the shop with a collection skip until it is installed. Install the collection first (`BUNDLE_GEMFILE=../../../Gemfile bundle exec rbs collection install --frozen` in `test/fixture/collection`), or CI's collection job fails on counts that the local run skipped. Run `SIGFACTORY_COLLECTION=required bundle exec bin/test test/shop_test.rb test/cli_test.rb` after a new `gives`.
- A contract can stand on what a library hands back rather than what it returns, as the mailer action parameters stand on `deliver_later` handing the arguments through Active Job. Write the allowlist of classes that come back as themselves (a String of another class comes back as a String, so a type that names it is not carried), and read what an app can register at run time (the delivery job, Global ID locators, Active Job serializers) as a boot fact, not an assumption. `bin/probe --ref HEAD` runs the last commit, not the working tree: run without `--ref` for uncommitted work.
- A rule on what a job or a mail gets depends on what gems put in front of Active Job's own methods: an error tracker prepends `deserialize`, `serialize`, and `perform_now` on every job. Ask the booted app for the whole `super_method` chain and read each def in front (`Reflect#displacing`, `HandsOn`); measure on an app that has such a gem, since the shop has none and its tests pass while the app gains nothing.
- One way to reach a job hides the others in a `SHOP` probe: a string `"arguments"`, or a call on a receiver of no known type, leaves every job of the file untyped, and a row that is untyped for another way's reason proves nothing. Run each new way in a file of its own first and read the reason it gives, then put together the ones that reach their own class alone, with a control that keeps its type.
- A gate that lists the classes allowed to override a method is empty in most apps until it knows the gems': `Rack::Headers`, `Hashie::Mash`, and `Sinatra::IndifferentHash` each have a `reject`, and `GlobalID::Verifier` an `encode`. Ask each target which singleton classes answer the name (`ObjectSpace.each_object(Hash.singleton_class)`) before you write the gate, read those bodies, and name them in `by:`. A gem the shop's lock lacks goes in with `part: :gem_name, loaded: false, where_loaded: true`. Accept its body with a small `Gemfile.lock` of your own that names the gem and its line under `CHECKSUMS`.
- Overloads that return different types cost something elsewhere: a def that calls the method with an untyped argument loses its result, whatever the call's value is used for. Compare the target's results before and after, both ways.

## Improve this skill

After the work, follow [Keep a skill current](../README.md#keep-a-skill-current): add the reasons a contract did not stand, the shapes that freed nothing, and each trap with its way out.
