# frozen_string_literal: true

require "test_helper"

# Which class methods of the app's own the calls may give the types of
# their parameters (Writer#own_publics), and why one stays open.
class OwnPublicsTest < Minitest::Test
  Facts = Sigfactory::Facts

  def method_fact(name, visibility) = Facts::Method.new(name: name, singleton: true, visibility: visibility, parameters: [Facts::Parameter.new(kind: "req", name: "text")])

  # The booted shop's facts with one class or module more.
  def open_of(name, methods, kind: "class", superclass: nil, extends: [])
    space = Facts::Namespace.new(name: name, kind: kind, superclass: superclass, includes: [], extends: extends, self_type: nil, constants: [], record: nil,
                                 url_helpers: nil, generated_methods: [], mailer_prefixes: [], mailer_actions: [], prepends: [], gem_methods: [], defined_methods: methods)
    facts = Shop.facts.with(namespaces: Shop.facts.namespaces + [space], library_runs: [])
    writer = Sigfactory::Signatures::Writer.new(facts, Shop.declarations, Shop.outlines, [])
    writer.own_publics(every: true).select { _1.owner == "::#{name}" }.to_h { [_1.name, _1.open] }
  end

  # Ruby refuses a call of a private method with a receiver, so no library
  # reaches the one of a class that stands on none, whatever name it calls.
  def test_a_private_class_method_is_open_only_where_a_library_stands_in_its_line
    methods = [method_fact("stow", "private"), method_fact("give", "public"), method_fact("keep", "protected")]
    asked = "the facts do not say whether a library calls"
    assert_equal({ "self.stow" => nil, "self.give" => "#{asked} give" }, open_of("Drawer", methods))
    assert_equal({ "self.stow" => nil, "self.give" => "#{asked} give" }, open_of("Drawer", methods, kind: "module"))
    assert_equal({ "self.stow" => "#{asked} stow", "self.give" => "#{asked} give" }, open_of("Drawer", methods, superclass: "ApplicationRecord"))
    assert_equal({ "self.stow" => "#{asked} stow", "self.give" => "#{asked} give" }, open_of("Drawer", methods, extends: ["ActiveSupport::Concern"]))
  end

  # Ruby itself calls its hooks, private or not.
  def test_ruby_runs_a_private_hook
    assert_equal({ "self.inherited" => "Ruby itself may call a method named inherited" }, open_of("Drawer", [method_fact("inherited", "private")]))
    assert_equal({ "self.[]" => "Ruby or a library calls [] by its form" }, open_of("Drawer", [method_fact("[]", "private")]))
  end
end
