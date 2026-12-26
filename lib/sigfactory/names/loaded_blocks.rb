# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # The blocks that Zeitwerk runs with a class it has loaded, as in
  # `Rails.autoloaders.main.on_load("Shelf") { |shelf| shelf.include Loud }`.
  # The string names the class, so the block's parameter holds that constant.
  # Every reader that asks what a call mixes in looks for a constant, so the
  # texts are given to them with the constant in place of the parameter: one
  # place here, in place of a rule in each reader. It is pure: texts in,
  # texts out, each line where it was. It knows Prism and nothing of Steep,
  # files, or which classes the app has.
  module LoadedBlocks
    # The loaders that Rails sets up. Any other object may have an on_load of
    # its own.
    LOADERS = %w[Rails.autoloaders.main Rails.autoloaders.once].freeze #: Array[String]

    # A text that may give a loader another on_load, or Rails other loaders.
    REPLACES = /\bdef\s+(?:[\w:]+\.)?(?:on_load|autoloaders|main|once|run_on_load_callbacks)\b|(?::|["'])(?:on_load|autoloaders|run_on_load_callbacks)\b/ #: Regexp

    # The path of a constant, which is all that on_load takes for one class.
    PATH = /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/ #: Regexp

    # What may write the parameter where no node of the block says so: the
    # block of another call, which that call may ask for its binding.
    HIDING = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::BlockArgumentNode, Prism::ImplicitNode].freeze #: Array[Class]

    # Whether the loaders of the app are Rails' own, as far as all of its
    # texts say.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.plain?(texts) = texts.none? { |_, text| text.scrub.match?(REPLACES) }

    # The texts with the constant in place of the parameter. The same object
    # where no text has such a block.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.named(texts)
      changed = texts.filter_map { |path, text| (out = in_text(text)) && [path, out] if text.valid_encoding? && text.include?("autoloaders") }
      changed.empty? ? texts : texts.merge(changed.to_h)
    end

    # The paths of the constants whose blocks a text gives to a loader.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.paths(text)
      return [] unless text.valid_encoding? && text.include?("autoloaders")

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.filter_map do |node|
        nodes.concat(node.compact_child_nodes)
        path(node)
      end
    end

    # The path that a call gives a loader's on_load, nil for any other node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.path(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :on_load && LOADERS.include?(node.receiver&.slice.to_s.delete_prefix("::"))

      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      first = given.first
      first.unescaped if given.one? && first.is_a?(Prism::StringNode) && first.unescaped.match?(PATH)
    end
    private_class_method :path

    # The text with its blocks changed, nil where it has none.
    # @rbs text: String
    #: (String) -> String?
    def self.in_text(text)
      edits = [] #: Array[[Prism::Location, String]]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        edits.concat(edits_of(node)) if node.is_a?(Prism::CallNode)
      end
      return if edits.empty?

      # The offsets are bytes.
      bytes = text.b
      edits.sort_by { -_1.first.start_offset }.each { |at, name| bytes[at.start_offset...at.end_offset] = name.b }
      out = bytes.force_encoding(text.encoding)
      out if Prism.parse_success?(out)
    end
    private_class_method :in_text

    # The reads of the parameter of a block that such a call takes, each with
    # the constant.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[[Prism::Location, String]]
    def self.edits_of(node)
      none = [] #: Array[[Prism::Location, String]]
      block = node.block
      path = path(node)
      return none unless path && block.is_a?(Prism::BlockNode)

      name = parameter(block) or return none
      inside = [block.body].compact #: Array[Prism::Node]
      inside.each { inside.concat(_1.compact_child_nodes) }
      return none if inside.any? { |each| HIDING.any? { each.is_a?(_1) } || writes?(each, name) || hidden?(each) }

      inside.select { read?(_1, name) }.map { [_1.location, "::#{path}"] }
    end
    private_class_method :edits_of

    # The name of the first parameter, :it where the block has none.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Symbol?
    def self.parameter(block)
      given = block.parameters
      case given
      when Prism::NumberedParametersNode then :_1
      when Prism::ItParametersNode then :it
      when Prism::BlockParametersNode
        first = given.parameters&.requireds&.first
        first.name if first.is_a?(Prism::RequiredParameterNode)
      end
    end
    private_class_method :parameter

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.writes?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
           Prism::LocalVariableOperatorWriteNode then node.name == name
      else false
      end
    end
    private_class_method :writes?

    # A call that may write a local by its name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.hidden?(node) = node.is_a?(Prism::CallNode) && %i[binding eval instance_eval class_eval module_eval].include?(node.name)
    private_class_method :hidden?

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.read?(node, name)
      node.is_a?(Prism::ItLocalVariableReadNode) || (node.is_a?(Prism::LocalVariableReadNode) && node.name == name)
    end
    private_class_method :read?
  end
end
