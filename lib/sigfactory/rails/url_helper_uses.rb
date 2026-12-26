# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Which text of the app may change what `Rails.application.routes.url_helpers`
  # answers. It is pure: the app's texts in, the first place out. The module
  # has no name, so code reaches it only through a call of url_helpers, the
  # route set's own modules, or the variables that keep them. It lists the
  # uses that only read, a call of a route helper and an include or an extend
  # of the module, and counts every other one, since the module handed on may
  # get a method anywhere. The block of a `direct` or a `resolve` route runs
  # with the module as self, so there every call on self counts that is not
  # known to only read. It knows Prism and nothing of files, Rails, or
  # Steep.
  module UrlHelperUses
    # The library's names for the module, the modules it extends, the class
    # that makes it, and the variables that keep it.
    NAMES = %w[url_helpers named_routes named_routes= path_helpers_module url_helpers_module generate_url_helpers route_set_class route_set_class=
               @routes @url_helpers_with_paths @named_routes].to_set.freeze #: Set[String]
    HINT = /url_helpers|named_routes|path_helpers_module|route_set_class|@routes\b|\b(?:direct|resolve)\b/ #: Regexp

    # What a call on the module reads: a route helper, or one of the methods
    # that make a path or a URL from a record or options, or one that asks
    # what the module answers.
    READS = /_(?:path|url)\z|\A(?:url_for|full_url_for|route_for|url_options|respond_to\?)\z/ #: Regexp
    ROUTES = %i[direct resolve].to_set.freeze #: Set[Symbol]
    # What Kernel answers and leaves self as it is.
    PLAIN = %i[raise fail format sprintf rand lambda proc loop catch throw puts p pp warn Array String Integer Float Hash Rational].to_set.freeze #: Set[Symbol]
    MIXES = %i[include extend].to_set.freeze #: Set[Symbol]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.place(texts)
      texts.sort.each do |path, text|
        # A name can be written with an escape, which only the parser reads.
        next unless text.match?(HINT) || text.include?("\\")

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        read = Set.new.compare_by_identity #: Set[Prism::Node?]
        nodes.each do |node|
          if node.is_a?(Prism::CallNode)
            return "#{path}:#{node.location.start_line}" if on_self?(node)

            read << node.receiver if node.name.match?(READS)
            read.merge(node.arguments&.arguments || []) if MIXES.include?(node.name) && node.receiver.nil?
          end
          return "#{path}:#{node.location.start_line}" if named?(node) && !read.include?(node)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    # Whether the call draws a route whose block may change its self.
    #: (Prism::CallNode) -> bool
    def self.on_self?(call)
      return false unless ROUTES.include?(call.name) && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode))
      return true if call.block.is_a?(Prism::BlockArgumentNode)

      nodes = [call.block&.body].compact #: Array[Prism::Node]
      read = Set.new.compare_by_identity #: Set[Prism::Node?]
      nodes.each do |node|
        case node
        when Prism::CallNode
          reads = node.name.match?(READS)
          return true if node.receiver.nil? && !reads && !PLAIN.include?(node.name)

          read << node.receiver if reads
        when Prism::SelfNode
          return true unless read.include?(node)
        when Prism::DefNode, Prism::AliasMethodNode, Prism::UndefNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
          return true
        end
        nodes.concat(node.compact_child_nodes)
      end
      false
    end
    private_class_method :on_self?

    #: (Prism::Node) -> bool
    def self.named?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then NAMES.include?(node.unescaped.scrub)
      when Prism::CallNode then NAMES.include?(node.name.to_s)
      when Prism::DefNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
           Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        NAMES.include?(node.name.to_s)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode
        NAMES.include?(node.is_a?(Prism::CallTargetNode) ? node.name.to_s : node.write_name.to_s)
      else false
      end
    end
    private_class_method :named?
  end
end
