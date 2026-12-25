# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/listed_names"
require "sigfactory/parameters"

# The names that a visibility call takes from a list of symbols written there.
class ListedNamesTest < Minitest::Test
  P = Sigfactory::Parameters

  def published(line)
    tree = Sigfactory::Trees.of("class Case < Crate\n  #{line}\nend\n").value
    listed = Sigfactory::ListedNames.reads(tree)
    names = Sigfactory::Trees.nodes(tree).select { _1.is_a?(Prism::CallNode) && %i[public protected].include?(_1.name) }.flat_map { P.publishes(_1, listed) }
    names.include?(nil) ? nil : names
  end

  def test_a_list_of_symbols
    ["%i[open close].each { |name| public name }", "[:open, :close].each do |name|\n public name if method_defined?(name) || private_method_defined?(name)\n end",
     "Crate.class_eval do\n %i[open close].each { |one| protected(one) }\n end"].each { |line| assert_equal %w[open close], published(line), line }
  end

  def test_what_the_list_or_the_block_leaves_open
    ["%w[open close].each { |name| public name }", "[:open, name].each { |name| public name }", "[*NAMES, :open].each { |name| public name }", "NAMES.each { |name| public name }", "%i[open].map { |name| public name }",
     "%i[open].each { |name| name = other; public name }", "%i[open].each { |name| public name; name = other }", "%i[open].each { |name| name ||= other; public name }", "%i[open].each { |name, other = :stow| public other }",
     "%i[open].each { |name; other| public other }", "%i[open].each { |name| other.each { |name| public name } }", "%i[open].each { |name| binding.local_variable_set(:name, :stow); public name }",
     "%i[open].each { |name| change { name = :stow }; public name }", "%i[open].each { |name| change(&name); public name }", "%i[open].each(1) { |name| public name }", "%i[].each { |name| public name }",
     "%i[open].each { |*name| public(*name) }", "%i[open].each { |name| public name, other }", "%i[open].each { |name| public name.to_s.succ }"].each { |line| assert_nil published(line), line }
  end

  def test_an_array_with_an_each_of_its_own
    decided = lambda do |*texts|
      method = P::Method.new(owner: "::Crate", name: "stow", parameters: [Sigfactory::Facts::Parameter.new(kind: "req", name: "item")], callers: ["::Crate"], open: nil)
      call = P::Call.new(path: "a.rb", line: 3, name: "stow", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Crate#stow"], arguments: [["int", "::Integer"]], keywords: {}, spread: nil)
      P.decide([method], [call], texts.each_with_index.flat_map { |text, index| P.names_in("app/#{index}.rb", text) }).first.type
    end
    list = "Crate.class_eval do\n %i[open close].each { |name| public name }\nend\n"
    assert_equal "::Integer", decided.(list)
    assert_nil decided.(list.sub("open", "stow"))
    ["class Array\n def each = yield(:stow)\nend", "class ::Array\n prepend Late\nend", "Array.prepend(Late)", "Array.define_method(:each) { |&given| given.call(:stow) }", "module Late\n refine(Array) { def each = yield(:stow) }\nend",
     "List = Array", "class << Array\nend", "Object.const_get(:Array).prepend(Late)", "allow_any_instance_of(Array).to receive(:each)",
     "class Object::Array\n def each = yield(:stow)\nend", "[].class.class_eval { def each = yield(:stow) }", "[].class.class_eval { alias_method :each, :late }", "[].class.class_eval { alias each late }", "[].class.define_method(:each) { 1 }",
     "[].class.prepend(Late)", "[].class.send(:prepend, Late)", "[].class.class_eval(\"def each = yield(:stow)\")", "[].class.class_eval(<<~CODE)\n def each(\#{x}) = 1\nCODE"].each { |text| assert_nil decided.(list, text), text }
    ["Array.new(2)", "x.is_a?(Array)", "class Tray\n def each = yield(1)\nend", "Array.include(Late)", "class Tray\n define_method(:each) { 1 }\n alias each late\nend", "rows.each { 1 }", "delegate :each, to: :rows", "Tray.prepend(Late)", "row.name.prepend(\"x\")"].each { |text| assert_equal "::Integer", decided.(list, text), text }
  end
end
