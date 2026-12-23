# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Which text of the app may give a controller another view than the one its
  # `helpers` gave when the app booted. It is pure: the app's texts in, the
  # first place out. A controller's `helpers` is a view that two variables
  # keep, made of the class that view_context_class gives from the modules in
  # _helpers. A text that names one of these counts, and so does one that
  # calls `helper` on a class it writes out, which adds a module once the app
  # runs. It knows Prism and nothing of files, Rails, or Steep.
  module ViewWrites
    NAMES = %w[helper_proxy @helper_proxy @_helper_proxy _helpers _helpers= @_helpers clear_helpers view_context_class view_context_class=
               build_view_context_class _build_view_context_class @view_context_class @_view_context_class].to_set.freeze #: Set[String]

    # The same in a text that the tree does not show as code, such as a
    # string that is run.
    SPELLED = /helper_proxy\b|(?<!\w)_helpers\b|\bclear_helpers\b|view_context_class\b/ #: Regexp
    SENDS = %i[send public_send __send__ method public_method].to_set.freeze #: Set[Symbol]
    # A name can also be written with an escape, or as literals side by side.
    HINT = /helper|_context|\\|["']\s*["']/ #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.place(texts)
      texts.sort.each do |path, text|
        return path if text.match?(SPELLED)
        next unless text.match?(HINT)

        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          return "#{path}:#{node.location.start_line}" if written?(node)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    #: (Prism::Node) -> bool
    def self.written?(node)
      return true if NAMES.include?(literal(node))
      return false unless node.is_a?(Prism::CallNode)

      return literal(node.arguments&.arguments&.first) == "helper" if SENDS.include?(node.name)

      node.name == :helper && !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode)
    end
    private_class_method :written?

    # What a symbol or a string spells, with the literals that Ruby joins.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped.scrub
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub : "\0" }.join
      end
    end
    private_class_method :literal
  end
end
