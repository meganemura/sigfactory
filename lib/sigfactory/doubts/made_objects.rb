# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Whether a value of no known type may be an object that some text makes
  # from a class it does not name.
  #
  #   def open(kind)
  #     page = kind.new
  #     page.show
  #   end
  #
  # Such an object may be a controller, and `show` then runs with no callback
  # ahead of it. Rails gives a controller's class no argument, so a `new` with
  # one makes something else. The value is followed by name alone: through
  # locals, instance variables, constants, the parameters of a def that it is
  # handed to, what a def gives or yields, and the blocks of a call on it. A
  # name says more than it should and never less.
  #
  # It is pure: the texts in, an answer for a node of them out. It knows Prism
  # and nothing of files, the checker, or what is a controller.
  class MadeObjects
    # @rbs!
    #   type key = [String?, Symbol]

    NEWS = %w[new allocate].freeze #: Array[String]
    SENDS = %i[send __send__ public_send try try! method public_method].freeze #: Array[Symbol]
    BARE = %i[it _1 _2 _3 _4 _5 _6 _7 _8 _9].freeze #: Array[Symbol]
    WRITES = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
      Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode,
      Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode,
      Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
    ].freeze #: Array[singleton(Prism::Node)]

    # What takes a value: the names that hold it once one of the sources does.
    Step = Data.define(
      :sources, #: Set[key]
      :made, #: bool
      :into #: Set[key]
    )

    # @rbs @texts: Hash[String, String]
    # @rbs @held: Set[key]?
    # @rbs @params: Hash[Symbol, Set[key]]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
      @held = nil
      @params = {}
    end

    # Whether the value of the node may be such an object.
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> bool
    def made?(path, node)
      sources, made = read(path, [node])
      made || sources.intersect?(held)
    end

    private

    # The names that may hold one: a local under its path, any other alone.
    #: () -> Set[key]
    def held
      @held ||= begin
        found = Set.new #: Set[key]
        trees = @texts.to_h { |path, text| [path, all(Trees.of(text).value)] }
        trees.each { |path, nodes| nodes.each { |node| parameters(path, node) if node.is_a?(Prism::DefNode) } }
        steps = trees.flat_map { |path, nodes| nodes.flat_map { steps(path, _1) } }
        loop do
          ready, steps = steps.partition { _1.made || _1.sources.intersect?(found) }
          break if ready.empty?

          ready.each { found.merge(_1.into) }
        end
        found
      end
    end

    #: (Prism::Node) -> Array[Prism::Node]
    def all(root)
      nodes = [root] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
    end

    #: (String, Prism::DefNode) -> void
    def parameters(path, node)
      (@params[node.name] ||= Set.new).merge(names_of(path, node.parameters))
    end

    # @rbs path: String
    # @rbs node: Prism::Node?
    #: (String, Prism::Node?) -> Array[key]
    def names_of(path, node)
      return [] if node.nil?

      all(node).filter_map do |one|
        case one
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::LocalVariableTargetNode then [path, one.name]
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode then (name = one.name) && [path, name]
        end
      end #: Array[key]
    end

    #: (String, Prism::Node) -> Array[Step]
    def steps(path, node)
      if WRITES.any? { node.is_a?(_1) }
        # @type var node: untyped
        return [step(path, [node.value], [key(path, node.name)])]
      end

      case node
      when Prism::MultiWriteNode
        [step(path, [node.value], [*node.lefts, node.rest, *node.rights].compact.flat_map { |one| all(one) }.filter_map { target(path, _1) })]
      when Prism::ForNode then [step(path, [node.collection], names_of(path, node.index))]
      when Prism::DefNode
        body = node.body or return []
        ends = body.is_a?(Prism::StatementsNode) ? [body.body.last] : [body]
        inside = all(body).select { _1.is_a?(Prism::ReturnNode) || _1.is_a?(Prism::YieldNode) }
        [step(path, [*ends, *inside].compact, [[nil, node.name]])]
      when Prism::CallNode then call(path, node)
      else []
      end
    end

    # A call hands its arguments to each def of its name, and to its receiver,
    # as `list << page` does. Its block takes what the receiver holds or the
    # method yields.
    #: (String, Prism::CallNode) -> Array[Step]
    def call(path, node)
      found = [] #: Array[Step]
      given = node.arguments&.arguments || []
      block = node.block
      unless given.empty?
        name = SENDS.include?(node.name) && (sent = literal(given.first)) ? sent : node.name
        on = node.receiver
        into = @params.fetch(name == :new ? :initialize : name, Set.new).to_a
        into << key(path, on.name) if on.is_a?(Prism::LocalVariableReadNode) || on.is_a?(Prism::InstanceVariableReadNode)
        into << [nil, name.to_s.delete_suffix("=").to_sym] if name.end_with?("=")
        found << step(path, given, into)
      end
      if block.is_a?(Prism::BlockNode)
        into = names_of(path, block.parameters)
        into.concat(BARE.map { [path, _1] }) unless block.parameters.is_a?(Prism::BlockParametersNode)
        found << step(path, [node.receiver, node.arguments].compact, into, extra: [[nil, node.name]])
      end
      found
    end

    #: (String, Array[Prism::Node], Array[key], ?extra: Array[key]) -> Step
    def step(path, nodes, into, extra: [])
      sources, made = read(path, nodes)
      # What an instance variable holds, a reader of its name gives.
      readers = into.filter_map { |_, name| [nil, name.to_s.delete_prefix("@").to_sym] if name.start_with?("@") } #: Array[key]
      Step.new(sources: sources.merge(extra), made:, into: (into + readers).to_set)
    end

    # The names that the nodes read, and whether one makes an object itself.
    #: (String, Array[Prism::Node]) -> [Set[key], bool]
    def read(path, nodes)
      sources = Set.new #: Set[key]
      made = false
      nodes.flat_map { all(_1) }.each do |node|
        case node
        when Prism::CallNode
          sources << [nil, node.name]
          made ||= news?(node)
        when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode, Prism::ConstantReadNode then sources << key(path, node.name)
        when Prism::ItLocalVariableReadNode then sources << [path, :it]
        end
      end
      [sources, made]
    end

    # Whether the call makes an object of a class that it does not name.
    #: (Prism::CallNode) -> bool
    def news?(node)
      given = node.arguments&.arguments || []
      block = node.block
      return true if block.is_a?(Prism::BlockArgumentNode) && (name = literal(block.expression)) && NEWS.include?(name.to_s)

      if SENDS.include?(node.name)
        return false unless (name = literal(given.first)) && NEWS.include?(name.to_s)

        given = given.drop(1)
      elsif !NEWS.include?(node.name.to_s) then return false
      end
      on = node.receiver
      return false if on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)

      given.all? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
    end

    #: (Prism::Node?) -> Symbol?
    def literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped.scrub.to_sym : nil

    #: (String, Prism::Node) -> key?
    def target(path, node)
      case node
      when Prism::LocalVariableTargetNode, Prism::InstanceVariableTargetNode, Prism::ClassVariableTargetNode, Prism::GlobalVariableTargetNode, Prism::ConstantTargetNode then key(path, node.name)
      when Prism::CallTargetNode then [nil, node.name.to_s.delete_suffix("=").to_sym]
      end
    end

    #: (String, Symbol) -> key
    def key(path, name) = [name.match?(/\A[@$[:upper:]]/) ? nil : path, name]
  end
end
