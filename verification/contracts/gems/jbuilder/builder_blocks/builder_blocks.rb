# frozen_string_literal: true

# The contract of what Jbuilder hands the blocks of its calls. A name that
# Jbuilder does not define is a key, which method_missing hands to set!: with
# a block alone it yields the builder, and with a list and a block each
# element of the list. array!, set!, and a call of the builder itself do the
# same. So the gem declares each key that a checked file or a template writes
# on a builder, with those two forms. No result has a type. README.md beside
# this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types, and reads the keys from the checked files. It loads no gem;
# builder_blocks_conformance.rb loads the installed jbuilder.

require_relative "../../../contract"

module Contracts
  class BuilderBlocks < Contract
    about "What Jbuilder hands the block of a key, of set!, of array!, and of a call of the builder: the builder where the call has no value, and each element of the list where it has one."

    BASE = "Jbuilder"
    TEMPLATE = "JbuilderTemplate"

    # Version 2.14 moved the bodies of set! and array! to _set and _array,
    # and made method_missing another name of set!.
    stands_on "jbuilder",
      "lib/jbuilder.rb" => [
        ["Jbuilder#set!: _scope{ array! value, &block }", "Jbuilder#set!: _set(key, value, args, &block)"],
        ["Jbuilder#set!: _merge_block(key){ yield self }", "Jbuilder#set!: _set(key, value, args, &block)"],
        ["Jbuilder#array!: _map_collection(collection, &block)", "Jbuilder#array!: _array collection, attributes, &block"],
        ["Jbuilder#call: array! object, &block", "Jbuilder#call: _array object, &block"],
        ["Jbuilder#_map_collection: collection.map do |element|", "Jbuilder#_map_collection: collection = collection.map do |element|"],
        "Jbuilder#_map_collection: _scope{ yield element }",
        "Jbuilder#_merge_block: new_value = _scope{ yield self }",
        "Jbuilder#_scope: yield"
      ],
      "lib/jbuilder/jbuilder_template.rb" => [
        ["JbuilderTemplate#array!: super", "JbuilderTemplate#array!: _array collection, args, &block"],
        ["JbuilderTemplate#set!: super", "JbuilderTemplate#set!: _set name, object, args, &block"]
      ]
    stands_on "jbuilder", { "lib/jbuilder.rb" => ["Jbuilder#method_missing: set!(*args, &block)"] }, part: :own_missing
    stands_on "jbuilder", {
      "lib/jbuilder.rb" => [
        "Jbuilder#_set: _merge_block key, &block",
        "Jbuilder#_set: _scope { _array value, &block }",
        "Jbuilder#_array: _map_collection(collection, &block)"
      ]
    }, part: :moved_bodies
    at_run_time "collection.map", assumed: "the map of a value whose type is an Enumerable of T gives its block what each gives, as Ruby's own does, a pair for each entry of a Hash"
    at_run_time "value", :argument
    observed_by "builder_blocks_conformance", on: :archives
    assumes "no library gives Jbuilder a method with the name of a key or a method_missing of its own, and a render hands a Jbuilder template no json but a builder"

    REST = "(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped"
    # What the block of a list gets, by the elements. The first form takes a
    # value with no type, and a list whose elements have none: such a call
    # reaches every form, and the checker reads the first. A checker takes a
    # pair apart for `|name, price|` only where the form itself writes the
    # pair, so a Hash and a list of pairs have forms of their own. Any other
    # pair says nothing of what it holds: `names.each_with_index` hands its
    # block two values, and the block of the builder's own map takes one of
    # them. So does a list of other Arrays. A list that may be nil reaches the last form
    # of a call, which says nothing either. The elements are read from `each`:
    # a model's relation is an Enumerable of its model, and by its superclass
    # one of untyped too, which would fit the first form.
    each = ->(of) { "::Enumerable[untyped] & ::_Each[#{of}]" }
    ELEMENTS = [
      ["", each.("bot"), "untyped"], ["[A, B] ", "::Hash[A, B]", "[A, B]"], ["[A, B] ", "::Array[[A, B]]", "[A, B]"], ["", each.("::Array[untyped]"), "untyped"], ["[T] ", each.("T"), "T"]
    ].freeze
    each_of = ->(first) { ELEMENTS.map { |names, list, element| "#{names}(#{first}#{list}, *untyped) { (#{element}) -> untyped } -> untyped" }.join(" | ") }
    KEY = "() { (self) -> untyped } -> untyped | #{each_of.("")} | #{REST}"
    LIST = "#{each_of.("")} | #{REST}"
    SET = "(untyped key) { (self) -> untyped } -> untyped | #{each_of.("untyped key, ")} | (untyped key, *untyped, **untyped) ?{ (untyped) -> untyped } -> untyped"

    MISSING = "#{BASE}#method_missing"
    STEPS = ["#{BASE}#_map_collection", "#{BASE}#_scope"].freeze
    ARRAY = ["#{BASE}#array!", "#{BASE}#_array", *STEPS].freeze
    # A builder of a template runs its own array! where these bodies call it.
    WHOLE = ["#{TEMPLATE}#array!", *ARRAY].freeze
    PAIR = ["#{BASE}#set!", "#{BASE}#_set", "#{BASE}#_merge_block", *WHOLE].freeze
    # A name that a version lacks, or that both classes define, cannot be
    # asked of one of them alone: no text of the app may define it. Nor may
    # one define `map`, which a list of any class may answer with its own.
    # `json=` is the name for a text that may give a template a builder of
    # another class (Sigfactory::BuilderKeys.other_builder).
    KEPT = %w[_set _array map set! array! json=].freeze

    gives "#{BASE}#array!", LIST, by: ARRAY, calls: STEPS, kept_names: KEPT
    gives "#{BASE}#call", LIST, by: ["#{BASE}#call", *WHOLE], calls: STEPS, kept_names: KEPT
    gives "#{BASE}#set!", SET, by: PAIR, calls: ["#{BASE}#_merge_block", *STEPS], kept_names: KEPT
    gives "#{TEMPLATE}#array!", LIST, by: WHOLE, calls: STEPS, kept_names: KEPT
    gives "#{TEMPLATE}#set!", SET, by: ["#{TEMPLATE}#set!", *PAIR], calls: ["#{BASE}#_merge_block", *STEPS], kept_names: KEPT
    answers "#{BASE}#%{accessor}", KEY, by: [MISSING, "#{TEMPLATE}#set!", *PAIR], answered_by: MISSING, expands: "builder_keys",
      where_typed: "#{BASE}#set!"

    # What the block of each call got, on a builder of either class.
    CALLS = {
      "key" => %w[builder], "key of a list" => %w[element element], "key of an enumerator" => %w[element element], "key of a Hash" => %w[pair],
      "key of nil" => [], "set!" => %w[builder], "set! of a list" => %w[element element], "array!" => %w[element element], "array! of nothing" => [], "call" => %w[element element]
    }.freeze
    SEEN = { "blocks" => { BASE => CALLS, TEMPLATE => CALLS } }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    # Each call as Lean's model names it: with what value, if any, and
    # whether it adds a key or an array.
    MODELED = {
      "key" => "set none", "key of a list" => "set (some (.list 2))", "key of an enumerator" => "set (some (.list 2))", "key of a Hash" => "set (some (.pairs 1))",
      "key of nil" => "set (some .nil)", "set!" => "set none", "set! of a list" => "set (some (.list 2))", "array!" => "array (.list 2)",
      "array! of nothing" => "array (.list 0)", "call" => "array (.list 2)"
    }.freeze

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("blocks").values.flat_map do |calls|
        calls.map { |call, got| "(#{MODELED.fetch(call)}, #{lean.list(got.map { |given| %w[builder element pair].include?(given) ? ".#{given}" : ".other" })})" }
      end
      lean.decide "agrees", lean.list(rows), about: "Each block got the builder or the elements that the model gives it."
    end

    def self.examples(probe, _report)
      # A model's relation, as the signatures write one.
      relation = "class AnyRows\n  include ::Enumerable[untyped]\n  def each: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped\nend\nclass NameRows < AnyRows\n  include ::Enumerable[::String]\n  def each: () { (::String) -> void } -> untyped | () -> ::Enumerator[::String, untyped]\nend\n"
      probe.with(ruby: "", rbs: "class JsonPage\n  def lines: #{KEY}\n  def array!: #{LIST}\n  def set!: #{SET}\nend\n#{relation}")
      probe.refuses "json.array!(names) { |name| name.any_name }", json: "::JsonPage", names: "::NameRows", because: "Ruby::NoMethod"
      probe.refuses "json.array!(rows) { |row| row.upcase }", json: "::JsonPage", rows: "::AnyRows", because: "Sigfactory::UntypedCall"
      probe.accepts "json.lines { |page| page.set!(:tea, 1) }", json: "::JsonPage", as: "untyped"
      probe.accepts "json.lines(names) { |name| name.upcase }", json: "::JsonPage", names: "::Array[::String]", as: "untyped"
      probe.accepts "json.array!(prices) { |name, price| name.upcase + price.to_s }", json: "::JsonPage", prices: "::Hash[::String, ::Integer]", as: "untyped"
      probe.refuses "json.array!(prices) { |name, price| price.upcase }", json: "::JsonPage", prices: "::Hash[::String, ::Integer]", because: "Ruby::NoMethod"
      # What such a list holds has no type in the block.
      probe.refuses "json.array!(rows) { |name, price| price.upcase }", json: "::JsonPage", rows: "::Array[::Array[::Integer]]", because: "Sigfactory::UntypedCall"
      probe.refuses "json.array!(rows) { |name, price| price.upcase }", json: "::JsonPage", rows: "::Array[untyped]", because: "Sigfactory::UntypedCall"
      probe.accepts "json.set!(:tea, names) { |name| name.upcase }", json: "::JsonPage", names: "::Array[::String]", as: "untyped"

      probe.accepts "json.lines(\"tea\", partial: \"line\", as: :line)", json: "::JsonPage", as: "untyped"
      probe.refuses "json.lines(names) { |name| name.any_name }", json: "::JsonPage", names: "::Array[::String]", because: "Ruby::NoMethod"
    end
  end
end
