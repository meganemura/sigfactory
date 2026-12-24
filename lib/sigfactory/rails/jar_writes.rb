# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Which text of the app may put another object in place of a request's
  # cookie jar. It is pure: the app's texts in, the first place out. The jar
  # sits in the request's env under a header's name, so a text that writes the
  # request's cookie_jar, defines one, hands that name on, or spells the
  # header counts. `cookie_jar ||= other` does not, since the reader always
  # gives a jar. It knows Prism and nothing of files, Rails, or Steep.
  module JarWrites
    HEADER = "action_dispatch.cookies" #: String
    NAMES = ["cookie_jar", "cookie_jar=", HEADER].to_set.freeze #: Set[String]

    # The same in a text that the tree does not show as code, such as a
    # string that is run.
    SPELLED = /action_dispatch\.cookies\b|\bcookie_jar\s*=(?![=~])|["':]cookie_jar\b|\bdef\s+(?:\w+\.)?cookie_jar\b/ #: Regexp
    # A name can also be written with an escape, or as literals side by side.
    HINT = /cookie|action_dispatch|\\|["']\s*["']/ #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.place(texts)
      texts.sort.each do |path, text|
        return path if text.match?(SPELLED)
        next unless text.match?(HINT)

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
      when Prism::SymbolNode, Prism::StringNode then NAMES.include?(node.unescaped.scrub)
      # Ruby joins literals that stand side by side.
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        NAMES.include?(node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub : "\0" }.join)
      when Prism::DefNode then NAMES.include?(node.name.to_s)
      when Prism::CallNode, Prism::CallTargetNode then node.name == :cookie_jar=
      when Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.write_name == :cookie_jar=
      else false
      end
    end
    private_class_method :written?
  end
end
