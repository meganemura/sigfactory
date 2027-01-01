# Lookup paths and unrelated definitions

A method name can occur in a class outside the receiver's lookup path.
For example, a separate class defining both method and call does not
change what this Shop does.

```ruby
class Shop
  def update
    @price = 7
    method(:instance_variable_set).call(:@price, "pear")
  end

  def amount = @price
end
```

The stock verification translator at f3593bf24 uses a set of defined
names. An unrelated definition can cause a call to bypass a check for
reflective behavior. The Lean reader query then reports integer or nil
even though amount returns a string after update.

## What the model proves

LookupOwners.lean fixes one method name. The first definition on an ordered
path determines the body. Changing definitions outside that path or
after the first hit preserves the choice. The covered theorem requires
an invariant check for every possible path and agreement with the actual
definitions on the selected path. The effect of a body includes callbacks.
The final example shows why knowing just the available bodies is insufficient.

Ruby checks all 729 assignments of absent, preserving and writing bodies
to six owners. They are the singleton class, a prepended module, the class,
an included module, the parent and an unrelated class. The predicted owner
and effect agree with Ruby for 363 preserving and 363 writing cases.
Three have no hit. Trusting any preserving body admits 301 writing cases.
Rejecting any writing body loses 301 preserving cases.

## Query comparison

The fixed fixtures vary method versus public_method, implicit versus
explicit self, four sets of unrelated definitions, and two hypothesis
settings. The latter are no hypotheses and the three listed in policy.rb.
Literal and local names select the writer. A control selects the reader.
An override returns self from the lookup and nil from call without
changing the field.

| Policy | Writer misses / 64 | Writer unknown | Override covered / 32 | Library havoc sites |
| --- | ---: | ---: | ---: | ---: |
| Original | 24 | 40 | 32 | 515 |
| Check method with arguments | 12 | 52 | 16 | 520 |
| Check both names with arguments | 0 | 64 | 0 | 520 |
| Check all flagged names | 0 | 64 | 0 | 783 |
| Both with fixture evidence | 0 | 64 | 32 | n/a |

Every policy covers 20 reader controls and leaves 12 unknown. A miss
means the reported type excludes the Ruby result. Unknown means no type
was reported. The trials apply the existing metadata check before
accepting a name as defined. The last trial additionally recognizes the
two exact override bodies on the generated receiver. This relies on the
closed fixture grammar. It cannot handle reopening, inheritance, aliases
or changed receivers in general.

The scan translates 382 library files together with the three hypotheses.
The site counts measure the cost of conservative checks. The experiment
does not measure shipped signatures or classify those sites as errors.

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/lookup_owners/LookupOwners.lean)
    bundle exec ruby verification/experiments/lookup_owners/replay.rb
    bundle exec ruby verification/experiments/lookup_owners/measure.rb
    bundle exec ruby verification/experiments/lookup_owners/scan.rb
