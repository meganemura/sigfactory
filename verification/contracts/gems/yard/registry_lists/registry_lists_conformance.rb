# frozen_string_literal: true

# Fills the locked YARD's registry with a class and a method of its own,
# asks it with types and with none, and hands the contract each answer's
# class and size.

require_relative "../../../conformance"

Contracts::Conformance.run("registry_lists", on: :archives, dependencies_of: %w[yard]) do |check|
  require "yard"
  registry = YARD::Registry
  registry.clear
  empty = check.observing { registry.all }
  owner = YARD::CodeObjects::ClassObject.new(registry.root, "Crate")
  YARD::CodeObjects::MethodObject.new(owner, "weigh")
  lists = { "no type" => [], "one type" => %i[class], "two types" => %i[class method], "a type of none" => %i[constant] }.transform_values do |types|
    check.observing { registry.all(*types) }
  end
  check.saw(lists: lists.merge("an empty registry" => empty).transform_values { [_1.class.name, _1.size] })
end
