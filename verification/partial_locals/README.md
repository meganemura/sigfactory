# What a local of a partial holds

A rule on paper types the local `x` of the partial `d/_n` as the union of what every site passes for it. Its key is the partial's name, never a list of calls, and that is right: a site that the rule cannot read makes the locals untyped. `ways.rb` renders 20 forms on Rails 8.1.4.1 and says what the local held. In 15 it holds a value that the sites of the paper rule do not pass. One of them, `partial: true` in an action, is covered where `true` counts as an expression.

Rails takes two steps from a call to a local, and the misses are misses of one of them: it looks a file up, and it hands a hash to it.

1. **The key is what Action View looks up, not what the text spells.** A slash in front goes away. In a controller, `render "comments/_comment"` and `template: "comments/_comment"` name the file with its underscore, and the locals are under `locals:`, where in a view each argument is a local. A name in the text of `render inline:` is one too. The condition: turn each name into the virtual path as `LookupContext` does, and let a name that reaches no file count for every partial of its base name.
2. **A record's path is the booted class's answer.** The paper says that a record renders the partial of its class and no other. In a controller in a namespace, `render @comment` renders `admin/comments/_comment`. An object of a subclass renders the subclass's partial. A class with its own `model_name`, as subclasses in one table often have, renders another class's. The condition: ask `_to_partial_path` of the class and of each class below it, and take the answer as the end of a path, since a namespace may stand in front.
3. **The partial of `layout:` gets everything the inner partial gets.** Beside `object:` and `collection:` it reads the object, `x_counter`, and `x_iteration` too. `spacer_template:` gets `locals:` alone.
4. **A library renders the app's partials by a name it builds.** No text of the app names the partial, and none of the gem holds its path.
   - Action Text renders the partial of an attached record. Its local is an `ActionText::Attachment` and not the record, beside `in_gallery`. A mention in a chat is one.
   - Turbo renders a record's own partial for `broadcasts`, `broadcasts_to`, and a `broadcast_*` with no `partial:`, and for `turbo_stream.replace(record)` with nothing else. Such a render passes the record and nothing more, so the default of every other strict local joins its type.
   - A form helper may build the name from an association, such as `part_fields`.

   The condition: a gem whose code renders a partial by a name that is no literal takes the types of every partial away, until its renders are reviewed and say which partials they reach and what they pass. Action Text and Turbo are the first two to review.
5. **Two files can answer one name.** `prepend_view_path` in an action puts another folder first, and a file there has another path in the app than its virtual path. The condition: files share their sites by the virtual path that each view path of the booted controllers gives them, and a change of the view paths outside a class body takes the types away.

The classes that a job hands on for `broadcast_*_later` are the same after the queue for each value it accepts.

```bash
BUNDLE_GEMFILE=<an app with Rails 8.1>/Gemfile TURBO=<a checkout of turbo-rails> bundle exec ruby verification/partial_locals/ways.rb
```

## A local with the name of a method of the view

A partial without strict locals reads each bare name that its view does not answer as a local. A name that the view does answer is read as the method, though Action View writes the locals of a render ahead of every method: `render "session", session: order` makes `session` the order. `shadowed.rb` renders ten such partials in a copy of the shop. Ruby prints the order's total in each. The check gives four of them a false finding: `session`, `flash`, a helper of the app with no parameter (`heading`), and one with a parameter (`amount`, "More positional arguments are required"). `label`, `button`, `tag`, `request`, and `controller` are such names in ordinary apps, and each gets worse once the method behind it has a type.

The condition: in a partial without strict locals, a bare name is the view's method only where no render can hand on a local of that name. A render may do so where any text of the app holds the name as a key (`name:`, `:name`, `"name"`), where it is the base name of the partial, or where the app or a gem renders with a hash the text does not show. Everywhere else the name is a local and untyped, whatever the view answers.

```bash
SIGFACTORY=<checkout> SHOP=<booted copy of test/fixture/shop> ruby verification/partial_locals/shadowed.rb APP
```
