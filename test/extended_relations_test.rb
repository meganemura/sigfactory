# frozen_string_literal: true

require "test_helper"

class ExtendedRelationsTest < Minitest::Test
  def test_the_first_namespace_with_the_name_decides_which_module_answers_all
    nested = space("Nested")
    defines = nested.with(defined_methods: [all_method])
    outer = space("Outer").with(includes: ["Nested"])
    assert scope?([outer, defines, nested])
    refute scope?([outer, nested, defines])
  end

  def test_the_first_outside_entry_decides_whether_the_app_defines_all
    outer = space("Outer")
    library = Sigfactory::Facts::Outside.new(library: "library", namespace: outer)
    patched = library.with(app_methods: [all_method])
    assert scope?([outer], [patched, library])
    refute scope?([outer], [library, patched])
  end

  private

  def all_method
    Sigfactory::Facts::Method.new(name: "all", singleton: false, visibility: "public", parameters: [])
  end

  def space(name)
    Shop.facts.namespaces.first.with(name: name, kind: "module", superclass: nil, includes: [], prepends: [],
                                     extends: [], defined_methods: [], gem_methods: [])
  end

  def scope?(modules, outside = nil)
    model = Shop.facts.model("Order").with(untyped: [])
    owner = space(model.name).with(kind: "class", extends: ["Outer"])
    facts = Shop.facts.with(namespaces: [owner, *modules], outside: outside)
    Sigfactory::ExtendedRelations.new(facts).scope?(model)
  end
end
