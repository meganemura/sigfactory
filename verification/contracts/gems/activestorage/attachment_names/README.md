# Attachment names

The keys of `attachment_reflections` on an Active Record class or record: `record.attachment_reflections.each { |name, _| record.send(name) }` sends the name of an attachment.

## What it writes

- `ActiveRecord::Base#attachment_reflections` and `ActiveRecord::Base.attachment_reflections` give `::Hash[%{names}, untyped]`, where `%{names}` is the union of the names, as String literals, of every `has_one_attached` and `has_many_attached` that Active Record's base and every class below it declare in the booted app (the `attachment_names` values). Where no class declares one, or where a reader of `attachment_reflections` other than the class attribute's own answers in the process, the app lists none, and the readers keep the skeleton's type.
- With `SIGFACTORY_ATTACHMENT_SENDS=1`, a send whose name is the key a block takes from `attachment_reflections` (`each` or `each_pair` with two parameters or more, `each_key`, or `keys.each`) names those attachments, as a literal would (`Redefined.attachment_sends`), where the contract stands. The checked code is asked on each run: a write of `attachment_reflections` or of its instance variable, a mention of its name as a value, a def of it, a call of it whose hash is not the receiver of a read that changes nothing, a `has_one_attached` or `has_many_attached` in a method or a block a load does not run, or a mix-in in a method of a module that declares one settles no send.

## What the gem ships

The type is shipped (`gives`), with the readers made by the statement `class_attribute :attachment_reflections, instance_writer: false, default: {}` in Active Storage's reflection.rb (`defined_by:`), closed over the name (`closed: true`).

- `add_attachment_reflection` is the writer the names reach the hash through. No premise is taken on `has_one_attached` and `has_many_attached`: Active Storage writes them in a `class_methods` block, so the booted app holds them on a module the body keys do not name, and the names come from the booted app's own hash instead.
- `add_attachment_reflection` writes the class's `attachment_reflections` as the hash it read merged with the name made a String.
- `class_attribute` writes a class reader that gives the value of the class or of the nearest class above it that wrote one, a writer that writes it on the class it runs on, and an instance reader that gives the class reader's value where the record holds no variable of the name.

## What it stands on

- The marker lines of `stands_on` in the locked Active Storage and Active Support: the merge in `add_attachment_reflection`, and the readers, the writer, and the redefinition of `class_attribute`.
- `attachment_names_conformance.rb` runs on the booted application. Where the application does not load Active Storage's engine, it mixes into Active Record what the engine's load hook mixes in. It declares two attachments on a class of its own and one on a subclass, and reads the keys of each class and of a record: the class's names, the subclass's names after its parent's, the parent's names unchanged, and the record's as its class's, each a String, with the readers in the locked reflection.rb. The contract writes only when the gems give the keys in `SEEN`.

## What it assumes

- The app and its gems declare attachments and write `attachment_reflections` only while the app boots, so the keys the booted app lists are every key.
- No code changes the hash `attachment_reflections` gives in place.

## What Lean proves

`AttachmentNames.lean` models a class as the names each class from the base down to it declared.

- `keys_are_declared`: every key a class of the application gives is among the names its classes declared, the union the booted app lists.
- `parent_keys_stay`: a subclass keeps its parent's keys.
- `agrees_sound`: the checker that `certify` asks about one run holds each key the conformance read to the names its classes declared.
