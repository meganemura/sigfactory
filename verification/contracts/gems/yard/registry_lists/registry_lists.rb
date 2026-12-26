# frozen_string_literal: true

# The contract of YARD's registry: `YARD::Registry.all` gives a new Array
# of the code objects it holds, with types or with none. README.md beside
# this file says what it stands on.
#
# Boundary: the pipeline writes no signature from it. Only the gem does,
# where the booted app holds the reviewed bodies.

require_relative "../../../contract"

module Contracts
  class RegistryLists < Contract
    about "YARD::Registry.all gives an Array, of every object it holds or of those of the types it was asked for."

    stands_on "yard",
      "lib/yard/registry.rb" => [
        "YARD::Registry::<<self#all: thread_local_store.values.select {|obj| obj != root }",
        "YARD::Registry::<<self#all: list += thread_local_store.values_for_type(type)",
        "YARD::Registry::<<self#thread_local_store: Thread.current[:__yard_registry__] ||= clear",
        "YARD::Registry::<<self#clear: self.thread_local_store = RegistryStore.new"
      ],
      "lib/yard/registry_store.rb" => [
        "YARD::RegistryStore#values: def values(reload = false) load_all if reload; @store.values end",
        "YARD::RegistryStore#values_for_type: paths_for_type(type).map {|t| @store[t.to_sym] }"
      ]
    at_run_time "the objects that the registry holds", free: "the type leaves the elements untyped, since a type that no object has any more gives nil in their place"
    observed_by "registry_lists_conformance", on: :archives
    assumes "nothing but YARD keeps an object under the thread's :__yard_registry__, and a .yardoc folder that YARD loads was written by YARD"

    TYPE = "(*untyped types) -> ::Array[untyped]"
    ALL = "YARD::Registry::<<self#all"
    gives ALL, TYPE, by: [ALL, "YARD::Registry::<<self#thread_local_store", "YARD::Registry::<<self#clear", "YARD::RegistryStore#values", "YARD::RegistryStore#values_for_type"]

    # What the conformance must see of a registry with a class and its
    # method: the class of each answer, and how many objects are in it.
    SEEN = { "no type" => ["Array", 2], "one type" => ["Array", 1], "two types" => ["Array", 2], "a type of none" => ["Array", 0], "an empty registry" => ["Array", 0] }.freeze

    def self.write(page)
      page.observed(lists: SEEN)
    end

    # Lean decides what the conformance saw against the model of a
    # registry with one class and one method.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("lists")
      rows = ASKED.map { |label, asked| lean.tuple(asked, *answer(seen[label])) }
      lean.decide "agrees", lean.list(rows), about: "Each question gave an Array with as many objects as the model's."
    end

    ASKED = { "no type" => "[]", "one type" => "[0]", "two types" => "[0, 1]", "a type of none" => "[2]" }.freeze
    private_constant :ASKED

    def self.answer(seen)
      name, size = seen
      [(name == "Array").to_s, size.is_a?(Integer) ? size.to_s : "99"]
    end

    def self.examples(probe, _report)
      probe.with(ruby: "module Shelf\nend\n", rbs: "module Shelf\n  def self.all: #{TYPE}\nend\n")
      probe.accepts "Shelf.all(:class).size", as: "::Integer"
      probe.refuses "Shelf.all", as: "::String"
    end
  end
end
