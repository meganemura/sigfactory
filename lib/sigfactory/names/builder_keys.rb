# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # The keys that a text writes with Jbuilder, as `title` and `users` in
  # `json.title book.title` and `json.users(users) { |user| ... }`. Jbuilder
  # has no method of such a name: its method_missing takes every one for a
  # key, so no signature can list them in advance.
  #
  # It follows the builder by its name: `json`, and the parameter of a block
  # that a call on the builder, or on Jbuilder itself, gives it. A builder
  # under another name is missed, which leaves its keys undeclared and
  # changes no type.
  #
  # It is pure: a Ruby text in, the names out. It knows Prism and nothing of
  # Rails, Steep, or files.
  module BuilderKeys
    # What Jbuilder's handler, and every example of its own, names a builder.
    BUILDER = :json #: Symbol
    CLASSES = /\A(?:::)?Jbuilder(?:Template)?\z/ #: Regexp
    # `call` is Jbuilder's own. A name that BasicObject has, or that starts as the methods
    # Jbuilder keeps to itself do, is no key.
    KEY = /\A(?!(?:call|instance_eval|instance_exec|initialize|method_missing|singleton_method_\w+)\z)[a-z][a-z0-9_]*\z/ #: Regexp

    # @rbs text: String
    #: (String) -> Array[String]
    def self.of(text)
      return [] unless text.include?("json") || text.include?("Jbuilder")

      result = Trees.parse(text)
      return [] unless result.success?

      found = [] #: Array[String]
      read(result.value, [BUILDER], found)
      found.uniq.sort
    end

    # The name under which a contract asks for `handed`: no app writes a
    # method of it, since a template's `json` is a local.
    HANDED = "json=" #: String
    # A call that takes a template's locals beside its name.
    RENDERS = /render|partial/ #: Regexp
    # The calls on the class that change nothing of what a builder answers.
    ASKS = %i[new encode key_format ignore_nil deep_format_keys].to_set.freeze #: Set[Symbol]
    # The options beside which `as:` names the local of a partial, and not
    # the format of a request, as in a test's `post path, as: :json`.
    PARTIALS = %w[partial object collection cached].freeze #: Array[String]
    # A value that has no method with the name of a key, so it runs no block
    # of one: `http.post(url, json: { title: 1 })`.
    DATA = [Prism::HashNode, Prism::ArrayNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::IntegerNode, Prism::FloatNode,
            Prism::NilNode, Prism::TrueNode, Prism::FalseNode].freeze #: Array[singleton(Prism::Node)]

    # The line where a text may make a builder that answers a key its own
    # way, or nil. A class below Jbuilder may, and so may a method_missing
    # that a class body, a mixin, or a definer puts in Jbuilder's or in
    # JbuilderTemplate's place, each of which has one. So any use of the
    # class counts but the calls that only ask it for something.
    # @rbs text: String
    #: (String) -> Integer?
    def self.other_builder(text)
      return unless text.match?(/\bjson\b|Jbuilder/)

      result = Trees.parse(text)
      return unless result.success?

      nodes = [result.value] #: Array[Prism::Node]
      while (node = nodes.pop)
        case node
        when Prism::CallNode
          plain = node.receiver if ASKS.include?(node.name)
          nodes.concat(node.compact_child_nodes.reject { _1.equal?(plain) && _1.slice.match?(CLASSES) })
          next
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::StringNode, Prism::SymbolNode
          return node.location.start_line if (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode) ? node.unescaped : node.slice).match?(CLASSES)
        end
        nodes.concat(node.compact_child_nodes)
      end
      handed(result.value)
    end

    # The line where a text gives a template a `json` that may be no builder
    # of its own: a value under that key, in a Hash, as a keyword, or by an
    # index, or an object that a partial gets `as: :json`. A `render json:
    # book` names no template and is none. The template's own `json` handed
    # on is the builder, unless the text gives that name another value.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.handed(root)
      written = false
      nodes = [root] #: Array[Prism::Node]
      pairs = [] #: Array[[Prism::Node, Prism::Node]]
      builders = Set.new #: Set[Integer]
      while (node = nodes.shift)
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableOrWriteNode
          # Each compiled template starts with `json ||= JbuilderTemplate.new(self)`.
          written ||= node.name == BUILDER && !((made = node.value).is_a?(Prism::CallNode) && made.name == :new && made.receiver&.slice.to_s.match?(CLASSES))
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
          written ||= node.name == BUILDER && !builders.include?(node.node_id)
        when Prism::HashNode then pairs.concat(json_pairs(node, false))
        when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode
          pairs << [node, node.value] if node.arguments&.arguments&.any? { json?(_1) }
        when Prism::CallNode
          first = builder_of(node, [BUILDER])
          builders << first.node_id if first
          given = node.arguments&.arguments || []
          renders = node.name.match?(RENDERS)
          pairs << [node, node] if %i[[]= store].include?(node.name) && given.first && json?(given.first)
          given.each_with_index do |argument, at|
            pairs.concat(json_pairs(argument, renders)) if argument.is_a?(Prism::KeywordHashNode) && !(renders && at.zero? && !as_json?(argument, renders))
          end
        end
      end
      pairs.find { |_, value| written || !builder?(value, [BUILDER]) }&.first&.location&.start_line
    end

    # The pairs of a Hash that give a `json`, each with its value.
    # @rbs hash: Prism::HashNode | Prism::KeywordHashNode
    # @rbs renders: bool -- whether the call that takes it renders
    #: (Prism::HashNode | Prism::KeywordHashNode, bool) -> Array[[Prism::Node, Prism::Node]]
    def self.json_pairs(hash, renders)
      return [[hash, hash]] if as_json?(hash, renders)

      hash.elements.filter_map do |pair|
        next unless pair.is_a?(Prism::AssocNode) && json?(pair.key)

        value = pair.value
        value = value.value if value.is_a?(Prism::ImplicitNode)
        [pair, value] unless value.nil? || DATA.any? { value.is_a?(_1) }
      end
    end

    # Whether a partial gets its object under the name `json`.
    # @rbs hash: Prism::HashNode | Prism::KeywordHashNode
    # @rbs renders: bool
    #: (Prism::HashNode | Prism::KeywordHashNode, bool) -> bool
    def self.as_json?(hash, renders)
      given = {} #: Hash[String, Prism::Node?]
      hash.elements.each do |pair|
        key = pair.key if pair.is_a?(Prism::AssocNode)
        given[key.unescaped] = pair.value if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
      end
      (renders || PARTIALS.any? { given.key?(_1) }) && (name = given["as"]) ? json?(name) : false
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.json?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == BUILDER.to_s

    # The parameter of the call's block that holds a builder, or nil. The
    # block of a call with a list gets the elements of the list.
    # @rbs node: Prism::CallNode
    # @rbs builders: Array[Symbol]
    #: (Prism::CallNode, Array[Symbol]) -> Prism::RequiredParameterNode?
    def self.builder_of(node, builders)
      receiver = node.receiver or return
      given = node.block if (builder?(receiver, builders) && node.arguments.nil?) || receiver.slice.match?(CLASSES)
      return unless given.is_a?(Prism::BlockNode) && (parameters = given.parameters).is_a?(Prism::BlockParametersNode)

      first = parameters.parameters&.requireds&.first
      first if first.is_a?(Prism::RequiredParameterNode)
    end

    # @rbs node: Prism::Node
    # @rbs builders: Array[Symbol]
    # @rbs found: Array[String]
    #: (Prism::Node, Array[Symbol], Array[String]) -> void
    def self.read(node, builders, found)
      if node.is_a?(Prism::CallNode) && (receiver = node.receiver)
        own = builder?(receiver, builders)
        found << node.name.to_s if own && node.name.match?(KEY)
        first = builder_of(node, builders)
        builders += [first.name] if first
      end
      node.compact_child_nodes.each { read(_1, builders, found) }
    end

    # @rbs node: Prism::Node
    # @rbs builders: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> bool
    def self.builder?(node, builders)
      case node
      when Prism::LocalVariableReadNode then builders.include?(node.name)
      when Prism::CallNode then node.variable_call? && builders.include?(node.name)
      else false
      end
    end

    private_class_method :read, :builder?, :builder_of, :handed, :json_pairs, :as_json?, :json?
  end
end
