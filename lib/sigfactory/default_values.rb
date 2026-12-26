# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "checker/asserted"
require_relative "needs"
require_relative "parameters"
require_relative "results"
require_relative "checker/templates"
require_relative "trees"

module Sigfactory
  # The type of the default of a parameter that is no literal, as in
  # `def rows(user: Current.user)`. It is pure: the defs of the texts in, a
  # page for the checker out, in which each such default is the argument of a
  # call in a method of the same class, and, from what the checker found in
  # that page, the type of each default out.
  #
  # Ruby runs a default on the object of the call, in the scope of the def, as
  # it runs the first line of the body, so a method of the class around that
  # holds nothing else gives the expression the same names. What could tell the
  # two apart is left out: a local (another parameter), a block that the
  # method takes, `super`, an instance variable, which a call from
  # `initialize` may read before its write, and a def that stands in another
  # def. The page is read like a template's (PageHolds), so a value that the
  # checker may be wrong about, a list, a hash, and `self` have no type.
  #
  # A def in a block, as in a concern's `class_methods do`, is a method of an
  # object that the text does not say. Ruby still finds a constant by the
  # classes that the text stands in, so such a default has a type where it asks
  # nothing of self, as `Current.user` does.
  #
  # A parameter still takes the default only where a call leaves it out, and
  # its type is the union with what the other calls pass.
  #
  # It knows Prism and nothing of the checker or files.
  class DefaultValues
    # Follows the path of the file, so that the checker's patterns take it.
    SUFFIX = ".defaults.rb" #: String

    # Takes a value and gives another, whatever the value is.
    CARRIER = "::Kernel.format" #: String

    # What reads the call or the def around it, not the object alone.
    AROUND = [Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::ReturnNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
              Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
              Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]
    CALLS_AROUND = %i[binding block_given? __method__ __callee__ caller caller_locations local_variables].freeze #: Array[Symbol]

    # @rbs @pages: Array[Templates::Read]
    # @rbs @places: Hash[[String, Integer], [String, Integer]]

    attr_reader :pages #: Array[Templates::Read]

    # texts holds the checked texts by path. A line of `held` holds a value
    # that the checker may be wrong about in the file itself.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @places = {}
      @pages = texts.sort.filter_map { |path, text| page(path, text) if text.include?("def ") }
    end

    # The type of each default that the calls of the pages settle, by the
    # path and the offset of the expression.
    # @rbs calls: Array[Parameters::Call] -- as PageHolds gives them
    #: (Array[Parameters::Call]) -> Hash[[String, Integer], String]
    def types(calls)
      found = {} #: Hash[[String, Integer], String]
      calls.each do |call|
        place = @places[[call.path, call.line]] or next
        next unless call.name == "format" && call.arguments.size == 2

        type = call.arguments.fetch(1).last

        found[place] = type if Results.unwritten(type).nil?
      end
      found
    end

    # Whether the call stands in one of the pages.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def own?(call) = call.path.end_with?(SUFFIX.delete_suffix(".rb"))

    private

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Templates::Read?
    def page(path, text)
      parsed = Trees.parse(text)
      return unless parsed.success?

      checked = "#{path.delete_suffix(".rb")}#{SUFFIX}"
      lines = [] #: Array[String]
      places = {} #: Hash[Integer, Integer]
      defaults(parsed.value).each do |around, singleton, value|
        opened = around.map { |node| "#{node.is_a?(Prism::ClassNode) ? "class" : "module"} #{node.constant_path.slice}" }
        written = "#{opened.join("; ")}; def #{"self." if singleton}sigfactory_default = #{CARRIER}(\"\", (#{value.slice}))#{"; end" * opened.size}"
        next unless Prism.parse_success?(written)

        places[lines.sum { _1.count("\n") + 1 } + 1] = value.location.start_offset
        lines << written
      end
      return if lines.empty?

      places.each { |line, offset| @places[[checked.delete_suffix(".rb"), line]] = [path, offset] }
      whole = Asserted.blank("#{lines.join("\n")}\n")
      Templates::Read.new(path:, checked:, text: whole, lines: whole.count("\n"), view: nil, start: 0, named: {})
    end

    # Each default with the classes around its def and whether the def is the
    # class's own.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[[Array[Prism::ClassNode | Prism::ModuleNode], bool, Prism::Node]]
    def defaults(tree)
      found = [] #: Array[[Array[Prism::ClassNode | Prism::ModuleNode], bool, Prism::Node]]
      queue = [[tree, [], false, false]] #: Array[[Prism::Node, Array[Prism::ClassNode | Prism::ModuleNode], bool, bool]]
      while (node, around, singleton, blocked = queue.shift)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          around += [node]
          singleton = false
          blocked = false
        when Prism::SingletonClassNode
          next unless node.expression.is_a?(Prism::SelfNode) && !singleton

          singleton = true
        when Prism::BlockNode, Prism::LambdaNode then blocked = true
        when Prism::DefNode
          own = node.receiver
          next if around.empty? || !(own.nil? || (own.is_a?(Prism::SelfNode) && !singleton))

          Parameters.optional(node).each do |_, value|
            next unless Parameters.literal(value).nil? && alone?(value) && !(blocked && of_self?(value))

            found << [around, !blocked && (singleton || !own.nil?), value]
          end
          next
        end
        node.compact_child_nodes.each { queue << [_1, around, singleton, blocked] }
      end
      found
    end

    # Whether the expression reads nothing but the object, constants, and
    # what it makes itself.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def alone?(value)
      nodes = [[value, []]] #: Array[[Prism::Node, Array[Symbol]]]
      nodes.each do |node, bound|
        return false if AROUND.any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && CALLS_AROUND.include?(node.name)) || heredoc?(node)
        return false if node.is_a?(Prism::LocalVariableReadNode) && !bound.include?(node.name)

        bound += node.locals if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
        node.compact_child_nodes.each { nodes << [_1, bound] }
      end
      true
    end

    # Whether the expression reads self, by its name or by a call on it.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def of_self?(value)
      nodes = [value] #: Array[Prism::Node]
      nodes.each do |node|
        return true if node.is_a?(Prism::SelfNode) || (node.is_a?(Prism::CallNode) && node.receiver.nil?)

        nodes.concat(node.compact_child_nodes)
      end
      false
    end

    # The text of a heredoc stands apart from the expression.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def heredoc?(node)
      opening = case node
                when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode then node.opening
                end
      !opening.nil? && opening.start_with?("<<")
    end
  end
end
