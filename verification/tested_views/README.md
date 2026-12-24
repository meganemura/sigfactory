# `helper` in a helper spec

Attacks the contract that gives `helper` the type `Sigfactory::TestedView`, at b00629f65. `run.rb` puts each form into a shop copy of its own, runs the spec, and prints the class of the value beside the written type. 50 forms in `forms.rb`, 17 in `test_only_forms.rb`.

## Wrong by this rule

The class says which method answers each name. Three things in sight of the texts change that, and the type stays:

1. **A spec file makes `ApplicationHelper`** where the app has none, by `module ApplicationHelper` or `ApplicationHelper = Module.new { ... }`. RSpec extends the view with it, so it answers first: 7, typed `::String`.
2. **`ActionController::Base.helper(X)` in a support file**, with a name that Rails or the routes answer: `content_tag` and `order_path` give 7, typed `::ActiveSupport::SafeBuffer` and `::String`. `X` may have a name or be a `Module.new`. A name that a helper of the app has is right, since that one is nearer. Inside `class_eval`, `on_load`, or a reopened class the type goes.
3. **Only the test process is set so.** The facts come from another environment. `include_all_helpers = false` in `config/environments/test.rb`, or in an initializer under `Rails.env.test?`: of two helpers with one name the view has only the group's, and the type is the other one's. An initializer that gives the base a helper from outside the autoloaded folders under `Rails.env.test?`: `content_tag` gives 7.

Ways out: for 1 and 2, count a definition of `ApplicationHelper` in spec/ or test/, and any `helper`, `helper_method`, `clear_helpers`, or `include_all_helpers=` on another receiver there. For 3, ask the view in a child process of the test environment, or leave `helper` untyped where a text sets `include_all_helpers` or `helpers_path`, or gives a controller's base a helper, under a condition or in the file of an environment.

## Wrong for another reason

- A stub through `subject` (`subject { helper }`, `allow(subject)`), and one in a shared context of another file. The first rule about stubs is still open, and `TestedViews` reads the stub and the call in one file only.
- `if Rails.env.test?` around a def in a helper: the def is read as the boot left it.
- `assign(:zed, 7)` in a spec, read by a helper whose module writes `@zed = 's'`: `String | nil`. On main the helper's own result has that type.

## Held

Order of two and three helpers with one name, `ApplicationHelper` beside them, a helper with a route's or Rails' name; the view through `self.helper`, a local, an array, `@view`, `send`, `extend_object`, `_helpers`, a let, a subject; another `view_context`; `TestController` reopened; `ActionView::Base` with a module included or prepended; a prepended or reopened helper module; a def, a let, or a string-named let `helper` of the group; `helper_method` in a group; `described_class.define_method`.

Not tested, since the run raised: another controller, `public_send(:view)`.
