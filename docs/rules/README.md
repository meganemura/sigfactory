# Type rules and limitations

[sigfactory](../../README.md)

## Reads and writes

An attribute has two types: what a read returns, and what an assignment or a query condition accepts.

- An enum reads its labels as `String` and also accepts them as `Symbol`.
- A time reads as `ActiveSupport::TimeWithZone` and also accepts `Time`.
- A decimal reads as `BigDecimal` and also accepts `Integer`.
- A query condition also accepts `nil`, an `Array`, a `Set`, and a `Range` of what the column accepts.
- In `where`, `find_by`, and `find`, the implicit integer `id` also accepts a `String`, such as `params[:id]`: Active Record reads a `String` that starts with a number, after spaces and a sign if there are any, as that Integer, so `"12"` and `"12-blue"` are 12, and any other `String` finds no row. So does the integer foreign key of a `belongs_to` in `where` and `find_by`: `Order.find_by(coupon_id: params[:id])`. Another integer column accepts `Integer` only, and so does every one in an assignment and in a condition on a collection: `coupon.orders.where(coupon_id: "12")` is refused.

## Saved records

In the absence of pending association writes, readers assume a saved record: the primary key reads as present, a `NOT NULL` column reads as non-nil, and a `belongs_to` that the database holds to its record reads that record.

A record from `new`, `build`, or `find_or_initialize_by` may not be saved, and no database has held it to those columns. It is the model with the interface `Model::_Unsaved`, where the primary key, each `NOT NULL` column, and each such `belongs_to` read as their type or `nil`:

```ruby
item = LineItem.new(order: order)
item.sku.upcase     # refused: sku can be nil until a row holds it
item.quantity.succ  # refused too, though the schema gives quantity a default
```

- A default does not take a column out. It is what a new record reads until something assigns, and the caller of `new` can assign `nil` over it: `LineItem.new(quantity: params[:quantity])` holds `nil` when the request sends none. Code that runs before the save, such as a validation, then reads `nil`.
- The block of `new`, `build`, `create`, and the like takes the same record, since it runs before the row is written.
- The record goes wherever the model is asked for, and a saved record wherever this one is.
- The checker does not follow a save. A read after `save!` on the same variable can still be `nil` to it; read the column from the record another call returns, or check for `nil`.
- `create` and `find_or_create_by` return the model as a saved record, though a record that failed validation is not saved.

Code that Rails runs before the row is written reads such a record too, so `self` is the model with `Model::_Unsaved` there:

- the method or the block of a callback that runs before the write (`validate`, `before_validation`, `after_validation`, `before_save`, `around_save`, `before_create`, `around_create`, `before_update`, `around_update`, and `after_initialize`), and the method or the block of its `if:` or `unless:`;
- a writer that the model's own code defines, such as `def label=(value)`, which `new` calls with what it is given, and `initialize`;
- each method of the model that those call on `self`, through any number of calls.

```ruby
class LineItem < ApplicationRecord
  validate do
    errors.add(:sku, "is short") if sku.size < 3  # refused: sku can be nil here
  end
end
```

- The booted app names the callbacks, so one that a concern, a parent class, or a gem adds counts too.
- A method that such code reaches is checked once, as code that can run before the write, though a saved record can call it too.
- Only a `def` or a block in the model's own class body is read this way, and only when its body starts on a line of its own. Code in a concern or in a parent class, a block on one line, and an endless `def` stay read as a saved record's, as all code was before.
- The checker does not follow an assignment to an attribute. After `self.sku = "A-1"` in such code, `sku` can still be `nil` to it; keep the value in a local variable, or check for `nil`.

