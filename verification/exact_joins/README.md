# Joins beside the arms of an `if`

`verification/returns/exact_joins.md` makes the checker keep an untyped arm where it joins the arms of an `if`, a `case`, a `rescue`, and a hash literal.
It says that a join made in another method of the checker is where to look. These files look there: 165 bodies in `join_cases.rb`, 77 in `solved_cases.rb`, and 35 in `block_parameter_cases.rb`, each run in Ruby, on Steep and on a scarp built with `--exact-joins`, which agree on every wrong type.

What the rule says holds. The arms, `next`, `break`, patterns, locals written in both arms, a safe call, and splats give no wrong type at 845765d40, and 14 bodies that are wrong on main are right.
What is left are four methods that change a list or a hash in place, which that page names, and three causes, all on main too.

## 1. A type variable that two places solve

```ruby
# both: [A] (A, A) -> A
both(1, x)                             # Integer, x is untyped
{ a: 1 }.merge({ b: 2 }, { c: x })     # Hash[Symbol, Integer]
Enumerator.produce(1) { x }            # Enumerator[Integer]
[1].inject([1]) { |all, i| all + [x] } # Array[Integer]
Set.new([1]) | [x]                     # Set[Integer]
```

The checker holds untyped to fit every bound and adds none for it, so the variable is what the other places say. That is a join too, and it leaves the untyped arm out.

Condition: where a value whose type holds an untyped part goes into a place whose declared type names a type variable, that variable is untyped in what the call gives. The place is a parameter, a rest, a keyword, the elements that an interface asks for, or the value of a block. The variable is one of the method or one of the receiver's class, and `self` as a result names those of the class.

The variables of the method have one place to ask in Steep. In `Subtyping::Check#check_type0`, a relation of untyped to an unknown variable succeeds before the line that would add the bound. With the bound added there, tried in memory, 11 of the 25 bodies of this cause that are wrong in `solved_cases.rb` become untyped: every one where the untyped value is an argument.
The 14 others need the call: a block's value is checked after the variables of the parameters are solved, and a variable of the receiver's class is gone from the method's type by then.

In the signatures of Ruby's core, 10 methods solve one variable of their own in two places (`Array#zip`, `product`, `union`, `Enumerable#inject`, `reduce`, `sum`, `chain`, `Hash#merge`, `slice`, `transform_keys`). 49 take a value of a variable of the class and give it back or give self. Most of the 49 change the receiver, which is the subject of the collections; the ones that give a new object are `Set#|`, `union`, `+`, `^`, and `&`.

## 2. A block's parameter with a default

No untyped value is needed:

```ruby
[[1, 2]].map { |i, j = 1| j }.first      # written nil, gives 2
{ a: 1 }.map { |k, v = 2| v }.first      # written nil, gives 1
[[1, 2]].map { |i = "a", j = "b"| i }    # written Array[Array[Integer]], gives [1]
[1].each_with_index.map { |i, at = 0| at }.first # written nil, gives 0
```

The checker does not spread a row over the parameters where one of them is optional, and types the ones behind the first nil.
Condition: a block with an optional positional parameter, and more than one positional parameter or a comma, gives its parameters no type. A rest, a pair, and a missing plain parameter are right.

## 3. `Hash[pairs]`

`Hash[[[:a, 1]]]` is written `Hash[Array[Symbol | Integer], Array[Symbol | Integer]]`. The overload for pairs asks for tuples, and the checker takes a list of lists for one of the objects of the last overload, `(*T) -> Hash[T, T]`. Ruby makes `{ a: 1 }`. `Hash[row.map { |k, v| [k, v.to_s] }]` is the usual form in older code.
Condition: `Hash.[]` with one argument that is not a Hash gives no type.

## Run

```bash
SIGFACTORY=<checkout>
cd $SIGFACTORY && bundle exec bin/probe --checker steep verification/exact_joins/join_cases.rb
SCARP_EXECUTABLE=<a scarp with --exact-joins> bundle exec bin/probe --checker scarp verification/exact_joins/solved_cases.rb
bundle exec bin/probe verification/exact_joins/block_parameter_cases.rb
```

A name that ends with `typed` is a control with no untyped value.
