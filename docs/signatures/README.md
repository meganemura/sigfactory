# Generated signatures and Rails features

[sigfactory](../../README.md)

## The app's own classes

### Rails routes and views

On Rails 8 and later, `sigfactory templates DIR` writes the Ruby calls that the router makes as well as the compiled views. Each route keeps the line of its source file. One `resources` line can give several calls. The checker reads the calls without running a controller. `sigfactory check` reads them too and reports a missing action, unless `Sigfactory.check_templates = false`.

In `templates.json`, each entry in `routes` names the source path and its compiled file. The same `calls.json` holds calls from routes and views. A template lists the actions that can render it by default in `default_render`. A route without a fixed destination or a source line in the app goes in `unsettled_routes` with its reason, its location when known, and the controllers it may reach. A star means any controller. The reader never runs a Rack endpoint to find a destination.

### Basic skeletons

Every class and module that the app's autoloaders load from inside the app's root gets a skeleton: its superclass, the modules it mixes in with `include`, `prepend`, or `extend`, its constants, and each method its own files define, with the visibility and parameters Ruby reports. Every parameter and return type is `untyped`, `initialize` returns `void`, and every method takes an optional block. A call with the wrong number of arguments, a keyword the method does not take, or a method the class does not have is an error; nothing else is.

An Action Cable channel also answers each identifier of the app's connection (such as `current_user` from `identified_by :current_user`), untyped, because Action Cable defines those methods on the channel only when a client subscribes.

```rbs
# sig/sigfactory/shipping_quote.rbs
class ::ShippingQuote
  RATES: untyped
  def carrier: () ?{ (?) -> untyped } -> untyped
  def initialize: (untyped parcel, ?untyped carrier, ?express: untyped) ?{ (?) -> untyped } -> void
  private def rate: (untyped zone) ?{ (?) -> untyped } -> untyped
  def self.cheapest: (untyped parcel, ?untyped carriers) ?{ (?) -> untyped } -> untyped
end
```

The app's own code is what the autoloaders load from directories inside the app's root, excluding `vendor/` and the directories gems are installed in. Every autoloaded file is an input of the facts. Tests, initializers, and files the app requires by hand are not autoloaded, so the booted app does not show them to sigfactory.

### `Data`, `Struct`, and generic superclasses

- A `Data` class gets a reader for each member and both positional and keyword forms of `new` and `[]`, as its own `initialize` allows.
- A `Struct` class also gets a writer for each member, and the forms of `new` its `keyword_init` allows.
- A superclass that RBS knows only as generic (such as `KeyError`) takes `untyped` for each type parameter.
- A class that prepends a module declares it with `prepend`.

### Modules, concerns, and library mixins

