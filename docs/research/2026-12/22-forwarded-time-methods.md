# The methods a zoned time answers for Time

`Time.current` and a datetime column give an `ActiveSupport::TimeWithZone`.
The checker then refused `Time.current.monday?`: "Type `::ActiveSupport::TimeWithZone` does not have method `monday?`".
The call works. It was a false finding, and typing `Time.current` made it more common.

## Why

`TimeWithZone` defines the readers of a time itself, such as `hour` and `zone`.
It sends every other name to the `Time` of its zone's clock, in `method_missing`.
The skeleton that sigfactory writes lists the methods a class defines, so it did not list `monday?`, `beginning_of_day`, `all_day`, or `round`.

A type that names a class is also a claim about the names the class does not have.
A class with a `method_missing` of its own needs those names read too, before a type names it.

## What it does now

sigfactory declares each public method of `Time` that `TimeWithZone` does not define as a public one.
The booted app gives the names, so a method that a gem or the app adds to `Time` is among them.
Each takes any arguments and any block and gives `untyped`.
They stand wherever the class has a skeleton, also in an app with no default zone, where `Time.current` stays untyped and a datetime column does not.

Where `method_missing` is not the one that was read, the names stay declared, and `sigfactory untyped` gives the reason.
An untyped result claims nothing about the value, so it holds there too.

| In the shop, Ruby 4.0.6 and Active Support 8.1.4.1 | Names |
| --- | --- |
| public methods of `Time` that `TimeWithZone` does not define | 105 |
| of these, from `DateAndTime::Calculations` | 50 |
| of these, from `Time` itself, as Ruby or Active Support defines it | 55 |
| of these, operators or other names the form cannot hold | 0 |

## Checked

- The conformance sends each of the 105 names once, with an argument, a keyword, and a block, to a zoned time whose `Time` is an object that keeps what it was sent. Each call arrived as it was made.
- It also sees that `TimeWithZone` defines every other public name of `Time`, so none is missing.
- A test boots the shop and checks calls through a value of `Time.current` and through a datetime column. `monday?`, `beginning_of_day`, `round(2)`, and a method that an initializer adds to `Time` pass. `no_such_thing`, `mnday?`, and `beginning_of_dy` are refused.
- Active Support 8.2.0.alpha has the same three bodies under these names, by their digests.

## Measured

On Lobsters the one false finding of this kind, `Time.current.monday?`, is gone, and Campfire and Writebook had none.
No typed call and no other finding changed on the three, with types from bodies on.

## Left out

- `method_missing` calls `__send__`, so a zoned time answers the private methods of `Time` as well, such as `puts`. They stay undeclared, and a call of one is still refused.
- An app with an RBS collection reads the collection's `TimeWithZone`, and sigfactory adds nothing to it. The one in the test fixture declares 103 of the 105 names. It leaves out `deconstruct_keys` and `plus_with_duration`.

## The message of a mailer

`Mail::Message` has a `method_missing` too. It answers only the fields of `Mail::Field::KNOWN_FIELDS`, and raises for any other name, such as `list_id`.
In mail 2.9.1 the class also defines a reader and a writer for each of the 29 known fields, so its skeleton already has them.
The checker refuses `message.list_id`, and the call raises. Nothing had to change.

## Next

The results are untyped, so a call on `Time.current.beginning_of_day` is not checked.
`method_missing` gives a `TimeWithZone` where the method of `Time` gives a time, a range of them for a range, and any other value as it is.
A type for the calculations can stand on that, once the bodies of `DateAndTime::Calculations` are read.
