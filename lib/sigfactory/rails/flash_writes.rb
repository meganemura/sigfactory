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
    HINT = /#\{|action_dispatch|flash|Flash|KEY|\\|["\x27]\s*["\x27]/ #: Regexp
    SPELLED = /action_dispatch\.request\.flash_hash\b|\bFlash\s*::\s*KEY\b|\.\s*flash\s*=(?![=~])/ #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.place(texts)
      texts.sort.each do |path, text|
        next unless text.match?(HINT)
        return path if text.match?(SPELLED)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          return "#{path}:#{node.location.start_line}" if written?(node)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    #: (Prism::Node) -> bool
    def self.written?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        name = Outline.spelled(node)
        !name.nil? && NAMES.include?(name.scrub)
      when Prism::DefNode then node.name == :flash_hash || node.name == :flash=
      when Prism::CallNode, Prism::CallTargetNode then node.name == :flash=
      when Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.write_name == :flash=
      else false
      end
    end
    private_class_method :written?
  end
end
