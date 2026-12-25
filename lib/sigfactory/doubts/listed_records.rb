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
    # @rbs listed: ^(String) -> bool -- whether an Array may answer the name
    #: (Array[Parameters::Call], Set[String], Hash[String, String], given: ^(String) -> bool, listed: ^(String) -> bool) -> Array[[String, Integer, String]]
    def self.wrong(calls, models, texts, given:, listed:)
      single = Hash.new { |found, path| found[path] = single_in(texts[path], given, listed) } #: Hash[String, Set[[Integer, String]]]
      calls.filter_map do |call| #$ [String, Integer, String]
        next unless ON_RELATION.include?(call.name) && unknown?(call)
        next unless call.reached.any? { makes?(_1, models) }
        next if single[call.path].include?([call.line, call.name])

        [call.path, call.line, "`#{call.name}` on line #{call.line} gives a list of records where it is given one, and the type of what it is given is not known"]
      end.uniq
    end

    # The lines where each call of a name makes one record by its text: it
    # takes one value, which merges a hash written out into another, or the
    # record is asked for what no Array answers before anything else sees it.
    # Two calls of one name on a line are told apart by nothing, so both have
    # to. What Active Record gives for a list is what the list's own `collect`
    # gives, which is an Array only where no code gives a list another one.
    # @rbs text: String?
    # @rbs given: ^(String) -> bool
    # @rbs listed: ^(String) -> bool
    #: (String?, ^(String) -> bool, ^(String) -> bool) -> Set[[Integer, String]]
    def self.single_in(text, given, listed)
      return Set.new if text.nil?

      plain = MERGES.reject { given.call(_1.name) }
      found = Trees.nodes(Trees.of(text).value).grep(Prism::CallNode) #: Array[Prism::CallNode]
      asked = given.call("collect") ? [] : found.filter_map { |node| node.receiver if (name = asks(node, given)) && !listed.call(name) } #: Array[Prism::Node]
      one, other = found.select { ON_RELATION.include?(_1.name.name) }.partition { |node| asked.any? { _1.equal?(node) } || merges?(node.arguments&.arguments || [], plain) }
      one.flat_map { places(_1) }.to_set - other.flat_map { places(_1) }
    end
    private_class_method :single_in

    # The first name that a call asks its receiver for, but for a `tap`, which
    # only hands it to the block: `made.tap(&:note)` and `made.tap { |each|
    # each.note.strip }` ask for `note`. An Array that has no such method
    # raises there, and nothing gets the Array.
    # @rbs node: Prism::CallNode
    # @rbs given: ^(String) -> bool
    #: (Prism::CallNode, ^(String) -> bool) -> String?
    def self.asks(node, given)
      return if node.receiver.nil? || node.safe_navigation?
      return node.name.name unless node.name == :tap
      return if node.arguments || given.call("tap")

      block = node.block
      return ((passed = block.expression).is_a?(Prism::SymbolNode) ? passed.unescaped : nil) if block.is_a?(Prism::BlockArgumentNode)

      first_asked(block) if block.is_a?(Prism::BlockNode)
    end
    private_class_method :asks

    # What the first call of a block asks of its one parameter. The receiver
    # of a call runs before its arguments, and those before the call, so one
    # of them may leave the block with the list (`made.note((return made))`).
    # `|made, |` takes the first of a list.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> String?
    def self.first_asked(block)
      taken = block.parameters
      taken = taken.parameters if taken.is_a?(Prism::BlockParametersNode)
      body = block.body
      return unless taken.is_a?(Prism::ParametersNode) && body.is_a?(Prism::StatementsNode)

      parameter = taken.requireds.first
      return unless parameter.is_a?(Prism::RequiredParameterNode) && taken.compact_child_nodes.size == 1

      node = body.body.first #: Prism::Node?
      node = node.receiver while node.is_a?(Prism::CallNode) && node.receiver.is_a?(Prism::CallNode)
      return unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && node.arguments.nil? && !node.block.is_a?(Prism::BlockArgumentNode)

      on = node.receiver
      node.name.name if on.is_a?(Prism::LocalVariableReadNode) && on.name == parameter.name && on.depth.zero?
    end
    private_class_method :first_asked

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
