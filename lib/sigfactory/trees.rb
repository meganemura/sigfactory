# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: a text in, what Prism makes of it out, parsed once however many
  # rules read the text. A run on an app asks some hundred questions of the
  # same few hundred texts, and each rule stands alone, so each parsed them.
  #
  # The text is known by its object and not by what it says: two files that
  # say the same have two trees, since the rules keep what they know of a
  # node by the node itself, with the file it stands in. A reader changes no
  # tree. It knows Prism and nothing of files.
  module Trees
    # A shorter text costs less to parse than to keep: most are strings in
    # the code that may be code themselves.
    SHORT = 200 #: Integer

    # The texts kept at most, the last ones asked for the first time.
    KEPT = 4_000 #: Integer

    # @rbs!
    #   self.@kept: Hash[String, [String, Prism::ParseResult]]
    #   self.@told: Hash[Prism::Node, Hash[Symbol, untyped]]

    # @rbs text: String
    #: (String) -> Prism::ParseResult
    def self.of(text)
      return Prism.parse(text) if text.bytesize < SHORT

      kept = @kept ||= {} #: Hash[String, [String, Prism::ParseResult]]
      kept.compare_by_identity
      # A string can be changed in place, so the copy says what was parsed.
      before, result = kept[text]
      return result if result && before == text

      told = @told ||= {} #: Hash[Prism::Node, Hash[Symbol, untyped]]
      told.compare_by_identity
      while kept.size >= KEPT
        past = kept.shift&.last&.last
        told.delete(past.value) if past
      end
      told.delete(result.value) if result
      result = Prism.parse(text)
      kept[text] = [text.dup, result]
      told[result.value] = {}
      result
    end

    # What the block says of a tree, asked once for each tree that `of`
    # keeps: the same files are read again with a few others beside them for
    # each question. The answer must follow from the tree alone, and it is
    # shared, so no reader changes it.
    #: [Answer] (Prism::Node, Symbol) { () -> Answer } -> Answer
    def self.once(tree, name)
      told = @told&.fetch(tree, nil)
      return yield unless told

      told.fetch(name) { told[name] = yield }
    end

    # Every node of a tree, a parent before its children, and the nodes that
    # stand less deep first.
    #: (Prism::Node) -> Array[Prism::Node]
    def self.nodes(tree)
      once(tree, :nodes) do
        nodes = [tree] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes
      end
    end
  end
end
