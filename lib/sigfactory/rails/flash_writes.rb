# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # RequestMethods#flash trusts a truthy value already stored under Flash::KEY.
  # The controller, the view and TestProcess all read that same request.
  module FlashWrites
    HEADER = "action_dispatch.request.flash_hash" #: String
    NAMES = ["flash=", HEADER].freeze #: Array[String]
    HINT = /#\{|action_dispatch|flash|Flash|KEY|\\|["']\s*["']/ #: Regexp
    SPELLED = /action_dispatch\.request\.flash_hash\b|\bFlash\s*::\s*KEY\b|\.\s*flash\s*=(?![=~])/ #: Regexp

    READS = %i[get_header has_header? delete_header [] fetch fetch_values dig key? has_key? include? member? values_at delete].freeze #: Array[Symbol]
    COMPARES = %i[== != eql? equal? ===].freeze #: Array[Symbol]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.place(texts)
      texts.sort.each do |path, text|
        next unless text.match?(HINT)
        # A read passes the key too. Exempt just the argument node so
        # another occurrence in the same expression still counts.
        reads = {} #: Hash[Integer, bool]

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          note_reads(node, reads) if node.is_a?(Prism::CallNode)
          return "#{path}:#{node.location.start_line}" if !reads[node.object_id] && written?(node)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    #: (Prism::Node) -> bool
    def self.clears?(node)
      node.is_a?(Prism::NilNode) || node.is_a?(Prism::FalseNode)
    end
    private_class_method :clears?

    # Flash#flash ignores nil and false, and rebuilds from the session.
    # Do not skip the receiver, a block, or a second write in an argument.
    #: (Prism::CallNode, Hash[Integer, bool]) -> void
    def self.note_reads(node, reads)
      args = node.arguments&.arguments || []
      if COMPARES.include?(node.name)
        receiver = node.receiver
        reads[receiver.object_id] = true if receiver && header?(receiver)
      elsif node.name == :flash=
        reads[node.object_id] = true if args.one? && clears?(args.fetch(0))
        return
      elsif %i[set_header []= store].include?(node.name)
        return unless args.size == 2 && clears?(args.fetch(1))
      elsif !READS.include?(node.name)
        return
      end
      key = args.first
      reads[key.object_id] = true if key && header?(key)
    end
    private_class_method :note_reads

    #: (Prism::Node) -> bool
    def self.header?(node)
      case node
      when Prism::ConstantPathNode
        parent = node.parent
        node.name == :KEY && (parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode)) && parent.name == :Flash
      when Prism::StringNode, Prism::InterpolatedStringNode
        Outline.spelled(node) == HEADER
      else false
      end
    end
    private_class_method :header?

    #: (Prism::Node) -> bool
    def self.written?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        name = Outline.spelled(node)
        !name.nil? && (NAMES.include?(name.scrub) || name.scrub.match?(SPELLED))
      when Prism::ConstantPathNode then header?(node)
      when Prism::DefNode then node.name == :flash_hash && !node.receiver.nil?
      when Prism::CallNode, Prism::CallTargetNode then node.name == :flash=
      when Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.write_name == :flash=
      else false
      end
    end
    private_class_method :written?
  end
end
