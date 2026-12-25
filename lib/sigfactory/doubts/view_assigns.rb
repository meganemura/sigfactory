# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../trees"

module Sigfactory
  # The variables that code writes on a view by the names it gives. Action
  # View sets one for each of a view's assigns: `assign(:story, story)` in a
  # helper or view spec, `view.assign("story" => story)`, and
  # `render(inline: text, assigns: { story: })` outside a request. No text
  # there holds `@story`. It is pure: the texts in, the names out. It knows
  # Prism and nothing of files or the booted app, and it does not say which
  # views the names are for.
  module ViewAssigns
    NAME = :assign #: Symbol
    KEYWORD = "assigns" #: String
    # A controller's own answer for the variables of its view.
    ANSWER = :view_assigns #: Symbol
    # What says which variables stay out of that answer.
    KEPT_BACK = /\b(?:_protected_ivars|PROTECTED_IVARS|\w*PROTECTED_INSTANCE_VARIABLES)\b/ #: Regexp
    # The calls that take a method by its name, to call it later or to give
    # it another one. Any other call may take the word for a name of its own,
    # as `post(:assign)` in the routes does.
    TAKES = %i[method public_method instance_method public_instance_method alias_method define_method].freeze #: Array[Symbol]

    # Each variable written so, as `@story`, with the first place, and nil
    # for one whose name the text does not give.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String?, String]
    def self.written(texts)
      found = {} #: Hash[String?, String]
      texts.each do |path, text|
        if (at = text.scrub.index(KEPT_BACK))
          found[nil] ||= "#{path}:#{text.scrub[0, at].to_s.count("\n") + 1}"
        end
        next unless text.scrub.match?(/\bassigns?\b|\bview_assigns\b|\bActionView\b/)

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        while (node = nodes.pop)
          nodes.concat(node.compact_child_nodes)
          names(node)&.each { |name| found[name] ||= "#{path}:#{node.location.start_line}" }
        end
      end
      found
    end

    # What a node writes on a view, nil where it writes nothing there.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String?]?
    def self.names(node)
      case node
      when Prism::DefNode then [nil] if node.name == ANSWER
      when Prism::AliasMethodNode then [nil] if spelled(node.new_name) == ANSWER.to_s || spelled(node.old_name) == NAME.to_s
      when Prism::BlockArgumentNode then [nil] if spelled(node.expression) == NAME.to_s
      when Prism::AssocNode then keys(node.value) if spelled(node.key) == KEYWORD
      when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
        [nil] if (node.arguments&.arguments || []).any? { spelled(_1) == KEYWORD }
      when Prism::CallNode then given(node)
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String?]?
    def self.given(node)
      name = node.name
      arguments = node.arguments&.arguments || []
      # `define_method(:view_assigns)` answers it too, as any other macro may
      # that takes the name.
      return [nil] if !ClosedWorld::SENDS.include?(name) && arguments.any? { spelled(_1) == ANSWER.to_s }
      return [nil] if name == :[]= && spelled(arguments.first) == KEYWORD
      return [nil] if TAKES.include?(name) && arguments.any? { spelled(_1) == NAME.to_s }

      # `ActionView::Base.new(lookup, { story: }, controller)`.
      return arguments[1] && keys(arguments[1]) if name == :new && node.receiver&.slice.to_s.include?("ActionView")

      while ClosedWorld::SENDS.include?(name) && (sent = spelled(arguments.first))
        name = sent.to_sym
        arguments = arguments.drop(1)
      end
      return unless name == NAME && (first = arguments.first)

      variable = spelled(first)
      variable ? ["@#{variable}"] : keys(first)
    end

    # The variables that a hash of assigns names.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String?]
    def self.keys(node)
      return [nil] unless node.is_a?(Prism::HashNode) || node.is_a?(Prism::KeywordHashNode)

      node.elements.map { |each| each.is_a?(Prism::AssocNode) && (name = spelled(each.key)) ? "@#{name}" : nil }
    end

    # The text of a symbol or a string that holds no code.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.spelled(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped.scrub : nil

    private_class_method :names, :given, :keys, :spelled
  end
end
