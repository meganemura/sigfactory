# frozen_string_literal: true

require "test_helper"
require "sigfactory/closed_world"
require "sigfactory/receivers"
require "sigfactory/workspace"

# ClosedWorld is the one entry the typing rules ask whether a method may be
# replaced, so it loads on its own and gives the defs Redefined reads.
class ClosedWorldTest < Minitest::Test
  def test_a_computed_call_can_pass_extra_positionals_to_a_forwarding_macro
    text = <<~'RUBY'
      class Basket
        def self.label(index, name, ...)
          class_eval("def fruit_#{name}; 1; end")
        end
        label(0, :apple)
        def self.run(operation)
          send(operation, 1, :pear, 2)
        end
      end
    RUBY
    basket = Module.new.tap { _1.module_eval(text) }.const_get(:Basket)
    basket.run(:label)
    assert_equal 1, basket.new.fruit_pear

    possible = ->(source) { Sigfactory::ClosedWorld.may_define?({ "app/basket.rb" => source }, "fruit_pear") }
    assert possible.(text)
    assert possible.(text.sub("...", "*rest"))
    refute possible.(text.sub(", ...", ""))
    refute possible.(text.sub("...", "**keywords"))
    refute possible.(text.sub(", :pear, 2", ""))
  end

  def test_a_nested_constant_can_shadow_an_outer_namespace
    shadow = ->(source) { Sigfactory::ClosedWorld.shadows_namespace?(source, "ActiveSupport") }
    [
      "module ActiveSupport; module ActiveSupport; end; end",
      "class ActiveSupport::TimeZone; module ActiveSupport; end; end",
      "module ActiveSupport::TimeZone::ActiveSupport; end",
      "ActiveSupport::TimeZone::ActiveSupport = Other",
      "scope.const_set(:ActiveSupport, Other)",
      "scope.const_set(key, Other)",
      "scope.public_send(:const_set, key, Other)",
      "scope.__send__(:send, :const_set, key, Other)",
      "scope.method(:const_set).call(key, Other)",
      "scope.method(:send).call(:const_set, key, Other)",
      "scope.public_send('const' + '_set', key, Other)",
      "scope.method('public_' + 'send').call(:const_set, key, Other)",
      "scope.method(:send).call(:method, :const_set).call(key, Other)",
      "Module.instance_method(:const_set).bind_call(scope, key, Other)",
      "scope.send(:autoload, key, path)",
      "scope.autoload(:ActiveSupport, path)",
      "stub_const(ActiveSupport::TimeZone, :ActiveSupport, Other)",
      "stub_const('ActiveSupport::TimeZone::ActiveSupport', Other)"
    ].each { |source| assert shadow.call(source), source }
    [
      "module ActiveSupport; class TestCase; end; end",
      "module ::ActiveSupport; end",
      "if defined?(ActiveSupport); module ActiveSupport; class TestCase; end; end; end",
      "module ActiveSupport::Concern; end",
      "ActiveSupport::TimeZone['UTC'].local(2024)",
      "puts 'ActiveSupport'",
      "stub_const(ActiveSupport::TimeZone, :Other, Other)",
      "scope.public_send(:const_set, :Other, ActiveSupport)",
      "scope.public_send(:const_get, key)",
      "scope.public_send('const' + '_get', key)",
      "scope.method(:send).call(:const_set, :Other, Other)",
      "scope.method(:send).call(:method, :const_set).call(:Other, Other)",
      "scope.method(:const_set).call(:Other, Other)",
      "Module.instance_method(:const_set).bind_call(scope, :Other, Other)",
      "scope.const_set(:Other, ActiveSupport)"
    ].each { |source| refute shadow.call(source), source }
  end

  def test_definition_footprints_respect_the_side_owner_and_selector_read
    where = ->(owners, side, names) { Sigfactory::Redefined::Definition.new("order.rb", 0, 1, owners, side, names, "def", true, true) }
    read = where.(["Cart", "Order"], false, ["total"])
    [where.(nil, nil, nil), where.(["Order"], false, [/\Atot/]), where.(["Cart"], nil, ["total"])].each do |write|
      assert Sigfactory::Redefined.same?(read, write)
    end
    [where.(["Invoice"], false, nil), where.(nil, true, nil), where.(nil, nil, [/\Aitem/]), where.([], nil, nil)].each do |write|
      refute Sigfactory::Redefined.same?(read, write)
    end
    assert Sigfactory::ClosedWorld.hits?(where.(["Invoice"], true, nil), "total")
    refute Sigfactory::ClosedWorld.gives?(where.(nil, nil, nil), "total")
  end

  def test_literal_parts_must_fit_a_mixer_or_an_indirect_call
    late = ->(call) { Sigfactory::ClosedWorld.late_mixins({ "test/a.rb" => "def hook(n, m) = A.#{call}" }) }
    ['public_send("#{n}_label=", m)', 'send(:"label_#{n}", m)'].each { assert_empty late.call(_1) }
    ['public_send("pre#{n}", m)', 'send("#{n}lude", m)', 'send("#{n}", m)',
     'send("s#{n}", :prepend, m)', 'send(n, m)'].each { refute_empty late.call(_1) }
  end

  def test_a_partial_send_can_still_define_another_body
    ['Order.define_method(:total) { nil }', 'Order.send("define_#{kind}", :total) { nil }',
     'Order.public_send("#{kind}_method", :total) { nil }'].each do |text|
      assert Sigfactory::ClosedWorld.may_define?({ "app/a.rb" => text }, "total"), text
    end
  end

  def test_an_unbound_method_can_run_on_an_object_without_the_module
    %w[Quoted ::Quoted Sales::Quoted ::Sales::Quoted].product(["instance_method", "public_instance_method", "send(:instance_method, :quote)", "public_send('public_instance_method', :quote)"], ["bind(self).call", "bind_call(self)"]).each do |owner, lookup, use|
      call = "#{owner}.#{lookup.include?("(") ? lookup : "#{lookup}(:quote)"}"
      assert_equal Set["Quoted"], Sigfactory::ClosedWorld.rebound("a.rb" => "#{call}.#{use}")
      assert_equal Set["Quoted"], Sigfactory::ClosedWorld.rebound("a.rb" => "def pick = #{call}", "b.rb" => "pick.#{use}")
      assert_empty Sigfactory::ClosedWorld.rebound("a.rb" => "#{call}.source_location")
    end
  end

  def test_a_method_can_be_taken_from_a_module_under_another_name
    defs = "module Quoted; def quote = total; end; module Plain; def title = 1; end"
    ["source = Quoted; source", "Other = Quoted; Other", "(Quoted)", "pick(Quoted)", "self"].product(
      ["instance_method(:quote)", "public_instance_method('quote')", "send(:instance_method, :quote)"],
      ["bind_call(self)", "bind(self).call"]
    ).each do |receiver, take, invoke|
      text = "#{receiver}.#{take}.#{invoke}"
      owners = Sigfactory::ClosedWorld.rebound("a.rb" => text, "b.rb" => defs)
      assert_includes owners, "Quoted", text
      refute_includes owners, "Plain", text
    end
  end

  def test_reader_helper_names_come_from_the_parameter_passed_to_define_method
    names = lambda do |source|
      text = <<~RUBY
        class Box
          def self.install(label, name)
            define_method(name) { label }
          end
          #{source}
        end
      RUBY
      root = Sigfactory::Trees.of(text).value
      Sigfactory::ClosedWorld.installed_readers(root, ["headers"]).fetch(text.index("define_method"))
    end
    ["install(1, :headers)", 'self.install(1, "head" "ers")', "send(:install, 1, :headers)",
     "install(*[1, :headers])", "send(*[:install, 1, :headers])", "method(:install).call(*[], 1, *[:headers])",
     "method(:install).to_proc.call(1, :headers)", "self.method(:install).call(1, :headers)",
     "method(:install).call(1, :headers)"].each { |source| assert_includes names.call(source), "headers", source }
    ["send(:install, :headers, :other)", "method(:install).call(:headers, :other)", "[:headers, :install].freeze",
     "install(*%i[headers other])", "send(*[:install, :headers], :other)",
     "class Spare; def self.install(*) = nil; end; Spare.method(:install).call(1, :headers)",
     "class Spare; def self.install(*) = nil; end; [[1, :headers]].each(&Spare.method(:install))",
     "install(:headers, :other)", "install(1, :other); :headers", "Other.install(1, :headers)",
     "install(1, :other); get '/', headers: {}"].each { |source| refute_includes names.call(source), "headers", source }
  end

  def test_both_the_module_and_method_name_can_come_from_locals
    defs = "module Quoted; def quote = total; end; module Plain; def title = 1; end"
    [":quote", "'quote'", "(:quote)", "name()", "true ? :quote : :other"].product(
      ["instance_method", "public_instance_method"], ["bind(self).call", "bind_call(self)"]
    ).each do |key, take, invoke|
      text = "source = Quoted; key = #{key}; source.#{take}(key).#{invoke}"
      owners = Sigfactory::ClosedWorld.rebound("a.rb" => text, "b.rb" => defs)
      assert_includes owners, "Quoted", text
      refute_includes owners, "Plain", text
    end
  end

  def test_another_file_can_supply_both_lookup_arguments
    defs = "module Quoted; def quote = total; end; module Plain; def title = 1; end"
    [":quote", "'quote'", "(:quote)", "%i[quote].first", "true ? :quote : :other"].product(
      ["instance_method", "public_instance_method"], ["bind(self).call", "bind_call(self)"]
    ).each do |key, take, invoke|
      text = "source, key = Pair.values; source.#{take}(key).#{invoke}"
      pair = "module Pair; def self.values = [Quoted, #{key}]; end"
      owners = Sigfactory::ClosedWorld.rebound("a.rb" => text, "b.rb" => defs, "c.rb" => pair)
      assert_includes owners, "Quoted", text
      refute_includes owners, "Plain", text
    end
  end

  def test_a_module_value_can_travel_with_a_computed_method_name
    defs = "module Quoted; def quote_total = total; end; module Plain; def title = 1; end; class A; include Plain; end"
    ["Quoted", "::Quoted", "Outer::Quoted", "Object.const_get(:Quoted)", "Object.const_get('Quoted')"].product(
      ["instance_method", "public_instance_method"], ["bind(self).call", "bind_call(self)"]
    ).each do |owner, take, invoke|
      pair = "module Pair; def self.values = [#{owner}, %w[quote total].join('_').to_sym]; end"
      text = "source, key = Pair.values; source.#{take}(key).#{invoke}"
      owners = Sigfactory::ClosedWorld.rebound("a.rb" => text, "b.rb" => defs, "c.rb" => pair)
      assert_includes owners, "Quoted", text
      refute_includes owners, "Plain", text
    end
  end

  def test_a_class_can_supply_the_module_or_its_name_can_be_assembled
    defs = "module Quoted; def quote_total = total; end; module Plain; def title = 1; end; class Order; include Quoted; end"
    ["Order.instance_method(key).owner", "Order.included_modules.first", "Order.ancestors[1]",
     "Object.const_get(%w[Qu oted].join)", "Object.const_get('Qu' + 'oted')"].product(
      ["%w[quote total].join('_').to_sym", "unknown"], ["bind(self).call", "bind_call(self)"]
    ).each do |owner, name, invoke|
      pair = "module Pair; def self.values; key = #{name}; [#{owner}, key]; end; end"
      text = "source, key = Pair.values; source.instance_method(key).#{invoke}"
      owners = Sigfactory::ClosedWorld.rebound("a.rb" => text, "b.rb" => defs, "c.rb" => pair)
      assert_includes owners, "Quoted", pair
      refute_includes owners, "Plain", pair
    end
  end

  def test_a_def_another_definition_may_replace_is_named_with_its_reason
    texts = { "lib/box.rb" => "class Box\n  def x = 1\n  define_method(:x) { 2 }\n  def y = 3\nend\n" }

    assert_equal({ ["lib/box.rb", 2] => "define_method at lib/box.rb:3 may replace it" }, Sigfactory::ClosedWorld.replaceable_defs(texts))
  end

  # among has the definitions of the other files too, and only the texts'
  # own defs are asked about.
  def test_a_definition_of_another_file_may_replace_a_def
    texts = { "lib/box.rb" => "class Box\n  def x = 1\nend\n" }
    others = { "script/late.rb" => "Box.define_method(:x) { 2 }\nclass Late\n  def y = 1\n  def y = 2\nend\n" }
    among = Sigfactory::Redefined.definitions(others.merge(texts))

    assert_equal({ ["lib/box.rb", 2] => "define_method at script/late.rb:1 may replace it" }, Sigfactory::ClosedWorld.replaceable_defs(texts, among:))
    assert_empty Sigfactory::ClosedWorld.replaceable_defs(texts)
  end

  def test_the_place_that_may_answer_private_for_ruby_is_named
    place = ->(text) { Sigfactory::ClosedWorld.directive({ "lib/box.rb" => "class Box\n#{text}\nend\n" }) }

    assert_nil place.("def x = 1\nprivate def y = 2")
    assert_nil place.("prepend Flags")
    assert_nil place.("def self.run(name) = load(\"script/\#{name}\")")
    assert_equal "lib/box.rb:2", place.("def self.private(*) = nil")
    assert_equal "lib/box.rb:3", place.("class << self\nalias module_function puts\nend")
    assert_nil place.("attr_accessor *NAMES\ndef private = 1\ndefine_method(:protected) { 1 }")
    # What a module answers for, an extend can bring to a class.
    ["module Side\nattr_accessor *NAMES\nend", "class Kind < Module\nattr_accessor *NAMES\nend", "class << self\nattr_accessor *NAMES\nend",
     "end\nclass Object\nattr_accessor *NAMES", "end\nclass Class\nattr_accessor *NAMES", "Flags.define_method(name) { }"].each { |text| refute_nil place.(text), text }
  end

  def test_a_plain_project_asks_it_for_the_calls_a_dynamic_definition_may_shadow
    texts = { "lib/box.rb" => "class Box\n  def x = 1\nend\n" }
    hierarchy = Sigfactory::Receivers.hierarchy(parents: {}, modules: Set.new, mixins: {})

    assert_instance_of Sigfactory::PlainShadows, Sigfactory::ClosedWorld.shadowed_calls(texts, hierarchy)
  end

  def test_instance_variable_set_defined_another_way_counts_as_a_redefinition
    own = "class Box\n  def reset = instance_variable_set(:@x, 1)\nend\n"
    ["def instance_variable_set(n, v) = nil", "define_method(:instance_variable_set) { |n, v| }", "alias_method :instance_variable_set, :fwd", "send(:define_method, name) { }"].each do |line|
      texts = { "lib/box.rb" => own, "lib/crate.rb" => "class Crate\n  def fwd(n, v) = nil\n  #{line}\nend\n" }

      assert Sigfactory::ClosedWorld.may_define?(texts, "instance_variable_set"), line
      names, = Sigfactory::Workspace.variable_sets(texts)
      assert_includes names.keys, "@x", line
    end
    refute Sigfactory::ClosedWorld.may_define?({ "lib/box.rb" => own }, "instance_variable_set")
  end

# What a class body mixes in, Reflect reads at boot. A mixin that runs
# later, in a def or a block that is not run at boot, may put any name
# ahead of a library method, and so may a send there that may be a mixer.
def test_a_mixin_that_may_run_after_the_boot_may_answer_ahead_of_a_library_method
  late = ->(body) { Sigfactory::ClosedWorld.late_mixins({ "app/a.rb" => body }) }
  ["class A\n  def hook = self.class.include(Extra)\nend\n",
   "class A\n  def hook(c) = c.prepend(Extra)\nend\n",
   "class A\n  def hook = extend(Extra)\nend\n",
   "class A\n  def hook(m) = self.class.send(:include, m)\nend\n",
   "class A\n  def hook(n, m) = self.class.send(n, m)\nend\n",
   "class A\n  def hook = self.class.method(:include).call(Extra)\nend\n",
   "later { A.include(Extra) }\n",
   "Rails.application.config.to_prepare do\n  queue.later { A.include(Extra) }\nend\n"].each do |body|
    refute_empty late.(body), body
    assert Sigfactory::ClosedWorld.may_answer_ahead?({ "app/a.rb" => body }, "redirect_to"), body
  end
  # A caller that reads the module elsewhere leaves out a mixin of that one
  # alone, and only where a constant names it.
  { "Extra" => true, "Other, Extra" => false, "extra" => false, "Module.new { def go = nil }" => false }.each do |given, out|
    texts = { "app/a.rb" => "later { |a| a.include(#{given}) }\n" }
    assert_equal out, Sigfactory::ClosedWorld.late_mixins(texts) { _1 == "Extra" }.empty?, given
  end
  # A class body runs at boot, so none of its mixins is late, though a
  # prepend of a module the texts do not show may still define the name.
  assert_empty late.("class A\n  prepend(some_module)\nend\n")
  ["class A\n  include Extra\n  extend self\nend\n",
   "Rails.application.config.to_prepare do\n  A.include(Extra)\n  A.class_eval { include Extra }\n  [A, B].each { _1.include(Extra) }\nend\n",
   "module Search\n  def self.[](*cols) = Module.new { extend Concern\n include Extra }\nend\n",
   "class A\n  def show = send(name)\nend\n"].each do |body|
    assert_empty late.(body), body
    refute Sigfactory::ClosedWorld.may_answer_ahead?({ "app/a.rb" => body }, "redirect_to"), body
  end
  assert Sigfactory::ClosedWorld.may_answer_ahead?({ "app/a.rb" => "class A\n  def redirect_to(*) = nil\nend\n" }, "redirect_to")
end

# In a spec file, a group block is the body of a new example group class
# and an example or hook block runs on an example, so a mixer with no
# receiver there mixes into no class of the app: it is the group's own
# mixin or RSpec's include matcher. A mixer handed only literals that
# are never modules mixes in nothing. A receiver, or a file outside the
# specs, still counts.
def test_rspec_blocks_and_literal_arguments_mix_into_no_class_of_the_app
  late = ->(path, body) { Sigfactory::ClosedWorld.late_mixins({ path => body }) }
  spec = "RSpec.describe Story do\n  include ActiveJob::TestHelper\n  context \"x\" do\n    it { expect(list).to include(story) }\n    before { [1].each { include(helper) } }\n  end\nend\n"
  assert_empty late.("spec/models/story_spec.rb", spec)
  refute_empty late.("app/models/story.rb", spec)
  refute_empty late.("spec/models/story_spec.rb", "RSpec.describe Story do\n  it { Story.include(Extra) }\nend\n")
  # A matcher is a value. As a statement of a block it is Ruby's own.
  assert_empty late.("spec/a_spec.rb", "def has(all) = expect(names).to(include(all).and(include(\"b\")))\n")
  ["Class.new(Story) { include Loud }", "Story.class_eval { include Loud }"].each { |code| refute_empty late.("spec/a_spec.rb", "RSpec.describe Story do\n  it { #{code} }\nend\n"), code }
  assert_empty late.("app/a.rb", "class A\n  def hook = include(\"text\", :sym, [1])\nend\n")
  refute_empty late.("app/a.rb", "class A\n  def hook(m) = include(\"text\", m)\nend\n")
end

  def test_the_rules_read_one_list_of_each_kind_of_runner
    assert_same Sigfactory::ClosedWorld::SENDS, Sigfactory::Redefined::SENDS
    assert_same Sigfactory::ClosedWorld::SENDS, Sigfactory::PlainShadows::SENDS
    assert_same Sigfactory::ClosedWorld::METHOD_OBJECTS, Sigfactory::PlainShadows::REFLECTS
    assert_includes Sigfactory::ClosedWorld::METHOD_OBJECTS, :public_instance_method
  end

  # Each method-object call raises without the name it holds, so a call
  # with no argument hands out no callable (ClosedWorld.method_object?).
  def test_a_method_object_call_with_no_argument_raises
    refute Sigfactory::ClosedWorld.method_object?([])
    Sigfactory::ClosedWorld::METHOD_OBJECTS.each do |name|
      [Module.new, Class.new, Object.new].each do |object|
        next unless object.respond_to?(name, true)

        assert_raises(ArgumentError, "#{name} on #{object.class}") { object.__send__(name) }
      end
    end
  end

  # A reader named method on another object, called with no argument,
  # makes no call an alias of a definer.
  # A `delegate` line in the body of a class that the app booted with made
  # a method of that class then. Any other line that spells the name may
  # write it.
  def test_a_name_that_a_class_hands_on_is_no_later_body
    spelled = ->(text) { Sigfactory::ClosedWorld.spelled({ "app/a.rb" => text }, "tag", held: Set["Card", "Shop::Card"]) }
    {
      'object.send(:"t\x61g")' => "app/a.rb:1",
      'object.send("Shop::t" "ag")' => "app/a.rb:1",
      'object.send("t" "a" "g")' => "app/a.rb:1",
      'object.send("t#{"ag"}")' => "app/a.rb:1",
      'object.send("t" "ags")' => nil,
      'object.send("t#{suffix}")' => nil,
      "class Card\n  delegate :tag, :link_to, to: :context\nend" => nil,
      "class Shop::Card\n  delegate :tag, to: :context, allow_nil: true\nend" => nil,
      "module Shop\n  class Card\n    delegate :tag, to: :context\n  end\nend" => nil,
      "class Late\n  delegate :tag, to: :context\nend" => "app/a.rb:2",
      "class Card\n  delegate :tag, to: :context\n  delegate :div, to: :tag\nend" => "app/a.rb:3",
      "class Card\n  delegate(*%i[tag], to: :context)\nend" => "app/a.rb:2",
      "class Card\n  delegate :tag, to: :context, &setup\nend" => "app/a.rb:2",
      "class Card\n  delegate(:tag, to: :context) { 1 }\nend" => "app/a.rb:2",
      "class Card\n  included do\n    delegate :tag, to: :context\n  end\nend" => "app/a.rb:3",
      "class Card\n  def self.go = delegate(:tag, to: :context)\nend" => "app/a.rb:2",
      "class Card\n  Page.delegate :tag, to: :context\nend" => "app/a.rb:2",
      "class Card\n  delegate :tag\nend" => "app/a.rb:2",
      "define_method(:tag) { 7 }" => "app/a.rb:1"
    }.each { |text, place| place.nil? ? assert_nil(spelled.(text), text) : assert_equal(place, spelled.(text), text) }
  end

  def test_an_apps_own_delegate_is_seen
    own = ->(texts) { Sigfactory::ClosedWorld.own_delegate?(texts, Sigfactory::Redefined.definitions(texts)) }
    ["class Module\n  def delegate(*) = nil\nend", "Module.define_method(:delegate) { |*| }", "class Module\n  alias delegate hand_on\nend", "Module.send(:undef_method, \"delegate\")"].each do |text|
      assert own.({ "config/a.rb" => text }), text
    end
    refute own.({ "app/a.rb" => "require \"delegate\"\nclass Card\n  delegate :tag, to: :context\nend", "Steepfile" => "target :app do\n  library \"delegate\"\nend" })
    # A `library` of another file may be the app's own.
    assert own.({ "app/a.rb" => "library \"delegate\"" })
  end

  def test_a_reader_named_method_leaves_the_other_defs_closed
    texts = { "lib/box.rb" => "class Box\n  def title = \"t\"\n  def verb(request) = request.method\n  alias_method :label, :title\nend\n" }
    assert_empty Sigfactory::ClosedWorld.replaceable_defs(texts)
    texts = { "lib/box.rb" => "class Box\n  def title = \"t\"\n  def verb(request, name) = request.method(name)\n  alias_method :label, :title\nend\n" }
    refute_empty Sigfactory::ClosedWorld.replaceable_defs(texts)
  end

  # A writer that attr_writer or attr_accessor makes outside the class's
  # own statement, or under a name that the text does not say, writes the
  # variable from any call.
  def test_a_writer_that_no_outline_shows_writes_its_variable
    facts = Shop.facts
    made = ->(text, ran: false) { Sigfactory::Workspace.made_writers({ "lib/q.rb" => text }, [["::Q", "@size"]], facts, ->(_) { ran }) }
    assert_equal [{}, nil, { ["::Q", "@note"] => "lib/q.rb:1" }], made.("Q.attr_writer :note, :size")
    assert_equal [{}, nil, { ["::Q", nil] => "lib/q.rb:2" }], made.("class Q\n  attr_accessor(*LIST)\nend")
    assert_equal [{}, nil, { ["::Q", nil] => "lib/q.rb:2" }], made.("class Q\n  LIST.each { attr_writer \"a_\#{_1}\" }\nend")
    assert_equal [{ "@note" => "lib/q.rb:1" }, nil, {}], made.("def go(q) = q.attr_writer(:note)")
    assert_equal [{}, "lib/q.rb:1", {}], made.("def go(q, name) = q.attr_writer(name)")
    [["class Q\n  attr_reader(*LIST)\nend"], ["class Q\n  class << self\n    attr_accessor(*LIST)\n  end\nend"], ["class Q\n  attr_accessor(*LIST)\nend", { ran: true }]].each { |text, rest| assert_equal [{}, nil, {}], made.(text, **rest.to_h), text }

    row = Sigfactory::Results::Variable.new(owner: "::Q", name: "@note", type: "::Integer", reason: nil)
    written = Sigfactory::Workspace.set_writes([row], made.("class Q\n  attr_accessor(*LIST)\nend"), by: "the writer that a call makes").fetch(0)
    assert_equal [nil, "the writer that a call makes at lib/q.rb:2 writes @note on an object the checker does not follow, so sigfactory leaves it untyped"], [written.type, written.reason]
  end

  def test_a_forwarded_setter_invalidates_an_inferred_integer
    box = Class.new do
      def initialize = @item = 1
      def poke(...) = public_send(...)
    end.new
    box.poke(:instance_variable_set, :@item, "s")
    assert_equal "s", box.instance_variable_get(:@item)
    sets = Sigfactory::Workspace.variable_sets({ "lib/q.rb" => "class Q; def poke(...) = public_send(...); end" })
    row = Sigfactory::Results::Variable.new("::Q", "@item", "::Integer", nil)
    decision = Sigfactory::Workspace.set_writes([row], sets).fetch(0)
    assert_nil decision.type
    assert_match(/may write any instance variable/, decision.reason)
  end

  # Each variable that would have a type counts at the call that holds it
  # back, and one that had none keeps its own reason.
  def test_a_call_that_holds_every_variable_back_is_one_root
    variables = [Sigfactory::Results::Variable.new("::Box", "@item", "::Integer", nil), Sigfactory::Results::Variable.new("::Box", "@lid", nil, "never written")]
    held = Sigfactory::Workspace.held_by(Sigfactory::Workspace.set_writes(variables, [{}, "lib/tasks/box.rake:3", {}]))
    assert_equal({ ["Box", "@item"] => "lib/tasks/box.rake:3" }, held)
    queries = %w[@item @item @lid].map do |name|
      Sigfactory::Query.new("app/box.rb", 1, 0, "size", "untyped", name, Sigfactory::Origin.new("instance_variable", name, "::Box", [], []))
    end
    assert_equal [["lib/tasks/box.rake:3", 2, "a call there may write any instance variable by a name the text does not give, which holds back 1 instance variable"],
                  ["Box @lid", 1, "Box declares no type for @lid"]],
                 Sigfactory::Unchecked.roots(queries, held).map { [_1.root, _1.count, _1.reason] }
  end

  def test_forwarded_arguments_can_write_an_unseen_variable
    ["public_send(...)", "send(name, ...)", "other.__send__(...)", "send(*xs)"].each do |call|
      source = "def go(name, ...) = #{call}"
      assert Prism.parse(source).success?, call
      assert_equal [[nil, 1]], Sigfactory::Outline.variable_sets(source), call
    end
    assert_empty Sigfactory::Outline.variable_sets("def go(...) = public_send(:size, ...)")
    # A method object of a macro makes a writer of a name it is given later.
    assert_equal [[nil, 1]], Sigfactory::Outline.variable_sets("Box.method(:attr_writer).call(:limit)")
    assert_equal [[nil, 1]], Sigfactory::Outline.variable_sets("[:limit].each(&Box.method(:class_attribute))")
    assert_empty Sigfactory::Outline.variable_sets("[:limit].each(&Box.method(:attr_reader))")
    assert_equal [["@x", 1]], Sigfactory::Outline.variable_sets("def go(...) = send(:instance_variable_set, :@x, ...)")
  end

  # A call that keeps a name may send it later.
  def test_a_name_that_a_call_keeps_can_write_an_unseen_variable
    ["enum_for(:instance_variable_set, :@x, 1)", "to_enum(:instance_variable_set, :@x, 1)"].each { assert_equal [["@x", 1]], Sigfactory::Outline.variable_sets(_1), _1 }
    ["later(:instance_variable_set, :@x, 1)", "later(:send, name, :@x, 1)", "enum_for(:send, name, :@x, 1)", "enum_for(name, :@x, 1)"].each do |call|
      assert_equal [[nil, 1]], Sigfactory::Outline.variable_sets(call).uniq, call
    end
    # A list of names, one of which Ruby has a use for.
    ["later(:method, name)", "later(:method, :instance_variable_set, :@x)", "later(:send, :method, :class_eval, code)", "later(:send, :attr_writer, :x)", "later(:method, *names)", "later(:eval, :x)"].each do |call|
      assert_equal [[nil, 1]], Sigfactory::Outline.variable_sets(call).uniq, call
    end
    ["enum_for(:each_pair, 1)", "respond_to?(:instance_variable_set)", "label(:send)", "params.permit(:method, :amount)", "permit(:method, :send, :total)"].each { assert_empty Sigfactory::Outline.variable_sets(_1), _1 }
  end

  # A call and a &:name of a kept name define nothing, so an app that
  # freezes its lists keeps the types of destroy.
  def test_a_kept_name_counts_where_a_text_may_define_it
    found = lambda do |text|
      texts = { "app/box.rb" => text }
      Sigfactory::ClosedWorld.defined_names(Sigfactory::Redefined.definitions(texts), texts, %w[is_a? run_callbacks]).keys
    end
    assert_equal ["is_a?"], found.("class Box\n  def is_a?(_) = true\nend\n")
    assert_equal ["run_callbacks"], found.("Box.define_method(:run_callbacks) { |*| 1 }\n")
    assert_equal ["run_callbacks"], found.("class Box\n  %w[run_callbacks].each { |name| define_method(name) { 1 } }\nend\n")
    assert_equal ["is_a?"], found.("Box.class_eval \"def is_a?(_) = true\"\n")
    assert_empty found.("class Box\n  def run = run_callbacks(:save) { is_a?(Box) }\n  def self.make(name) = define_method(name) { 1 }\nend\n")
  end

  # A block that a literal's own core iterator yields to writes on the
  # caller's self; any other block may run with another self.
  def test_a_core_iterator_block_on_a_literal_writes_on_self
    box = ->(body) { "class Box\n  def run\n    #{body}\n  end\nend\n" }
    sets = ->(texts) { Sigfactory::Workspace.variable_sets(texts).first.keys }
    ["[1, 2].each { |n| @x = n }", "(1..3).each { @x = 1 }", "3.times { @x = 1 }", "{a: 1}.each_pair { @x = 1 }"].each do |body|
      refute_includes sets.({ "lib/box.rb" => box.(body) }), "@x", body
    end
    {
      "a receiver that is no literal" => { "lib/box.rb" => box.("list.each { @x = 1 }") },
      "an iterator of Enumerable" => { "lib/box.rb" => box.("[1].each_slice(1) { @x = 1 }") },
      "instance_exec on a literal" => { "lib/box.rb" => box.("[1].instance_exec { @x = 1 }") },
      "a block inside the block" => { "lib/box.rb" => box.("[1].each { run_later { @x = 1 } }") },
      "a def of the iterator" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/array.rb" => "class Array\n  def each = nil\nend\n" },
      "a prepend on the class" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/m.rb" => "module M\n  def each = nil\nend\nArray.prepend(M)\n" },
      "a prepend on a receiver the text does not settle" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/m.rb" => "hook { |k| k.prepend(Other) }\n" },
      "a definer of any name" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/m.rb" => "def make(k, n) = k.define_method(n) { }\n" },
      "a refinement of the class" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/r.rb" => "module R\n  refine Array do\n    def each = nil\n  end\nend\n" },
      "a refinement the texts do not show" => { "lib/box.rb" => "using Lib::Ext\n" + box.("[1].each { @x = 1 }") }
    }.each do |label, texts|
      assert_includes sets.(texts), "@x", label
    end
  end

  # Each module that goes in later, with what the text shows it goes into.
  def test_what_a_module_mixed_in_later_goes_into
    { "class Low\n  include Loud\nend\n" => [%w[Low Loud]], "class Low\n  class << self\n    include Loud\n  end\nend\n" => [%w[Low Loud]],
      "class Low\n  def go = self.class.include(Loud)\n  def self.gone = include(Loud)\nend\n" => [[nil, "Loud"]], "Shop::Low.prepend(Loud)\n" => [%w[Low Loud]],
      "Low.class_eval { include Loud }\n" => [[nil, "Loud"]], "Loud.extend_object(Low)\n" => [[nil, "Loud"]], "Loud.send(:extend_object, Low)\n" => [[nil, "Loud"]], "Low.send(:include, Loud)\n" => [%w[Low Loud]],
      "Shop::Low.singleton_class.prepend(Loud)\n" => [%w[Low Loud]], "Low.new.singleton_class.prepend(Loud)\n" => [[nil, "Loud"]], "Object.singleton_class.include(Loud)\n" => [[nil, "Loud"]],
      "singleton_class.include(Loud)\n" => [[nil, "Loud"]], "Object.extend(Loud)\n" => [[nil, "Loud"]], "class Object\n  class << self\n    include Loud\n  end\nend\n" => [[nil, "Loud"]], "include Loud\n" => [%w[Object Loud]], "Other = Low\nOther.include(Loud)\n" => [[nil, "Loud"]], "class Low\n  def self.go(any) = include(any)\nend\n" => nil }.each do |text, wanted|
      boot = Sigfactory::ClosedWorld.boot({ "lib/late.rb" => text }, {}, [])
      assert_equal [wanted], [Sigfactory::ClosedWorld.mixins_later({ "lib/late.rb" => text }, ran: Set.new, held: Set["Low", "Object"], boot: boot)&.uniq], text
    end
  end

  # A module that the text makes in one place says nothing of the next block.
  def test_a_block_beside_a_made_module_is_read_by_itself
    text = "class Low\n  def self.go = [1].each { include(Loud) }\n  MADE = Module.new { def one = 1 }\nend\n"
    boot = Sigfactory::ClosedWorld.boot({ "lib/late.rb" => text }, {}, [])
    assert_equal [[nil, "Loud"]], Sigfactory::ClosedWorld.mixins_later({ "lib/late.rb" => text }, ran: Set["lib/late.rb"], held: Set["Low"], boot: boot)&.uniq
  end

  # A module that no name in the text stands for, where the caller asks what it goes into.
  def test_what_a_module_with_no_name_goes_into
    { "class Low\n  include Retry.new(limit: 6)\nend\n" => [%w[Low *]], "class Low\n  def self.go(any) = include(any)\nend\n" => [[nil, "*"]],
      "Low.include(Module.new { def to_str = name })\n" => [%w[Low *]], "Other = Low\nOther.include(Retry.new)\n" => [[nil, "*"]],
      "Loud.method(:extend_object)\n" => [[nil, "*"]], "Low.method(:include).unbind.bind(Other).call(Loud)\n" => [[nil, "*"]], "Module.instance_method(:include).bind_call(Low, Loud)\n" => [[nil, "*"]] }.each do |text, wanted|
      boot = Sigfactory::ClosedWorld.boot({ "lib/late.rb" => text }, {}, [])
      asked = ->(**more) { Sigfactory::ClosedWorld.mixins_later({ "lib/late.rb" => text }, ran: Set.new, held: Set["Low", "Object"], boot: boot, **more) }
      assert_equal [wanted, nil], [asked.(unnamed: true)&.uniq, asked.()], text
    end
  end

  # What a line of `RSpec.configure` mixes in goes into the classes that RSpec
  # makes of its groups, where the text shows that RSpec runs that very line.
  def test_what_the_configuration_of_rspec_mixes_in
    groups = Sigfactory::ClosedWorld::GROUPS
    given = lambda do |text, more = {}|
      texts = { "spec/late.rb" => text, **more }
      Sigfactory::ClosedWorld.mixins_later(texts, ran: Set.new, held: Set["Low"], boot: Sigfactory::ClosedWorld.boot(texts, {}, []))&.uniq
    end
    configure = ->(body) { "RSpec.configure do |config|\n  #{body}\nend\n" }
    ["config.include Shop::Loud", "config.include Loud, type: :request", "config.prepend(Loud)", "config.include(Loud); config.fail_fast = true", "%i[request system].each { |type| config.include Loud, type: type }", "config.include Loud if ENV[\"CI\"]", "config.before { config.include Loud }"].each do |body|
      assert_equal [[groups, "Loud"]], given.(configure.(body)), body
    end
    assert_equal [[groups, "Loud"]], given.("::RSpec.configure { |c| c.include Loud }\n")
    ["Low.include Loud; config.include Loud", "config = Low; config.include Loud", "list.each { |config| config.include Loud }", "config.include Loud if (config = Low)", "other.include Loud", "config.extend Loud, :js", "[Low].each { |config| config.include Loud }", "list.each { |one| one.include Loud }"].each do |body|
      refute_equal [[groups, "Loud"]], given.(configure.(body)), body
    end
    ["Shop.configure { |config| config.include Loud }\n", "module Shop\n  RSpec.configure { |config| config.include Loud }\nend\n", "RSpec.configure { |list, config| config.include Loud }\n",
     "RSpec = Low\nRSpec.configure { |config| config.include Loud }\n"].each { |text| assert_equal [[nil, "Loud"]], given.(text), text }
    assert_equal [[nil, "Loud"]], given.(configure.("config.include Loud"), { "lib/r.rb" => "module RSpec\n  def self.configure = yield(Low)\nend\n" })
    assert_equal [[groups, "Loud"]], given.(configure.("config.include Loud"), { "lib/r.rb" => "module RSpec::Tools\n  def self.told = 1\nend\n" })
  end

  def test_the_classes_that_a_text_joins_to_others
    text = "class Low < Other\nend\nclass Own\n  def one = 1\nend\nclass Script\n  include Loud\nend\nShop::Late.extend(Loud)\n"
    assert_equal Set["Low", "Script", "Late"], Sigfactory::ClosedWorld.joined({ "lib/late.rb" => text })
  end

  def test_the_modules_that_a_relation_is_given
    { "has_many :a, extend: Shop::Loud" => ["Loud"], "has_many :a, extend: [Loud, Odd]" => %w[Loud Odd], "scope :a, -> { extending(Loud) }" => ["Loud"],
      "def a(any) = all.extending(any)" => [nil], "class A\n  extend Loud\nend" => [] }.each do |text, wanted|
      assert_equal wanted, Sigfactory::ClosedWorld.extending({ "app/models/a.rb" => text }), text
    end
  end

  def test_super_can_forward_zero_or_many_arguments_to_a_macro
    source = <<~'RUBY'
      class Basket
        def self.label(index, name)
          class_eval("def fruit_#{name}; 1; end")
        end
        label(0, :apple)
      end

      class Box < Basket
        def self.install(suffix, ...)
          define_singleton_method("la#{suffix}") { super(...) }
        end
      end
    RUBY
    ["...", "1, ...", "1, :pear, ..."].zip([[1, :pear], [:pear], []]).each do |given, forwarded|
      text = source.sub("super(...)", "super(#{given})")
      box = Module.new.tap { _1.module_eval(text) }.const_get(:Box)
      item = box.new
      refute_respond_to item, :fruit_pear
      box.install(:bel, *forwarded)
      box.label
      assert_equal 1, item.fruit_pear
      assert Sigfactory::ClosedWorld.may_define?({ "app/basket.rb" => text }, "fruit_pear"), given
    end
    # With a forwarding-only installer, bare super can pass the original
    # installer arguments on Ruby 3.4. Do not assume it always raises.
    bare = source.sub("install(suffix, ...)", "install(...); suffix = :bel").sub("super(...)", "super")
    assert Sigfactory::ClosedWorld.may_define?({ "app/basket.rb" => bare }, "fruit_pear")
    fixed = source.sub("super(...)", "super(1)")
    refute Sigfactory::ClosedWorld.may_define?({ "app/basket.rb" => fixed }, "fruit_pear")
  end
end
