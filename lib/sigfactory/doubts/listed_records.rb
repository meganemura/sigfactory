# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "../parameters"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # The calls that make a record of the attributes they are given, and a list
  # of records where they are given an Array: `Coupon.create(rows)` gives an
  # Array for an Array, `[]` included. The signatures of a model say the
  # record alone, since most calls give the attributes of one and a list is
  # refused there with the keys it takes. So a value of no known type says
  # nothing of which it is, and what the call gives is no evidence, but where
  # its text shows that it is no list. Pure: the checker's calls, the names of
  # the models, and the texts in, the calls out. It knows Prism and nothing of
  # files, Rails, or Steep.
  module ListedRecords
    # What Active Record defines so on a class, and on a relation or a
    # collection proxy. `new` on a class raises for an Array.
    ON_CLASS = %w[create create! build first_or_create first_or_create! first_or_initialize].to_set.freeze #: Set[String]
    ON_RELATION = (ON_CLASS | %w[new]).freeze #: Set[String]

    # The classes that a model's signature gives its relations.
    RELATION = /::ActiveRecord_\w+\z/ #: Regexp

    # What gives no Array where it is given a hash written out: Hash,
    # ActionController::Parameters, a relation, and Set have such a method,
    # and Array has none. `Relation#merge` gives an Array for an Array alone.
    MERGES = %i[merge merge! reverse_merge with_defaults].freeze #: Array[Symbol]

    # Each call with its place and the reason.
    # @rbs calls: Array[Parameters::Call]
    # @rbs models: Set[String] -- with their leading colons
    # @rbs texts: Hash[String, String] -- the checked files
    # @rbs given: ^(String) -> bool -- whether an object of the app may answer the name
    #: (Array[Parameters::Call], Set[String], Hash[String, String], given: ^(String) -> bool) -> Array[[String, Integer, String]]
    def self.wrong(calls, models, texts, given:)
      merged = Hash.new { |found, path| found[path] = merged_in(texts[path], given) } #: Hash[String, Set[[Integer, String]]]
      calls.filter_map do |call| #$ [String, Integer, String]
        next unless ON_RELATION.include?(call.name) && unknown?(call)
        next unless call.reached.any? { makes?(_1, models) }
        next if merged[call.path].include?([call.line, call.name])

        [call.path, call.line, "`#{call.name}` on line #{call.line} gives a list of records where it is given one, and the type of what it is given is not known"]
      end.uniq
    end

    # The lines where each call of a name takes one value, which merges a
    # hash written out into another. Two calls of one name on a line are told
    # apart by nothing, so both have to.
    # @rbs text: String?
    # @rbs given: ^(String) -> bool
    #: (String?, ^(String) -> bool) -> Set[[Integer, String]]
    def self.merged_in(text, given)
      return Set.new if text.nil? || MERGES.none? { text.include?(_1.name) }

      plain = MERGES.reject { given.call(_1.name) }
      found = Trees.nodes(Trees.of(text).value).grep(Prism::CallNode) #: Array[Prism::CallNode]
      merging, other = found.select { ON_RELATION.include?(_1.name.name) }.partition { |node| merges?(node.arguments&.arguments || [], plain) }
      merging.flat_map { places(_1) }.to_set - other.flat_map { places(_1) }
    end
    private_class_method :merged_in

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[[Integer, String]]
    def self.places(node) = [node.location.start_line, node.message_loc&.start_line].compact.uniq.map { [_1, node.name.name] }
    private_class_method :places

    # @rbs arguments: Array[Prism::Node]
    # @rbs plain: Array[Symbol]
    #: (Array[Prism::Node], Array[Symbol]) -> bool
    def self.merges?(arguments, plain)
      value = arguments.first
      return false unless arguments.size == 1 && value.is_a?(Prism::CallNode) && plain.include?(value.name) && value.receiver && !value.safe_navigation?

      into = value.arguments&.arguments || []
      into.size == 1 && (into.first.is_a?(Prism::KeywordHashNode) || into.first.is_a?(Prism::HashNode))
    end
    private_class_method :merges?

    # @rbs reached: String
    # @rbs models: Set[String]
    #: (String, Set[String]) -> bool
    def self.makes?(reached, models)
      owner, mark, name = reached.rpartition(/[.#]/)
      mark == "." ? models.include?(owner) && ON_CLASS.include?(name) : owner.match?(RELATION) && ON_RELATION.include?(name)
    end
    private_class_method :makes?

    # Whether the attributes may be an Array for all the checker says.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.unknown?(call)
      return call.spread != "a keyword splat" unless call.spread.nil?

      node, given = call.arguments.first
      return false if given.nil? || node == "hash"

      Results.arms(given).any? { %w[untyped top].include?(_1) || _1.start_with?("::Array[", "[") }
    end
    private_class_method :unknown?
  end
end