- **Common superclass self type.** A module that classes include gets, as its self type, the nearest class they all descend from. A module that extends `ActiveSupport::Concern` runs its `included` block with that class as self (and its `prepended` block when a class prepends it).
- **Model concerns.** A module included by one model alone also gets `<Model>::_Record`—the interface holding the model's columns, associations, and other record methods, plus public methods defined by the model and its other modules that sigfactory writes untyped—so the concern can call them. A model that no such module takes declares those methods on itself and has no `_Record`, so a call reaches the class's own declaration, which a refactoring tool can follow. A model that one takes keeps on `_Record` only what the module's text can call, and declares the rest on itself. Its `included` block runs with the model itself as self (so a scope there can call the model's query methods), and its other methods run with the model as self (so they can call the model's private methods). A module included by several models alone gets `<Module>::_Shared` for the record methods every one of those models defines alike (such as a shared association), and its `self.class` answers its class methods too.
- **Who stands behind an interface.** An interface is structural, so a tool that follows a call through one, such as a rename, has to assume that any object with the method may be the receiver. A module with `<Module>::_Shared` runs on one of the models that include it, so when the booted app says those models alone mix it in, `sigfactory check` reads each of its defs with self as their union (`# @type self: ::Coupon | ::Customer`, added at the end of the def's line, so no line moves). A call there reaches each model's own method. A tool that reads the app's code with the signatures alone does not see that note, so the interface also carries an annotation that names the models, `%a{implemented_by: ::Coupon, ::Customer}`. `<Model>::_Unsaved`, the type of a record before its row is written, has no class of its own, so it carries the annotation with the class behind it, `%a{implemented_by: ::Order}`. For either, every receiver is an object of a listed class or of a subclass of one. The list is exact or absent: when a library class also mixes the module in, sigfactory writes neither. A helper module runs on the view of each controller, so its interface `<Module>::_View` names no list: where nothing but the views holds the helper, it carries `%a{implemented_by_includers}`, which says that the classes behind it are the ones that the signatures give the module. A test of Action View may hold one helper without the others, so such a class may lack a method of the interface. Neither changes what a saved record or a model's own code is checked against.
- **Library mixins.** A module the app mixes into one library class (as `ActiveSupport.on_load(:active_record) { include M }`, `ActiveStorage::Attachment.include M`, or `prepend` does) runs its methods and `included` block on that class. A module the app extends one library class with (as `ActiveRecord::Base.singleton_class.prepend M` does) runs its methods on the class itself. A source-only module mixed into several library classes (such as one an initializer includes into Active Storage's controllers) gets the nearest common superclass as its self type.
- **Methods added to library classes.** A method the app's own files define on a library class (as in `ActiveSupport.on_load(:active_storage_blob) { def accessible_to?(user) ... }`) is declared untyped on that class unless a signature already declares it. So is a public method a library defines on its own class (such as `set` on `ActiveSupport::CurrentAttributes`) when no signature declares it on the class, its included/extended modules or interfaces, or its ancestors; C methods, standard library methods, and `new` are left to RBS. `sigfactory untyped` lists each class and how many methods it received.
- **Namespaces.** A directory-only namespace is a module. When the app opens a gem's namespace (such as `lib/active_search/`), the namespace keeps the gem's methods, and the gem's classes and modules in it are read from outside with their methods unless the app's files define a method in them.

### View helpers

A helper module that Rails mixes into views gets `ActionView::Base` and the route helpers. It also gets an interface `<Helper>::_View` in its self type containing the public methods of the app's other helper modules, gem helper modules without signatures (such as `turbo_frame_tag`), and `helper_method` methods present in every view it is mixed into, so one helper can call another. Only the app's own controllers and mailers are considered: Rails also mixes app helpers into gem controllers whose templates do not call them.

### Gem classes without signatures

When the app's code descends from, includes, or extends a class or module that no signature the app reads declares (such as a gem missing from the RBS collection), sigfactory writes a skeleton for it from the booted app: its methods with the parameters Ruby reports, plus its superclass and mixins where known.

It does the same for enclosing namespaces (so the name resolves) and for constants the checked code names directly (such as `Resque.enqueue` or `rescue SQLite3::Exception`): sigfactory collects every unresolved constant referenced by checked files and asks the booted app what each resolves to where it is written. `sigfactory untyped` lists each one with its gem.

A standard library class that RBS ships signatures for (such as `Net::HTTP`) gets no skeleton: `sigfactory untyped` advises adding `library "net-http"` to the `Steepfile` instead. A checked file that starts referencing a new constant triggers a fresh read of the app. sigfactory reads these only once an RBS collection is installed, because before that it cannot tell which classes already have signatures.

### Library methods with a checked type

sigfactory ships a few types of library methods that no signature the app reads may declare, each with the body of the method it was checked against: `ActionController::StrongParameters#params` is `() -> ::ActionController::Parameters`, a controller's `flash` is `() -> ::ActionDispatch::Flash::FlashHash`, its `session` is `() -> (::ActionDispatch::Request::Session | ::Rack::Session::Abstract::SessionHash)`, `ActionController::Metal#request` is `() -> ::ActionDispatch::Request`, `ActionController::Metal#response` is `() -> ::ActionDispatch::Response`, and `ActiveModel::Validations#errors` is `() -> ::ActiveModel::Errors`. The session is a request's `Session`, or a controller test's `ActionController::TestSession`, which is a `SessionHash`. `ActionDispatch::TestProcess` and `ActionView::Helpers::ControllerHelper` give the same `flash` and `session`, since in a test they answer the names ahead of the controller's. The booted app reports which body of each such method it holds and whether the class answers the name with it. The type goes into the skeleton only when both hold; else the method stays untyped, and `sigfactory untyped` names what differs: another body of the method (update sigfactory), or a module of the app or a gem that answers the name first (declare the method in the app's own signature files). An app whose RBS collection declares the method keeps the collection's type.

`request` and `response` are Ruby's own readers of `@_request` and `@_response`, which Action Pack writes when it dispatches a request. The type of each is the type of what was written there, so the booted app must say that the method is still that reader, and the type is written only while no file of the app's checked code writes the variable (with `=`, `||=`, or `instance_variable_set` and the name as a literal) and none calls a public method of Action Pack that writes what it is given there: `set_request!`, `request=`, and `dispatch` for `request`, and `set_response!`, `response=`, and `dispatch` for `response` (by name, or through `send`, `public_send`, `__send__`, or `method` with the name as a literal). A controller's and a view's `flash` and `session` read the controller's request, so they stay untyped wherever `request` would for a write or a call. `errors` keeps its value in `@errors`, and stays untyped where a file of the checked code writes `@errors` the same ways. A write on self in the body or a def of a class does not count for any of these variables when it cannot land on an object of the library's class or module that reads it: when the class and every class below it in the checked code name no superclass but Object or classes of the app that lead to none, and mix in only modules of the app that do not lead to the reader, as the booted app agrees, since such an object cannot answer the library's method. Before dispatch the readers give `nil`, so the types take for granted that a controller reads them inside a request; `sigfactory assumed` prints that sentence for each such type the app gets.

In a mailbox, `inbound_email` is `() -> ::ActionMailbox::InboundEmail` and `mail` is `() -> ::Mail::Message`. `inbound_email` is Ruby's own reader of `@inbound_email`, which a mailbox keeps from `new`; `mail` is a `delegate` line that calls `mail` on it, which parses the source once with `Mail.new`. So both stay untyped where a file of the app's checked code writes `@inbound_email`. A call to `show` on an unrelated object leaves the types in place. `sigfactory assumed` says that Action Mailbox makes each mailbox with the inbound email it routes, and that the app never writes `@mail` of an inbound email.

In a mailer, `message` is `() -> ::Mail::Message` and `mail` is `(?untyped headers) ?{ (untyped) -> untyped } -> ::Mail::Message`. `message` is Ruby's own reader of `@_message`, where a mailer keeps the `Mail.new` it makes in `initialize`; `mail` fills that message and gives it. Both stay untyped where a file of the app's checked code writes `@_message`, or calls a method named `process` or `message=`: Action Mailer's `process` writes a `NullMail` there after an action that never called `mail`. `sigfactory assumed` says that the app reads `mail` and `message` inside the mailer's action. `deliver_now` and `deliver_later` stay untyped: a `rescue_from` handler, a halted callback, or the configured delivery job decides what each gives.

`Rails.application` is `() -> ::Shop::Application`, the app's own subclass of `Rails::Application`, which the booted app names. Railties keeps the instance in `@application`, so the type stays untyped where a file of the app's checked code calls `Rails.application =` or writes `@application` on an object that may be `Rails`. When the object has its own methods, `Rails.application` returns `::Sigfactory::ApplicationObject`. This class exists only in RBS. It inherits from the app's application class and declares the object's methods with the parameters Ruby reports and untyped results. An override replaces the inherited signature. The class and `Rails::Application` get untyped skeletons with the methods the booted app reports. `sigfactory assumed` says that the application installed at boot stays the instance of that class.

In `respond_to do |format|`, `format` is an `ActionController::MimeResponds::Collector`, with a method for each format the booted app registers, so `format.jsno` is refused. Action Controller makes that object with `Collector.new` for each call. `format` stays untyped where a file of the app writes the name `Collector` as a symbol or a string, assigns that constant, or gives the class another `new`, or where code that runs after the boot gives a controller another `respond_to`. The result of `respond_to` stays untyped.

What a time in the app's zone gives has a type too, on `Time.current` and on a column of a time alike. `year`, `hour`, `to_i`, and the other parts are `() -> ::Integer`, `to_date` is `() -> ::Date`, `strftime`, `iso8601`, `to_fs`, and the other formats give a `::String`, and `past?`, `today?`, `before?`, and the other questions give `bool`. Their bodies call methods of Ruby's own `Time` and `Date`, so the booted app also says who answers those. A type stays untyped where the app or a gem gave a method that it stands on another body, and where a class inherits from `ActiveSupport::TimeWithZone`. `placed_at - other` stays untyped, since it gives a Float for a time and a time for a duration. The types rest on the premise below, as `Time.current` does.

#### The premise on values a library holds

The types above of `Rails.application`, `request`, `response`, `flash`, `session`, and `errors`, those of `Time.zone` and `Time.current`, of a mailer's `message`, and of Devise's `current_user` are types of a value that a library keeps in a variable, and the type of `format` rests on the class that a library keeps in the constant `Collector`. Ruby lets any code put another value in either. Where the checked code does so in plain sight, the type stays untyped. Code can also hide the name of what it writes:

```ruby
Rails.public_send(writer, other)               # the name of a method comes from a variable
controller.instance_variable_set(name, other)  # so does the name of an instance variable
modules.first.define_method(reader) { other }  # the class is reached without its constant
```

No reading of the code finds every such form. Where the text still says enough, the type stays untyped: `Time.now.class.zone_default = zone` spells the name of the writer, and `Rails.public_send("#{name}=", other)` may spell `application=`. For the rest these types share one premise, named **library values**: no code, of the app or of a gem, replaces a value that a library holds in a way that hides the name of what it writes. The premise covers only values that a library holds. sigfactory takes nothing of the kind for granted about the app's own classes, constants, and variables.

- **Which types rest on it.** `sigfactory assumed | grep "library values"` prints each one the app gets.
- **What they are worth.** Copy the sentence that `sigfactory assumed` prints into `config/sigfactory.rb`. Each of these types is then untyped, and `sigfactory stats` before and after gives the number of calls that need the premise.
- **Where it does not hold.** Keep that line: `Sigfactory.does_not_hold "library values: ..."`.

### Result types from the method bodies

This is off by default. One line in `config/sigfactory.rb` turns it on:

```ruby
Sigfactory.infer_types = true
```

Then `sigfactory rbs` and `sigfactory check` write the skeletons, ask the checker what type it gives the body of each method of the app's own and each value the code writes to an instance variable, write those types, and ask again, until a round changes nothing. A type written this way is one the checker accepted the code at, over the signatures the app reads. Where types still change after 12 rounds, sigfactory goes on only while a round gives types where there were none and changes no other; else it stops, keeps the types the last two rounds agree on, and says so in one line.

```rbs
# sig/sigfactory/shelf_tag.rbs
class ::ShelfTag
  @size: ::Integer
  def first: () ?{ (?) -> untyped } -> ::String
  def second: () ?{ (?) -> untyped } -> ::String
  def size: () ?{ (?) -> untyped } -> ::Integer
  def third: () ?{ (?) -> untyped } -> ::String
end
```

- A method gets a type only when the end of its body and each `return` have one, and none of them is `untyped` as a whole or `self`, `instance`, `class`, `top`, `void`, or `bot`. The type is their union. An exit that ends with Ruby's own `raise` or `fail` gives no value and adds none, so `raise ArgumentError if closed?` at the end of a body gives nil. This holds for a method in the body of a class whose superclasses and modules are all known, and for a class's or a module's own method. Another method of a module stays untyped, since a `Thread` may include the module, and `Thread#raise` returns. Where a file of the app defines a method of one of these names, on any class, or spells the name as a symbol, a string, or a key, such an exit leaves the method untyped.
- A method that a signature the app reads declares keeps that declaration. So does `initialize`, a writer (`name=`), a method with overloads, a method the app's files define twice, and a method defined in a block. A method in the body of a class that a block opens, such as `ActiveSupport.on_load(:active_record) do class Tag ... end end`, gets a type where nothing but that block makes the class.
- A method gets the type of its own body joined with the type of each method of the app that may answer in its place: one of a class below, or of a module mixed in ahead. The checker does not hold an override to the method it overrides, so it reads `tag.label` on a `ShelfTag` as `ShelfTag#label` where a `GiftTag` answers. Where one of them stays untyped, so does the method. A body that only raises, such as `raise NotImplementedError`, adds nothing. A method that overrides one of a library gets its own body's type, whatever the library declares; a call that may reach it through the library's type stays untyped. A module's method that overrides one of a library and calls `super` stays untyped.
- An instance variable gets the union of the values its class writes, and `nil` unless every path through `initialize` writes it before use. In an app a write before each read can also settle it, for example in a callback. A read by `@x ||= v` needs no write before it: the nil it can find goes nowhere, since `v` takes its place. So a memo that only `@x ||= v` takes has no nil. `&&=` and `+=` hand on the old value, and a bare read, `defined?`, `instance_variable_get`, or a read in `v` can see the nil, so each of them still needs a write first. A variable with an attribute writer, one that a module writes, one written outside an instance method, and one that another class of the same inheritance line writes too stay untyped. In a project that is no Rails app the callers are not in the text. sigfactory takes for granted that none of them reaches into an object with `instance_variable_get` or `instance_variable_set`; code of the project that does so takes the type away.
- A value with an untyped arm is untyped, wherever it stands: `[1].map { c ? "s" : x }.first` with an untyped `x` has no type. The same holds for an untyped key or value of a hash literal. The checker alone would leave such an arm out and answer `String`.
- A value is untyped where a call in it chose one of several overloads by an untyped argument: the checker takes the first overload such an argument fits, so `Array(value)` with an untyped `value` would get the empty tuple of `Array(nil)`.
- A value is untyped where one of the values it can end with is untyped: the checker joins `y` of `if x then y end` with `nil` into `nil` when `y` is untyped.
- A predicate's type, such as the result of `nil?`, is written as `bool`.
- A result type is never taken from a call site.

The same rounds type the parameters of the app's own private methods and of each `initialize` from every call that reaches them:

```rbs
class ::Tally
  def initialize: (::Integer base, ?::Integer step) ?{ (?) -> untyped } -> void
  private def scaled: (::Integer | nil value, ::Integer by) ?{ (?) -> untyped } -> ::Integer
end
```

- Ruby lets only the instances of a class call its private method, so every call of it is a call the checker reads. `Tally.new(3, 2)` hands its arguments to `initialize`, also through a subclass that has no `initialize` of its own.
- A parameter gets the union of the types of the values every call passes, and `nil` only when a call passes `nil` or a value that may be `nil`. A typed parameter types the body, so the next round can type more.
- A parameter stays untyped when one call passes an untyped value. A call that leaves it to a default passes the default, as `1` in `def pack(size = 1)`. A default that is no literal, as `Current.user`, passes its type in an app where the checker settles it. A list or a hash there keeps the parameter untyped. All the parameters of the method stay untyped when a call passes a splat, a keyword splat, or forwarded arguments; when the method has no call the checker read; and when something may reach it without the checker saying so: a symbol or a string of its name anywhere in the checked code (`before_save :pack`), a `send` or `method` in its class whose name is no literal, a `send` on a receiver that may be one of its instances, a call of the name the checker could not resolve, or a method of the same name above or below it. A helper module's methods stay untyped while the check does not read the templates.
- An `initialize` stays untyped where something may build the class without a call of `new` that the checker resolves: a `new` on an untyped receiver anywhere, `Class.new` of the class, `allocate`, a module's or a `Data` or `Struct` class's `initialize`, a class that inherits from a library class (a model, a controller, a job, an exception), a class that defines its own `new`, and a subclass's `initialize` that may reach it through `super`.
- A rest and a keyword rest (`*names`, `**options`) take the class that all calls pass as the type of each value, where the body only loops over the list, asks for its size, or hands it on by a splat. One that the body changes, reads by key, or passes on whole stays untyped, and so does one that a call fills by a splat, or with a list or a hash. One whose calls pass values of several classes stays untyped too: a body may read each value by its place, and one type for all of them would refuse that body.
- A method that a `delegate` line of a model makes takes what the method it calls takes, where the booted app shows which one that is: `delegate :email, to: :customer` gives `def email: () -> ::String`. With `allow_nil: true` it takes any arguments, since a nil target gives nil for them.
- A block parameter stays untyped, unless [an interface](#parameters-with-an-interface-of-what-the-body-asks) says what it needs.
- A parameter of a public method of an app takes the type of what every call passes, in the checked code, the templates, the tests, and the scripts. It stays untyped where something else may run the method: Rails does by its name, a library calls the name with arguments that fit or holds the name as a symbol or a string, or a file that the check does not read names it. The type stands on one premise, that no library puts the name together from parts: `sigfactory assumed` prints it with the count of these parameters, and `Sigfactory.does_not_hold` takes it back. A gem has callers that nobody reads, so its public methods stay untyped.
- Where a test hands such a method an instance variable that may be `nil`, as `ReminderJob.new.perform(@customer)` after `@customer = Customer.first`, the parameter takes `::Customer` alone if no code sees the `nil`: every read of the parameter calls something on it that `nil` does not have, or stands behind such a call, also in the methods of the same object that it goes to. A `nil` then ends in a `NoMethodError`. Where the body tests the value, keeps it, or passes it to another object first, the parameter stays `untyped`. It also does where code of `app/` hands over the variable, since a guard there, as `return unless ready?`, may rule the `nil` out.
- A library that calls the same name on objects of its own does not hold back a class whose objects the app keeps to itself. sigfactory follows each object from `new` through the variables, the results, the blocks, and the lists that the code writes. Where one goes to a library, or some code may find a class by a name that it computes, every call of the name counts again.
- A parameter that is handed a value of a request takes the classes such a value can have. With `Redemption.new(params[:code])` in a controller, `code` is `(::ActionController::Parameters | ::ActionDispatch::Http::UploadedFile | ::Array[untyped] | ::Float | ::Integer | ::String | bool)?`, since a JSON body, a form with a file, and a query such as `?code[]=1` can put each of them there. The read `params[:code]` itself stays `untyped`, so `params[:code].strip` in the controller is not refused. The parameter stays `untyped` where some code of the app, or a gem's method on a controller, writes the key or may write any, where the app reads a request with a parser of its own, where a route gives the key a default of another class, as `format: :json` does, and where the checker refuses the body of the method for one of these classes. `params[:gift][:code]` has no type, since any code that holds `params[:gift]` may write to it.
- A value of a request that the code converts on the spot has a type, while the value itself stays `untyped`: `@page = params[:page].to_i` makes `@page` an `::Integer`, and so do `.to_s` a `::String` and `.to_f` a `::Float`, with `nil` beside it after `&.`. Whatever class the value is of, its conversion is Ruby's own, or it has none and raises. The types go where the parameter above stays `untyped` for the key, and where the app or a gem writes the conversion again on one of those classes, or gives one of them a `method_missing`.

`sigfactory untyped` names each method and variable that stays untyped and why. The types are kept in `.sigfactory/results.json` with a key of what they depend on: the facts, the app's own signature files, the `Steepfile`, the collection's lock, each checked file, and sigfactory's own code. A run with none of them changed asks the checker nothing. The file is a cache that git leaves out, as [the facts are](../commands/README.md#facts-in-git): without it, `sigfactory check --frozen` runs the rounds again and holds the committed signatures to what they give. Each round is one type check of every checked file, with Steep, also where scarp checks the code: scarp does not yet give the type of the write in `@x ||= value`, or say which overload an untyped argument chose. On two open-source Rails apps the rounds took 34 seconds (3 rounds) and 171 seconds (5 rounds).

#### The premise on names that a library sends

A method that something else may define again stays untyped, and a call by a name that the code computes may run a definer. One such call would leave every method of the app untyped, so sigfactory looks for the names that it can run:

```ruby
class Page
  def self.load(rows, side) = rows.public_send(side)
  def self.top(rows) = load(rows, :first)
end
```

Every caller of `load` in the app writes `:first`, so the `public_send` counts for that name alone. A library can call `load` too, on the class of an object that it was handed. sigfactory reads the Ruby files of the bundle for such a call: one that writes `load`, or takes the name from a constant, a global, or a class variable. A library may also be handed the name `load` as an argument or in an object, or put it together while it runs, and no file shows such a call. For these the types from method bodies share one premise, named **library names**: such a call passes no other names for `side` than the app's own callers do.

- **Where it is used.** `sigfactory assumed | grep "library names"` prints the line of each such call in the app, and how many types from method bodies may stand on them.
- **What it is worth.** Copy the sentence into `config/sigfactory.rb` as `Sigfactory.does_not_hold "library names: ..."`. Each of these calls then counts for any name, and `sigfactory stats` before and after gives the number of typed calls that needed it.
- **Where it does not hold.** Keep that line.

#### The premise on code from outside the project

The texts of a project do not hold all the code that runs with it. The user of a gem can open one of its classes again, or inherit from one and override a method, and no line of the gem shows it:

```ruby
class Step
  def title = "plain"
  def label = title      # String, unless a user's class overrides title
end

def self.settings(path) = load(path)      # a file that the user names
```

Every type from the code of methods takes for granted that such code changes no type. The premise is named **outside code**. A `load` of a path that the text does not settle makes such a change no more likely, so it stands on the same premise as a `require`. So do a block and a module that a user passes to a method of the project.

- **What it does not cover.** The project's own code gets no premise. A file of the project that a `load` may run is read like any other, a `load` into a module of its own still counts, and where a string in the project holds the code of a class (`File.write(path, "class Step; def title = 1; end")`), each such `load` counts as code that may define the methods named in that string, since the project may run that very file. Where the string does more, as with a variable that it writes, it may define any method. Every block and every module that the project itself writes counts too, wherever a method may run the block on another object (`instance_exec(&block)`) or put the module into one. A module of a library that the project hands on shows none of its methods, so it may define any.
- **Code that the project makes from strings.** A string that holds the code of a class as it is written is read. Code that the program changes or puts together before it runs it (`code.split("one").join("two")`) is not, and the types take it to change none of them. So `B#title` keeps its type where such a file gives `B` another `title`.
- **Where it is used.** `sigfactory assumed | grep "outside code"` prints it with the number of types that stand on it, and one line for each place where a `load`, a `require`, or a `require_relative` runs a file by a path that the text does not settle. Those are the places to read if the project makes code. The list does not have a require that is called through a method object (`each(&method(:require))`), under another name, by a send whose name is not one symbol or string there (`send(*all)`), by a `super`, or in the code of a string, nor an `autoload` of a computed path.
- **Where it does not hold.** Copy the sentence into `config/sigfactory.rb` as `Sigfactory.does_not_hold "outside code: ..."`. The types from the code of methods all stand on it, so none is written then.

### Parameters with an interface of what the body asks

With types from bodies on, a parameter that has no type gets an RBS interface of the methods its body needs.

```ruby
class Greeting
  def heading(person) = "Dear #{person.name},"

  def opening(person)
    return "Hello," if person.nil?

    "Hello #{person.name},"
  end
end
```

```rbs
# sig/sigfactory/greeting.rbs
class ::Greeting
  def heading: (::Sigfactory::_Needs_name person) ?{ (?) -> untyped } -> ::String
  def opening: ((::Sigfactory::_Needs_name & ::Object)? person) ?{ (?) -> untyped } -> ::String
end

# sig/sigfactory/_needs.rbs
module Sigfactory
  interface _Needs_name
    def name: (?) -> untyped
  end
end
```

The interface is a demand on the callers: a value that has no `name` makes `heading` raise. `Greeting.new.heading(Order.new)` is refused by `sigfactory check` with ``Cannot pass `Order` as `person`: `Greeting#heading` needs a value that answers `name` ``. Steep by itself says that the value does not fit `::Sigfactory::_Needs_name`. It names no class and says nothing of what `person` is, and its methods take any arguments and return `untyped`, so no other value gains a type from it.

- A method counts only where every run of the body that ends without an exception calls it on the value that was passed. A call in one branch, in the right side of `||=`, or under a `rescue` does not count, and nothing does after the parameter may hold another value. A call on the value that the body starts with counts under a `rescue` too where the `rescue` names only classes that a missing method raises none of, as `rescue ActiveRecord::RecordNotFound` does. A call in a block counts only where Ruby or Rails runs the block one time before it returns: `tap`, `then`, `yield_self`, `Mutex#synchronize`, and Active Record's `transaction`.
- `nil` and `false` are followed on their own. Where the body takes `nil`, as `opening` does, the type takes it too.
- A parameter that the body only hands on to another method of the app needs what that method needs.
- A method that every object answers, such as `to_s`, is left out. A parameter that is left with no method stays `untyped`. Where the body calls such a method beside the ones it needs, the type is `(::Sigfactory::_Needs_name & ::Object)`.
- A parameter that no read asks anything of, as in `def greeting(name) = "Dear #{name},"`, takes any value. Its type says so in one of two ways. Where the body calls something that every object answers, as `"Dear #{name},"` calls `to_s`, the type is the interface of those methods: `def greeting: (::Sigfactory::_Needs_to_s name) -> ::String`. A `BasicObject` has no `to_s`, and every other value fits. Where the body calls nothing on it, as in `def opening(formal) = formal ? "Good evening" : "Hi"`, the type is `top`. Neither is a type that was found, so such a parameter is never counted with the classes and the interfaces: its row in `.sigfactory/results.json` has `"any": true` and what is written as `takes`, and `sigfactory rbs` prints how many there are. A parameter that sigfactory could not follow stays `untyped`. So does one where a checker says something new with the type in its place, with `"any": true` alone. Every read counts, not only the ones on every way: testing the value, giving it back, a call that every object answers, a comparison on the right of a string, a number, or a record, and handing it to a method of the app that takes any value too. A body that asks for the class first, as in `token.is_a?(String) && token.start_with?("wb")`, takes any value as well: what follows the test runs for a String alone. A body that refuses a value itself, as `raise ArgumentError unless name.is_a?(String)` does, is none of these, since a type could be written there. A `raise` that asks nothing of the value, as `raise ReadOnlyError if closed?`, does not matter. A key that is only looked for in a hash that the text writes out, as in `RATES[name]` with `RATES = { "a" => 1 }.freeze`, is asked for its `hash` alone, so its type is `::Sigfactory::_Needs_hash`. So is the key of `@users[id] ||= find(id)`, where the class makes `@users` as a hash and no line of it gives a key back, as `@users.each_key` would. Storing the value anywhere else, or handing it to a library or to a block, settles nothing. The count says that the body asks for nothing that some object lacks, not that no value makes it raise: `Integer(name.to_s)` asks nothing of `name`, and raises for `"x"`.
- A body that asks for more on some ways, or on some values of another parameter, gets [overloads](#a-body-that-asks-for-more-on-some-ways).
- The method must be one whose text settles what runs. Where something may define another method of its name, its parameters stay `untyped`, and where a method above or below it may answer, the interface holds only what all of them need.

The callers have the last word. sigfactory checks the code without the interfaces and with them, and each line that is new has to be a call that surely raises when it runs. That takes all of these:

- The value is `nil`, `true`, or `false`, or its class is the app's own, with no class below it and none of a library above it but `ActiveRecord::Base`. One that may be `nil` and may be an object is not sure.
- The value is written at the call as a literal, `self`, an instance variable, `Order.new`, a call of the app's own method, or a local that holds only these. An element of a list or a hash is not sure, since the checker keeps the type it was written with.
- Nothing in the code may give the value a method that the body asks for in a way the signatures do not show, such as `def row.name`, an `extend` while the code runs, or a `method_missing`.
- The body calls the method before anything else, so nothing ends the run ahead of it.
- None of the methods that the body asks for is one that a signature never gives without a block, such as `transaction`. No checker takes such a method for one of an interface, so it refuses the values that have it too. For `nil`, `true`, and `false` this does not matter.
- The call is not in a test, under a `rescue` or an `ensure` that calls something, in a block of anything but the iterators of Ruby's own collections and of a relation, or of a mail or a job, which run later.

There is one exception for tests. A call written directly in a `test_…` method or a `test`, `it`, or `specify` block may pass an integer, float, string, or symbol literal that cannot answer the first method the body calls. For example, if `edit` starts by calling `fields.select`, the check can point to `edit(fields: 7)`. It checks the public methods and `method_missing` of the literal's class after boot and looks for later definitions in the source, including the test helpers. A call inside `assert_raises`, an expectation block, or a rescue stays out of this rule.

A caller that may pass `nil` to a body that does not take it, as `heading(Customer.find_by(id: 1))` does, says nothing against the other callers. The parameter then takes `nil` too, as `::Sigfactory::_Needs_name?`: the check says nothing of that call, though it raises where no customer is found, and `heading(order)` is still refused.

Where another of these is missing, the interface goes and the parameter is `untyped` again. So `sigfactory check` reports such calls, and no other line comes from an interface. The signatures are also checked by themselves, as plain `steep check` reads them, and a line that only this check gives takes the interface away.

`.sigfactory/results.json` lists each parameter under `interfaces`, with the methods it needs or the reason it has none. `sigfactory untyped` lists these parameters after the untyped ones, each on a line of its own with its interface and the reason no class is known, and `sigfactory stats` counts the calls on them on a line of their own (`interface only`), not as typed.

#### The class that Active Record takes

```ruby
class Basket
  def place(customer) = Order.create!(customer: customer, note: customer.email)
end
```

```rbs
def place: (::Customer customer) ?{ (?) -> untyped } -> (::Order & ::Order::_Unsaved)
```

Here the class is known. `Order` says `belongs_to :customer`, and its writer raises `ActiveRecord::AssociationTypeMismatch` for any value but a `Customer`, `nil`, and `false`, before it writes anything. `nil` and `false` have no `email`, so no call of `place` comes back with anything but a `Customer`, and `Basket.new.place(Coupon.new)` is refused with ``Cannot pass `Coupon` as `customer`: `Basket#place` needs a value of class `Customer` ``.

- The calls that count are `order.customer = value` and a `customer:` written in `new`, `create`, `create!`, `assign_attributes`, `update`, or `update!`, on every run of the body, as for a method. The same conditions hold for the callers.
- Only a `belongs_to` of one class counts. A polymorphic one takes any record, and a `has_one` may go through another association. A query such as `where(customer: value)` takes keys and lists too.
- The booted app says who answers `customer=`. The model and every model below it have to answer with the method that Active Record wrote for a `belongs_to` of that same class: a model below may declare `belongs_to :customer, class_name: "Coupon"`, and `composed_of :customer` puts a writer of its own in the place. A class below that only a text shows, such as one in a test, takes the class away too.
- No text of the app may name a class whose objects pass for others. The booted app lists the classes whose objects do not have Ruby's own `is_a?`, such as `ActiveSupport::Deprecation::DeprecatedObjectProxy`.
- The app has to hold the versions of the Rails methods between the call and the writer that sigfactory has checked, and none of its own code may stand between them: a `customer=` of the model's own, an `initialize`, a module that may bring one, or an `is_a?` that some class of the app defines.
- Where the body takes `nil` and `false`, as `def place(customer) = Order.create!(customer: customer)` does, the type is `(::Customer | false)?`. The `create!` in the RBS takes no `false`, so such a method gets the [overload for its body](#a-body-that-asks-for-more-on-some-ways) too. Where sigfactory knows every call and none passes `false`, the type is `::Customer?` and needs no overload.
- What the body needs beside the class, and the class's signature does not show, stands next to it: `(::Customer & ::Sigfactory::_Needs_shoe_size)`.
- Where a caller takes the class away, the interface of the methods that the body calls is asked about again.
- Such a parameter has a class, so its calls count as typed, and `sigfactory rbs` prints how many there are.

#### The type of the place it is handed on to

```ruby
class Signup
  def generate!(name:, email: nil) = Customer.create!(name: name, email: email)
end
```

```rbs
def generate!: (name: ::String, ?email: ::String?) ?{ (?) -> untyped } -> (::Customer & ::Customer::_Unsaved)
```

`generate!` does nothing with `name` but hand it on, so what `Customer.create!` takes for `name:` is what `generate!` takes. Such a parameter of an app gets the type of that place. This holds where the calls of `generate!` do not settle the type. Where the type of every value they pass is known, the parameter gets the union of those, and `generate!(name: 7)` as the only call is refused on the line of `create!`. The demand is another one than an interface's: a call without the methods of an interface raises, and `create!(name: :aki)` runs, because Active Record makes a String of the Symbol. `sigfactory check` refuses that call of `create!` all the same, and the type says no more of `generate!`. [A proof in Lean](../../verification/interface_parameters/HandedOn.lean) shows that the callers of the method then keep to the callee's signature exactly where the value is one that the callee takes, and that no wider type does it.

- Every read of the parameter has to be an argument of a call, whether positional or under a keyword, and nothing may write it. `name || "Guest"` counts as such a read: every value but `nil` and `false` arrives as it is, and these two are let through. A body that also calls a method on it, tests it, puts it in a string, a list, or a hash, or gives it back gets no such type, since the type says what the callers may pass and not what the body holds.
- Every run of the body has to hand it to a place of that type. Where the places take different types, the parameter gets the one that all the others take too, if there is one.
- The type is the checker's own word for the place, and for a method of a model, the union of what the overloads take that the call may fit. A place whose type is `untyped`, or holds a type variable, a proc, or a record, says nothing. A list or a hash may hold `untyped`: `Order.where(customer: x)` takes a Hash too, of anything.
- What a list, a hash, or a string holds may change on its way to the place, and it stays a list, a hash, or a string. So `::Array[::String]` is written only where nothing else runs ahead of the call, as in `def named(names) = Customer.where(name: names)`. In every other body it is `::Array[untyped]`, and `"paid"` is `::String`.
- A default has to be a literal of that type: `def generate!(name: nil)` hands `nil` to a place that takes none, so `name` stays `untyped`.
- A caller that passes a value of which no part is of that type is refused, as it is where it writes the value at the place: `Signup.new.generate!(name: 7)` gets ``Cannot pass `Integer` as `name`: `Signup#generate!` needs a value of type `String` ``, and `Customer.create!(name: 7)` gets `Customer.name takes String, not Integer.` The same holds for `:aki`, which Active Record would turn into a String.
- Any other caller that the checker refuses takes the type away and gets no line: one that may pass `nil`, one whose value has a type that may hold such a value, one in a test, and one whose exception the code around it takes.
- In a project that is no Rails app nothing gets one, since the callers of a gem are not there to show where a library's signature refuses a value that runs.
- `sigfactory rbs` prints how many there are, and `.sigfactory/results.json` gives the type with an `=` in front among what the parameter asks for.

#### A value that an instance variable keeps

```ruby
class EmailSettings
  def initialize(env) = @env = env
  def from_address = @env["MAILER_FROM_ADDRESS"].presence
end

class ReceiptMailer < ApplicationMailer
  def receipt(customer)
    @customer = customer
    mail(to: @customer.email)
  end
end
```

```rbs
def initialize: (::Sigfactory::_Needs_index env) -> void
def receipt: (::Sigfactory::_Needs_email customer) -> untyped
```

A read of the variable counts as a read of the parameter. There are three cases:

- **The run that keeps the value also asks it**, as `receipt` does. It may ask through an `attr_reader`, through a method that it calls on itself, or through an object that it makes for one call, as in `Import::Avatar.new(user).attach`. This is the same statement as every other interface: a call with a value that lacks the method never comes back.
- **No method of the class asks the variable for anything.** Then the parameter takes any value and gets the type of such a parameter: `top`, or the interface of the methods that every object answers, where a method calls one.
- **Only another method of the object asks**, as `from_address` does. `EmailSettings.new(nil)` raises nothing, so this says less: an object made with such a value has a public method that never comes back. The interface holds what every run of each public method calls. `sigfactory check` never reports a call for it: a caller that may pass another value takes the interface away. `sigfactory rbs` prints how many there are, and `.sigfactory/results.json` marks them with `kept`.

All of them need the write to be the only one that can reach the variable: in the class, in the classes above and below it, in the modules they mix in, by an attribute writer, and by a name that the code computes. Where a method other than `initialize` keeps the value, a read counts only until some other code has run, since that code may run the method again on the same object.

#### A body that asks for more on some ways

```ruby
def label(book)
  book.special? ? "#{book.title} by #{book.author}" : "#{book.title}"
end

def line(book, full: false)
  full ? "#{book.title} by #{book.author}" : "#{book.title}"
end
```

```rbs
def label: (::Sigfactory::_Needs_special_p_and_title book) ?{ (?) -> untyped } -> ::String
         | (untyped book) { (?) -> ::Sigfactory::for_the_body_alone } -> ::String
def line: (::Sigfactory::_Needs_title book, ?full: (false | nil)) ?{ (?) -> untyped } -> ::String
        | (::Sigfactory::_Needs_author_and_title book, ?full: untyped) ?{ (?) -> untyped } -> ::String
        | (untyped book, ?full: untyped) { (?) -> ::Sigfactory::for_the_body_alone } -> ::String
```

Every run of `label` asks for `special?` and `title`, so that is what a caller has to pass. Its body also calls `author`, which the interface does not hold, and a type cannot say on which way that is. The last overload is there for this reason. A type checker reads a body with the union of what all the overloads take, so `book` is untyped there, and it holds a caller to the first overload its arguments fit. `for_the_body_alone` is another name for `bot`, the type of what never returns: a call without a block never fits that overload, and neither does a block that returns a value the checker knows. A block whose value is untyped fits it, so nothing is said of `book` at such a call. Steep and scarp read it alike.

`line` needs the author only when `full` is true, and `full` is known at most calls. So `line(page)` takes a page with no author, and `line(page, full: true)` is refused: `` `Shelf#line` takes no such call: `book` has to be a value that answers `title`, and `author` too when `full` is true ``. A parameter counts as such a flag when:

- the body tests it by itself (`if full`, `full && ...`, `return unless full`), and its name never holds anything else in the method,
- it has no interface of its own, and it is not an optional positional parameter behind another optional one.

Where a call passes a flag that is neither `true` nor `false` to the checker, the value has to have what both ways need. If that refuses a call that may be right, the flag is left out and the parameter keeps what every way needs.

Where the body asks nothing of the parameter for one value of the flag, as in `book.author if full`, the overload for that value says `top`, or the methods that every object answers, where every read was followed. Where one was not, the overload says `untyped`, and the parameter is still counted as untyped. So is one with the overload for the body in a method that takes a block.

### Tests and other non-autoloaded code

A Ruby file the `Steepfile` checks that the autoloaders do not load (such as a test, or a file ignored by `autoload_lib(ignore: %w[ext])`) gets a skeleton read from source with Prism on every run. The facts do not store it, so editing a test never requires rebooting the app. To type check tests, add `test` to `Steepfile`:

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app", "test"
end
```

`sigfactory init` writes `check "app", "lib"` and leaves `test` to the app.

From source, sigfactory extracts what the text settles:

- Superclass and `include`/`extend` modules (resolved innermost-first through enclosing nesting, as Ruby does) and constants.
- Methods defined with `def`, `attr_reader`, `attr_writer`, `attr_accessor`, `alias`, `alias_method`, or Active Support's `delegate` (public unless `private: true`, regardless of surrounding visibility), with visibility and parameters.
- Classes, modules, and constants inside `ActiveSupport.on_load`, `Rails.application.config.to_prepare`, `Rails.application.reloader.to_prepare`, or `after_initialize` blocks (read as if written around the block; methods and macros in those blocks run on the framework's class and are not read).
- `Struct.new` and `Data.define` with literal members.
- Each method called on `tag` (such as `tag.lexxy_prompt`), emitted as an untyped method on Action View's tag builder unless already declared.

A class that autoloaders also load keeps the shape Ruby reported and gains only the methods and constants defined in source alone. A method defined differently in two files takes any arguments and is public. What the text does not settle is omitted: `define_method`, `def` inside a block or condition, classes inside other blocks, nested `class Admin::Report` inside another class/module, and `prepend`.

Rails runs `test`, `setup`, and `teardown` blocks with the test instance as self. Because Rails signatures give those blocks no self type, Steep would read assertions as class calls. When the app reopens or subclasses `ActiveSupport::TestCase`, sigfactory declares them in `sig/sigfactory/active_support/test_case.rbs`:

```rbs
class ::ActiveSupport::TestCase
  def self.test: (untyped name) ?{ () [self: instance] -> untyped } -> untyped
  def self.setup: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
  def self.teardown: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
  def regular: (?untyped name) ?{ (?) -> untyped } -> untyped
end
```

Block methods declared by the app's own signature files are left to those files. The example app's `test/` checks with no diagnostic, and a misspelled column in a test is reported just like in `app/`:

```
test/models/order_test.rb:16:29: [error] Order has no column staus. Did you mean status? (columns: id, customer_id, coupon_id, status, total, placed_at, note, created_at, updated_at)
```

RSpec runs the block of each example group (`describe`, `context`, and their `x` and `f` forms, with or without `RSpec.`) on a new class, and runs its examples, hooks, and `let` blocks with an instance of that class as self. In a checked file that the autoloaders do not load, sigfactory reads each group as a class of its own, `Sigfactory::Specs::<Path>L<line>`, which inherits from the group around it, or from `RSpec::Core::ExampleGroup` at the top. A `def` in the group, and the name of each `let`, `let!`, and `subject`, become untyped methods of that class, so a typo in a helper's name is reported where it is written. sigfactory writes the group's DSL on its singleton, with an instance of the group as the self of `it`, `before`, `let`, and the other example blocks, and adds `# @implements` to the line that opens the group's block, so Steep and scarp read the block as the class body. A group whose block is written with braces or has more after `do` on its line, a `shared_examples` block, and a group inside another block keep the self they had.
A module that `config.include` names alone in an `RSpec.configure` block at the top of a checked file, such as `config.include FactoryBot::Syntax::Methods`, is included in each outermost group, so every group answers its methods. A module that metadata chooses, such as `config.include Helpers, type: :feature`, is not, because it reaches only some groups.
rspec-core also mixes `RSpec::Matchers` and `RSpec::Mocks::ExampleMethods` into every group, unless the app expects or mocks with another framework. A boot in development usually does not load them. So sigfactory reads, without running them, the files that `test/test_helper.rb`, `spec/spec_helper.rb`, and `spec/rails_helper.rb` name to `require` with a literal string, and the ones those name to `require_relative` under `test/` or `spec/`. After every other fact is read, Reflect requires each such file that is a lib file of a gem in the app's bundle, such as `rspec/rails`, and describes the two modules, once they answer, as it describes any class outside the app, untyped. It never requires a file of the app, and never a file of Rails: `rails/test_help` keeps the test database's schema when it is required. The facts keep each file in `test_libraries`, with the helper that names it, the gem, why it was not required, or the class of the error where the require raised or exited. Each outermost group includes the modules, except where a checked file sets `config.expect_with` or `config.mock_with` to something other than `:rspec`. A class or module that the checked code names and that answers only once such a file is required, such as `Capybara::DSL` where `test/test_helper.rb` requires `capybara/rails` and includes it in `ActionDispatch::IntegrationTest`, is described the same way, in a Minitest test as in a spec. A predicate matcher such as `be_placed`, which RSpec answers through `method_missing`, is still reported.

**What stays noisy in tests.** Calls to undeclared helpers (such as `visit` or `assert_text` when the collection lacks signatures for the underlying library) produce missing-method diagnostics. Subclasses of `ActionDispatch::IntegrationTest`, `ActionDispatch::SystemTestCase`, and `ActionController::TestCase` answer route helpers. A test class whose superclass no signature declares is written without it, so its blocks run with the class as self. `sigfactory baseline` holds these so checks report only new issues.

### What the app declares wins

The app's own signature files are `.rbs` files under `sig/` outside `sig/sigfactory/`, including `sig/generated/` written by `rbs-inline`. sigfactory omits anything they declare: methods, attributes, aliases, constants, and superclasses—including on models.

```ruby
# app/services/payments/card_charge.rb
# rbs_inline: enabled

  #: () -> Money
  def amount = @order.total
```

After `bundle exec rbs-inline --output=sig/generated app`:

```
$ bundle exec sigfactory rbs
removed sig/sigfactory/payments/card_charge.rbs
```

Because `rbs-inline` declares every method in an enabled file, sigfactory's skeleton had nothing left to say. A handwritten `.rbs` file can declare a single method (e.g., `test/fixture/shop/sig/shipping_quote.rbs` declares `ShippingQuote#price`), and sigfactory omits only that method while keeping the rest. A class fully declared by the app gets no file from sigfactory.

sigfactory writes one file per class or module at the path matching its name (`Payments::CardCharge` -> `sig/sigfactory/payments/card_charge.rbs`, with a model's skeleton inside its model file), so changing one class touches one file and deleted classes have their files removed.

### Block self types, controller macros, and `belongs_to` defaults

- **Methods defined in a block.** Steep attributes a `def` inside a block to the enclosing class, whereas Ruby defines it on the block's receiver. sigfactory appends `# @implements` or `# @type self` comments at the end of the opening line in the text passed to the checker (never modifying files on disk, and never shifting lines or columns):
  - `X = Data.define(...) do`, `Struct.new`, `Class.new`, `Module.new` -> `# @implements ::X`
  - Concern `class_methods do` -> `# @implements ::Concern::ClassMethods`, with `# @type self: singleton(::Model)` on each `def` line (same `@type self` for `module ClassMethods`)
  - `ActiveSupport.on_load(:active_storage_blob) do` -> `# @implements ::ActiveStorage::Blob` when defining methods, or `# @type self: singleton(::ActiveStorage::Blob)` otherwise
  - `has_many :items do` -> `# @implements ::Model::ItemsAssociationExtension`, with `# @type self: ::Item::ActiveRecord_Associations_CollectionProxy & ::Model::ItemsAssociationExtension` on each `def` line when every extending association targets one model
  - `scope :latest, -> { ... } do` -> `# @type self: ::Model::ActiveRecord_Relation` on each `def` line
  - Instance callbacks (`before_action do`, `before_save do`, `rescue_from KeyError do`, `content_security_policy do |policy|`) -> `# @type self: ::Klass` (or `::ApplicationController & ::Concern` in a shared concern)
  - Blocks are left untouched when no signature declares the name, when the line already ends with a comment, or for endless `def` methods in association extensions. For scarp, sigfactory runs it in a temporary directory linking to the app's files and holding the modified ones.
- **Controller macro lambdas.** sigfactory gives each controller its own overloads for `rate_limit` (`by:`, `with:`), `protect_from_forgery` / `content_security_policy` / `allow_browser` (`if:`, `unless:`, `block:`), and `etag` so their lambdas and blocks receive the controller as self (with separate overloads for Symbol arguments).
- **`belongs_to` default lambdas.** sigfactory adds an overload for `belongs_to :account, default: -> { board.account }` whose `default:` lambda takes the model instance as self.
- **Private constants.** Constants hidden with `private_constant` are read from source and emitted as plain constants (RBS has no private constants), so code inside the class can reference them (though Steep will also allow external access that Ruby rejects).

### What Steep cannot follow

Some valid Ruby that skeletons describe accurately still draws diagnostics because Steep interprets it differently:

- A `def` inside an unmarked block (such as an endless `def` inside an association block) is attributed to the enclosing class.
- A lambda in a class body (such as a scope body) is typed with the class as self.
- Splats (`new(*values)`, `new(**hash)`) passed into required parameters are refused.

The example app shows one of these with an RBS collection of Rails:

```
app/models/concerns/labelled.rb:8:30: [error] Type `singleton(::ApplicationRecord)` does not have method `order`
```

## What sigfactory does with each feature

Each row is one family of Rails features: what sigfactory writes for it, and what stays untyped. Exact means that Steep refuses a wrong call and accepts a correct one.

| Feature | What sigfactory writes | Exact or untyped |
|---|---|---|
| Columns | a reader, a writer, `x?`, and the dirty-tracking methods of each column | exact. A JSON or serialized column, or a type sigfactory does not know, is untyped until `config/sigfactory.rb` declares it |
| Attributes with no column (`attribute`) | the same methods, and a keyword of `new`, `update`, and `assign_attributes` | exact. No query condition takes one |
| `alias_attribute` | the column's methods under the alias, and the alias in every condition, assignment, and column literal | exact |
| Query conditions (`where`, `find_by`, `exists?`, `rewhere`, `destroy_by`, `where.not`) | a keyword for each column and alias, with the types it takes | exact. Raw SQL, a nested condition, and a string key are untyped |
| `first`, `last`, `take` | on a model, a relation or a collection proxy | a record or nil without a count, an array of records with an integer count |
| `none` | on a model, a relation or a collection proxy | an empty relation of the same model |
| `find_signed` | on a model, a relation or a collection proxy | a record or nil. The signed id stays untyped |
| `first!`, `last!`, `take!` | without a count | one record or a raised error |
| `or` | another relation of the same model | a relation of that model |
| Column names (`order`, `pluck`, `pick`, `select`, `group`, `calculate`, `maximum`) | a symbol for each column and alias | exact. A string is not checked |
| Writes past the writers (`update_columns`, `update_column`, `increment!`, `toggle!`) | a keyword or a symbol for each column. `increment` and `toggle` take any attribute | exact for columns. In the unreleased version, `update_column` and `update_columns` also accept `touch:` on Rails 8.1 and later. Its value is `untyped` |
| `in_batches` (unreleased) | on a model, relation or association proxy | without a block, returns a `BatchEnumerator`. With a block, yields a relation of the model for each batch |
| `find_each`, `find_in_batches` (unreleased) | on a model, relation or association proxy | with a block, yields each record of the model (`find_each`) or an array of them for each batch (`find_in_batches`) and returns nil. Without a block, returns an `Enumerator` of what the block would take. Where the app defines either method again, it stays `untyped` |
| Associations | the reader, the writer, `build_x`, `create_x`, `x_ids`, and a symbol in `includes`, `joins`, `where.missing`, and `where.associated` | exact. A polymorphic association is untyped |
| Association extensions (`extend:` or a block) | the reader returns the proxy together with the modules | exact on the reader. A relation chained from it, such as by `where`, does not answer them, so Steep refuses that call |
| Enums | the predicates, the bang methods, the scopes, and the labels as the column's values | exact |
| Scopes | a class method of the model, its relation, and its proxy, and the methods of a scope's block through the interface `_Scope_<name>` | the arguments are untyped. A relation chained from the scope does not answer the block's methods, so Steep refuses that call |
| Methods Rails generates (`has_secure_password`, `has_secure_token`, `accepts_nested_attributes_for`, `delegated_type`, store accessors, attachments, and class methods such as `thread_mattr_accessor`'s) | each method with the parameters Ruby reports | the returns are untyped |
| `delegate_missing_to` | for an association to one model, each public method of that model that the record does not answer itself | the returns are untyped. Any other target declares nothing, and `sigfactory untyped` lists it |
| A model's class methods on a relation or a proxy | each public class method that the app's files give the model, and each one Rails defines for this model alone, such as `find_by_password_reset_token` for `has_secure_password` | untyped |
| A model with no table | the query methods | untyped, and `sigfactory untyped` lists it |
| Route helpers | each `_path` and `_url` helper, where Rails includes them and in a module that every class including it has them in, on `Rails.application.routes.url_helpers` itself, and in an integration test and a system test; `main_app` wherever Rails includes it, an engine's controller too, which answers the same helpers; `polymorphic_url` and `polymorphic_path`, with their `edit_` and `new_` forms, beside the `_url` helpers | the returns are `String`, the arguments untyped |
| A module a gem mixes into a Rails class the app stands on, such as `ActionController::Base` | the include or extend on that class, and the module's skeleton when no signature declares it | the module's methods untyped |
| Options set on `Rails.application.config`, such as `config.app_version = ...` | a reader and a writer of each on `Rails::Application::Configuration`, where the Rails signatures declare neither | untyped |
| Mailers | each action as a class method, and after `with` | the returns are the delivery together with `Mail::Message`, the arguments untyped |
| `CurrentAttributes` | each public instance method as a class method | untyped |
| The app's other classes and modules | a skeleton: the superclass, the mixins, the constants, and each method with its parameters | the shape is exact, every type untyped |
| `record[:name]` and `read_attribute` | nothing beyond the Rails signatures | untyped: a record loaded with a custom `select` answers names the schema does not have |
| Code the Steepfile checks and the autoloaders do not load, such as tests | a skeleton read from the source, and the blocks of `test`, `setup`, and `teardown` with the test as self | the shape is exact where the source settles it, every type untyped |
| Initializers, and files the app requires by hand that the Steepfile does not check | nothing | not read |

---

[Japanese](README.ja.md)
