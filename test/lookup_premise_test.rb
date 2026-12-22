# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/bounded_lookup"

class LookupPremiseTest < Minitest::Test
  Tool = Sigfactory::Redefined
  Source = <<~RUBY_SOURCE
    module Feature
      private
      def hidden = 9
    end
    hook { |target| target.prepend Feature }
    class Box
      def hidden = 1
      def unrelated = 2
      def self.pick(items, key, n)
        items.ready.public_send(key, n)
      end
    end
    Box.pick(xs, :first, 1)
    Box.pick(xs, :last, 2)
  RUBY_SOURCE

  def evidence
    method = Struct.new(:name, :singleton).new("hidden", false)
    space = Struct.new(:kind, :includes, :prepends, :generated_methods, :gem_methods, :defined_methods)
                  .new("module", [], [], [], [], [method])
    params = %w[items key n].map { Sigfactory::Facts::Parameter.new("req", _1) }
    pick = Sigfactory::Facts::Method.new(name: "pick", singleton: true, visibility: "public", parameters: params)
    box = Struct.new(:defined_methods, :generated_methods, :gem_methods, :extends).new([pick], [], [], [])
    Struct.new(:read_from, :space, :box) do
      def namespace(name) = { "Feature" => space, "Box" => box }[name]
    end.new("app", space, box)
  end

  def reasons(source = Source, facts = evidence, observed: skeleton)
    texts = { "app/box.rb" => source }
    inventory = Tool.definitions(texts)
    Tool.reasons_for(Sigfactory::BoundedLookup.narrow(inventory, texts, facts, observed: observed))
  end

  def skeleton
    one = Sigfactory::Parameters::Call.new(path: "app/box.rb", line: 13, name: "pick", kind: "typed",
      receiver: "const", receiver_type: "singleton(::Box)", reached: ["::Box.pick"],
      arguments: [["send", "untyped"], ["sym", "::Symbol"], ["int", "::Integer"]], keywords: {}, spread: nil)
    two = one.with(line: 14)
    [one, two]
  end

  def test_boot_must_confirm_the_source_selector_slot
    key = ["app/box.rb", 8]
    pick = evidence.box.defined_methods.first
    params = pick.parameters
    [[], [pick, pick], [pick.with(singleton: false)], [pick.with(visibility: "private")],
     [pick.with(parameters: params.take(2))], [pick.with(parameters: params.rotate)],
     [pick.with(parameters: [params.first, params[1].with(kind: "opt"), params.last])]].each do |methods|
      facts = evidence
      facts.box.defined_methods.replace(methods)
      assert reasons(Source, facts).key?(key), methods.inspect
    end
    facts = evidence
    facts.box.generated_methods << pick
    assert reasons(Source, facts).key?(key)
    assert reasons(Source + "Box = Other").key?(key)
    facts.box = nil
    assert reasons(Source, facts).key?(key)
  end

  def test_skeleton_calls_must_reach_the_exact_wrapper
    one, two = skeleton
    key = ["app/box.rb", 8]
    refute reasons(observed: [two, one]).key?(key)
    [[], [one, two.with(arguments: [])], [one, two.with(arguments: [["send", "untyped"]] * 3)], [one], [one, one], [one, two, two], [one, two.with(kind: "unknown")],
     [one, two.with(reached: ["::Other.pick"])], [one, two.with(receiver_type: "singleton(::Other)")],
     [one, two.with(path: "other.rb")], [one, two.with(spread: "splat")],
     [one, two.with(keywords: { "k" => "Integer" })]].each do |observed|
      assert reasons(observed: observed).key?(key), observed.inspect
    end
    shadow = Source + "class Other; def self.pick(x, k, n) = nil; end"
    assert reasons(shadow, observed: [one, two]).key?(key)
  end

  def test_unrelated_methods_can_be_considered_but_observed_private_names_still_collide
    assert Tool.places({ "app/box.rb" => Source }).key?(["app/box.rb", 8])
    refute reasons.key?(["app/box.rb", 8])
    assert reasons.key?(["app/box.rb", 7])
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_LOOKUP_PREMISE"
  end

  def test_selector_must_be_forwarded_once_and_all_seen_inputs_literal
    [Source.sub(":last", "other"), Source.sub(":first", ":define_method"),
     Source.sub("items.ready", "key = :eval; items.ready"), Source.sub("items.ready", "binding; items.ready"),
     Source.sub("items.ready", "items.ready.public_send(key, n); items.ready"),
     Source.sub(":first", "*args"), Source + "Box.send(:pick, xs, :eval, 2)",
     Source + "Box.method(:pick)", Source + "class << Box; alias indirect pick; end",
     Source + "items.map(&:pick)", Source.lines.take(12).join].each do |source|
      assert reasons(source).key?(["app/box.rb", 8]), source
    end
  end

  def test_computed_wrapper_access_keeps_the_unknown_selector
    [
      "Box.enum_for(chosen, xs, :drop, 1).each {}",
      "Box.to_enum(chosen, xs, :drop, 1).each {}",
      "Box.send(:enum_for, chosen, xs, :drop, 1).each {}",
      "Box.try(chosen, xs, :eval, 2)",
      "Box.try!(chosen, xs, :eval, 2)",
      "Box.send(:try, chosen, xs, :eval, 2)",
      "Box.public_method(chosen).call(xs, :eval, 2)",
      "Box.singleton_method(chosen).call(xs, :eval, 2)",
      "Box.__send__(:method, chosen).call(xs, :eval, 2)"
    ].each do |access|
      assert reasons(Source + access).key?(["app/box.rb", 8]), access
    end
    refute reasons(Source + "Box.method(:other)").key?(["app/box.rb", 8])
    refute reasons(Source + "Box.enum_for(:other)").key?(["app/box.rb", 8])
    refute reasons(Source + "Box.try(:other)").key?(["app/box.rb", 8])
  end

  def test_computed_symbol_proc_can_supply_an_unseen_selector
    receiver = Class.new do
      def self.pick(items, key, n) = items.public_send(key, n)
    end
    chosen = %w[pi ck].join.to_sym
    dispatch = ->(&action) { action.call(receiver, [1, 2], :drop, 1) }
    assert_equal [1], receiver.pick([1, 2], :first, 1)
    assert_equal [2], dispatch.call(&chosen)
    assert_equal [2], chosen.to_proc.call(receiver, [1, 2], :drop, 1)

    [
      "class Child < Box; def relay = super(&:send); end",
      "dispatch(&chosen)", "dispatch(&:send)", "dispatch(&:public_send)",
      "chosen.to_proc.call(Box, xs, :drop, 1)", ":__send__.to_proc",
      "def go(&b); b = chosen; dispatch(&b); end",
      "def go(&b); list.each { |b| dispatch(&b) }; end"
    ].each do |access|
      assert reasons(Source + access).key?(["app/box.rb", 8]), access
    end
    ["dispatch(&:size)", ":size.to_proc", "def go(&b); dispatch(&b); end"].each do |access|
      refute reasons(Source + access).key?(["app/box.rb", 8]), access
    end
  end

  def test_super_can_supply_an_unseen_selector
    ["super(items, :eval, n)", "super", "super()"].each do |body|
      override = "class Child < Box; def self.pick(items, key, n); #{body}; end; end"
      assert reasons(Source + override + "\nChild.pick(xs, :first, 1)").key?(["app/box.rb", 8]), body
    end
    refute reasons(Source + "class Child < Box; def self.other = super; end").key?(["app/box.rb", 8])
  end

  def test_literal_selectors_are_not_evidence_for_a_custom_implementation
    ["def first(n) = replacement", "def self.last(n) = replacement",
     "alias_method :first, :other", "def method_missing(...) = replacement",
     "def public_send(...) = replacement", "def self.prepend_features(target) = replacement"].each do |body|
      assert reasons(Source + "class Custom; #{body}; end").key?(["app/box.rb", 8]), body
    end
  end

  def test_boot_screen_only_applies_to_an_observed_constant_splat
    source = Source + "class Fields; attr_accessor *KEYS; end"
    assert reasons(source).key?(["app/box.rb", 8])
    facts = evidence
    space = facts.space
    field = space.defined_methods.first.class.new("title", false)
    fields = space.class.new("class", [], [], [], [], [field])
    facts.define_singleton_method(:namespace) { |name| name == "Fields" ? fields : super(name) }
    refute reasons(source, facts).key?(["app/box.rb", 8])
    assert reasons(source.sub("*KEYS", "*keys"), facts).key?(["app/box.rb", 8])
    fields.defined_methods << field.class.new("last", false)
    assert reasons(source, facts).key?(["app/box.rb", 8])
  end

  def test_deferred_prepend_cannot_use_a_stale_module_inventory
    owner = Module.new
    owner.const_set(:Feature, Module.new { def hidden = 9 })
    install = ->(target) { target.prepend(owner.const_get(:Feature)) }
    owner.send(:remove_const, :Feature)
    owner.const_set(:Feature, Module.new { def unrelated = 3 })
    target = Class.new { def unrelated = 2 }
    install.call(target)
    assert_equal 3, target.new.unrelated

    key = ["app/box.rb", 8]
    ["Feature = Another", "::Feature = Another", "Feature ||= Another",
     "Feature, Other = values", "Object.const_set(chosen, Another)",
     "Object.send(:remove_const, :Feature)", "Object.method(:const_set)"].each do |change|
      assert reasons(Source + change).key?(key), change
    end
    refute reasons(Source + "Other = Another").key?(key)
  end

  def test_missing_or_open_module_evidence_does_not_discharge_the_prepend
    %i[includes prepends generated_methods gem_methods].each do |field|
      facts = evidence
      facts.space.public_send(field) << "Other"
      assert reasons(Source, facts).key?(["app/box.rb", 8])
    end
    facts = evidence
    facts.space.defined_methods << Struct.new(:name, :singleton).new("prepended", true)
    assert reasons(Source, facts).key?(["app/box.rb", 8])
    facts = evidence
    facts.read_from = "text"
    assert reasons(Source, facts).key?(["app/box.rb", 8])
    assert reasons(Source.sub("prepend Feature", "prepend feature")).key?(["app/box.rb", 8])
    assert reasons(Source + "module Feature; def another = 1; end").key?(["app/box.rb", 8])
    assert reasons(Source + "class Box; def unrelated = 5; end").key?(["app/box.rb", 8])
  end
end
