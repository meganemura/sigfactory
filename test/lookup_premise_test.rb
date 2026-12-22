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

  def test_only_exact_forwarded_selectors_can_discharge_the_join_veto
    probe = lambda do |source, facts|
      texts = { "lib/box.rb" => source, "app/card.rb" => "def title = [name].compact_blank.join" }
      Sigfactory::Workspace.compact_join_exits(texts, lookup: facts)
    end
    assert_empty probe.call(Source, nil)
    assert_equal Set[["app/card.rb", 1, "title"]], probe.call(Source, evidence)
    assert_empty probe.call(Source.sub(":last", "other"), evidence)
    assert_empty probe.call(Source + "Array.send(:define_method, :join) { 7 }", evidence)
    assert_empty probe.call(Source + "Array.public_send(selector, :join)", evidence)
    assert_empty probe.call(Source + "Box.method(:pick)", evidence)
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_JOIN_SELECTOR"
  end

  def evidence
    method = Struct.new(:name, :singleton).new("hidden", false)
    space = Struct.new(:kind, :includes, :prepends, :generated_methods, :gem_methods, :defined_methods)
                  .new("module", [], [], [], [], [method])
    Struct.new(:read_from, :space) do
      def namespace(name) = (space if name == "Feature")
    end.new("app", space)
  end

  def reasons(source = Source, facts = evidence)
    texts = { "app/box.rb" => source }
    inventory = Tool.definitions(texts)
    Tool.reasons_for(Sigfactory::BoundedLookup.narrow(inventory, texts, facts))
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

  def test_closed_contracts_preserve_unrelated_late_mixins_and_target_collisions
    workspace = Sigfactory::Workspace.new(Dir.pwd, contracts: [])
    check = lambda do |text, facts|
      workspace.send(:answered_ahead, { "app/box.rb" => text }, %w[redirect_to], Set.new, instance: true, lookup: facts)
    end
    refute_empty check.call(Source, evidence) # The hook still installs a late mixin.
    boot = Source.sub("hook { |target| target.prepend Feature }", "target.prepend Feature")
    refute_empty check.call(boot, nil)
    assert_empty check.call(boot, evidence)
    refute_empty check.call(boot.sub(":first", "unknown"), evidence)
    refute_empty check.call(boot.sub("items.ready", "target.include(mod); items.ready"), evidence)
    refute_empty check.call(boot.sub("hidden", "redirect_to"), evidence)
    refute_empty check.call(boot + "class Other; def redirect_to = 3; end", evidence)
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_LOOKUP_CONTRACTS"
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
