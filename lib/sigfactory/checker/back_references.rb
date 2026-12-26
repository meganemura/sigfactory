# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the same text with `$1` in place of each read of
  # "$&", "$`", "$'", and "$+" out, every line and column kept. Steep 2.1.0
  # knows no such read: it raises on one, and the whole file goes unchecked.
  # Both are a part of the last match, a String, or nil where nothing
  # matched, and the checker gives `$1` that type everywhere: it never
  # narrows it, so a test of the one says nothing of the other.
  #
  # The new name in `alias $MATCH $&` stays, since Ruby takes no `$1` there.
  # It knows Prism and nothing of Steep or files.
  module BackReferences
    READ = /\$[&`'+]/ #: Regexp

    # @rbs text: String
    #: (String) -> String
    def self.numbered(text)
      return text unless text.match?(READ)

      result = Trees.parse(text)
      return text unless result.success?

      bytes = text.b
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        next if node.is_a?(Prism::AliasGlobalVariableNode)

        bytes[node.location.start_offset, 2] = "$1" if node.is_a?(Prism::BackReferenceReadNode)
        queue.concat(node.compact_child_nodes)
      end
      bytes.force_encoding(text.encoding)
    end
  end
end
