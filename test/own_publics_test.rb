# frozen_string_literal: true

require "test_helper"

# Which class methods of the app's own the calls may give the types of
# their parameters (Writer#own_publics), and why one stays open.
class OwnPublicsTest < Minitest::Test
  Facts = Sigfactory::Facts

  def method_fact(name, visibility) = Facts::Method.new(name: name, singleton: true, visibility: visibility, parameters: [Facts::Parameter.new(kind: "req", name: "text")])

  # The booted shop's facts with one class more, and what the libraries call.
  def open_of(name, methods, runs)
    space = Facts::Namespace.new(name: name, kind: "class", superclass: nil, includes: [], extends: [], self_type: nil, constants: [], record: nil,
                                 url_helpers: nil, generated_methods: [], mailer_prefixes: [], mailer_actions: [], prepends: [], gem_methods: [], defined_methods: methods)
    facts = Shop.facts.with(namespaces: Shop.facts.namespaces + [space], library_runs: runs)
    writer = Sigfactory::Signatures::Writer.new(facts, Shop.declarations, Shop.outlines, [])
    writer.own_publics(every: true).select { _1.owner == "::#{name}" }.to_h { [_1.name, _1.open] }
  end

  # A module of a library that goes into the class calls a private method on
  # self, so a private one is asked what a public one is.
  def test_a_private_class_method_is_open_where_a_library_calls_its_name
    methods = %w[stow give].map { method_fact(_1, "private") } + [method_fact("take", "public"), method_fact("keep", "protected")]
    run = ->(name, place) { Facts::LibraryRun.new(name: name, parameters: methods.fetch(0).parameters, place: place) }
    found = open_of("Drawer", methods, [run.("stow", nil), run.("give", "actionpack lib/a.rb:3"), run.("take", nil)])
    assert_equal({ "self.stow" => nil, "self.give" => "actionpack lib/a.rb:3 may call give", "self.take" => nil }, found)
  end

  def test_a_literal_keeps_the_method_open_without_claiming_a_direct_call
    method = method_fact("give", "public")
    run = Facts::LibraryRun.new(name: "give", parameters: method.parameters, place: "name literal at a library catalog.rb:1")
    assert_equal({ "self.give" => "name literal at a library catalog.rb:1 could be used to call give dynamically" },
                 open_of("Drawer", [method], [run]))
  end

  # What Reflect asks the libraries about.
  def test_a_private_class_method_is_asked_about
    require "sigfactory/reflect"
    methods = [["a", :public, false], ["b", :private, false], ["c", :private, true], ["d", :public, true], ["e", :protected, true]].map do |name, visibility, singleton|
      { name: name, visibility: visibility, singleton: singleton, parameters: [[:req, :x]] }
    end
    assert_equal %w[a c d], Sigfactory::Reflect.taking([{ defined_methods: methods }]).map(&:first)
  end

  # Ruby itself calls its hooks, private or not.
  def test_ruby_runs_a_private_hook
    assert_equal({ "self.inherited" => "Ruby itself may call a method named inherited" }, open_of("Drawer", [method_fact("inherited", "private")], []))
    assert_equal({ "self.[]" => "Ruby or a library calls [] by its form" }, open_of("Drawer", [method_fact("[]", "private")], []))
  end
end
