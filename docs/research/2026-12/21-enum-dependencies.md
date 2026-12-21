# Feeding generated enum scopes into named scope inference

## Question and evidence

A scope whose body calls a positive enum scope before chaining a query
can be left untyped even when the generated enum scope itself has a
relation type. Reflection removes enum names from ordinary scope
readings to avoid duplicate declarations. That also removes a possible
seed from the dependency fixed point.

In the local Campfire 8a58768a sample on 5c4ffa81, 48 unresolved
initializer parameters share a first blocking new call on a named
scope. That count is a diagnostic attribution. More open calls or
missing argument evidence can still prevent any parameter gain.

## Conditional rule

Start from main c8958320. With SIGFACTORY_ENUM_DEPENDENCIES=1, seed
a missing local dependency only when the model owns the live public
method and the method equals the one recorded immediately after
Rails installed the scope. Require the wrapper in the loaded Active
Record named scope implementation, a recorded positive enum lambda
at the expected source line in the same gem and no scope extension.
The accepted lambda calls where with an attribute and its value.
Do not seed a name with an ordinary reading, a negative scope,
an inherited implementation, or a cross-model dependency. Keep
ordinary facts separate from the experimental cache and key the body
cache by the switch.

## Counterexample and local checks

Using the Campfire Rails bundle with an in-memory SQLite model, an
enum-generated active scope fed available and then recent. Neither
dependent was shown in the control. Both were shown with the option
and recent returned an ActiveRecord::Relation. A direct application
override removed the evidence.

An alias to another Rails scope returning String initially passed a
source-file check because both wrappers originate in named.rb.
Capturing the installed Method and checking equality rejected the
alias on replay. Two focused tests passed with 14 assertions including
source changes, a missing recording, aliasing, inherited dispatch,
extensions and switching the persisted facts cache both ways.

This remains experimental. File identity and an exact line do not
prove the entire implementation. Custom relation dispatch, a replaced
where, post-boot changes or a different execution context can break
the chain. Verify should assess the dependency step and its lookup
premises. Measure should check runtime scope results and cache
isolation. Compare local gem runs with body inference disabled first,
then evaluate parameter propagation separately. No application gain
is claimed from the SQLite fixture.