`sigfactory check` says which column can be `nil` and what makes the code run before the write: see [A read before the record is saved](../diagnostics/README.md#a-read-before-the-record-is-saved).

Every other method of a model is checked as a saved record's. That is taken for granted and not shown: `LineItem.new.label` is not refused, and `label` then reads `nil` from `sku`. `sigfactory check` says after its count how many reads passed on it, and `sigfactory assumed` lists them (see [Commands](../commands/README.md)).

A `belongs_to` association reads as its record or `nil`, whether required or not, unless the database holds the record to it: the key can point at a deleted row, a scope can hide the target, and `optional:` is a validation, which says nothing of a row that is older than it. On a saved record the reader has no `nil` only when all of these hold:

- the key is one column, and it is `NOT NULL`;
- the database has a foreign key from that column to the target's table and to the key the association reads, and it checks every row against it (one that was added with `validate: false`, and one that is deferred, do not count);
- nothing narrows the read: the association has no scope, the target has no default scope, and the target is not a subclass that shares its parent's table.

```ruby
# line_items.order_id is NOT NULL and has a foreign key to orders.
# The application does not write the association or its key.
LineItem.find(1).order.note  # an Order
LineItem.new.order.note      # refused: order can be nil until a row holds it
```

- The booted app answers these from its database and its classes, so the foreign key counts however the app wrote it.
- A singular association builder yields and returns a record with the unsaved interface. A creation block sees that same interface before the save. Reading the association after building a target or assigning an unsaved record can also expose a missing target ID while the owner is still persisted.
- A writer accepts `nil` even on a saved record. The database constrains the saved row, but `item.order = nil` can immediately change the value read from memory. When an application writes the association or its foreign key, the reader includes `nil` even before the write and on other instances. This also covers writes through a second reference to the same record.
- The scan includes literal keys in attribute assignment, nested attributes such as `order_attributes`, updates and permitted parameters. A bulk assignment whose keys cannot be determined is treated as potentially changing any such association. Names alone do not identify the receiver, so an unrelated write with a matching key can also widen a reader. Dynamically computed method names and changes made outside the scanned sources may still be missed.
- A collection keeps the records that code puts into it: after `order.line_items.build`, `order.line_items.last!` is a record without an id. Where the application fills a collection anywhere, its readers give records with the unsaved interface, and `line_item_ids` and `pluck` may hold `nil`. sigfactory follows the collection through locals, instance variables, parameters, blocks and methods by name. A narrower query such as `order.line_items.where(quantity: 1).first!` asks the database and keeps the saved type.
- `sigfactory check` reads all of these associations as a query loaded them, so code that never meets such a record gets no refusal. The written types, and the types derived from them, say what the association may hold. `sigfactory assumed` lists each association the check reads this way.
- The database holds rows, not the records in memory. A record whose row was deleted with its target after it was loaded reads `nil`, and the checker does not see that.

## Custom types

An attribute type class defined by the app stays `untyped` until `config/sigfactory.rb` declares its Ruby types. Pass a class, an RBS type string, or an array of them. For a type class shared across many columns, pass a block that receives the type object:

```ruby
# config/sigfactory.rb
Sigfactory.attribute_type "TypedId::Type" do |type|
  { reads: type.id_class, writes: [type.id_class, Integer, String] }
end
Sigfactory.attribute_type "Money::Type", reads: Money, writes: [Money, Integer]
```

The app still needs RBS for those classes themselves (here `TypedId` and `Money`), as for any class of its own.

## What stays untyped

What sigfactory writes about a value is true of every value the code can hold there, and a value it cannot say that much of stays `untyped`. `sigfactory untyped` lists each of these with its reason:

- a JSON or serialized column, which has no declared shape;
- an attribute type sigfactory does not know (such as an app-defined or adapter type), until `config/sigfactory.rb` declares it;
- a model whose table does not exist: its class answers query methods untyped, and a record answers no column;
- a `delegate_missing_to` target that is not an association to one model: the model declares none of the delegated methods, and a call to a name that nothing declares is not reported on it;
- a scope whose name cannot end an RBS interface name: the relation it returns answers none of its block's methods;
- store keys and Active Storage attachments, whose methods take and return `untyped`;
- a polymorphic association, and an association whose target model sigfactory does not read (an abstract class, a model with no table, or a gem model not declared by any signature the app reads);
- a composite primary key, or no primary key;
- an enum that no call of Rails' own `enum` made, whose options sigfactory does not know;
- a column whose name RBS cannot spell as a keyword (such as `first name`): omitted from conditions and assignments;
- parameters and return types of methods in the app's own classes, until declared in the app's own signature files or [taken from their bodies](../signatures/README.md#result-types-from-the-method-bodies);
- a superclass, mixin module, or self type not declared by any signature the app reads: omitted from the skeleton;
- a `protected` method, which RBS cannot express: written as `public`;
- a class, method, or constant whose name RBS cannot spell: omitted;
- a method defined in the model's own files that overrides a Rails-generated method: written as `untyped` like a skeleton, not with Rails' type;
- a library method that sigfactory ships a type for, such as a controller's `params`, where the app holds another body of it or something answers the name ahead of it (see [Library methods with a checked type](../signatures/README.md#library-methods-with-a-checked-type)).

A method whose parameters appear in an order RBS cannot express (such as a required parameter after an optional one) accepts any positional arguments there, and one with a keyword RBS cannot spell accepts any keywords.

The signatures also leave these `untyped` by design: attributes of `build_x` and `create_x`, scope arguments, nested conditions on an association or table, raw SQL, results of `group`, `sum`, and `average`, `pluck` of more than one column, and values of an enum's mapping.

## Which models are read

sigfactory reads models defined in the app's own files: under `app/models` and elsewhere under the app root except `vendor/` (such as a model in `lib/` extending a library namespace). Such a model inherits from its nearest superclass that sigfactory reads or a signature declares (such as `ActionText::Record`). Abstract classes are skipped, and models without a table get untyped query methods.

sigfactory also reads a library model declared as a plain class by a signature the app reads (such as `ActiveStorage::Attachment`), writing the same model signature minus what that signature already declares, so its query methods and any columns the app adds to its table are checked. If a library signature already gives the model its `ActiveRecord_Relation`, sigfactory leaves that model to it.

---

[Japanese](README.ja.md)
