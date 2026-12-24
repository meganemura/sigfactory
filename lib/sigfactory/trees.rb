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

    # The trees kept at most, the last ones made.
    KEPT = 4_000 #: Integer

    # After how many new trees the ones of dropped texts go.
    SWEPT = 250 #: Integer

    # A text as it was when it was parsed, its tree, and what was said of it.
    # @rbs!
    #   type kept = [String, Prism::ParseResult, Hash[Symbol, untyped]]
    #   self.@found: ObjectSpace::WeakMap[String, kept]
    #   self.@told: ObjectSpace::WeakMap[Prism::Node, Hash[Symbol, untyped]]
    #   self.@kept: Array[kept]

    # The rounds write notes into the texts, so each round has new ones and
    # drops the last. Nobody can ask for the tree of a dropped text, and a
    # tree is many times as large as its text. So the text is held weakly
    # here, and @kept alone keeps a tree, until a sweep finds its text gone.
    # @rbs text: String
    #: (String) -> Prism::ParseResult
    def self.of(text)
      return Prism.parse(text) if text.bytesize < SHORT

      found = @found ||= ObjectSpace::WeakMap.new #: ObjectSpace::WeakMap[String, kept]
      # A string can be changed in place, so the copy says what was parsed.
      before, result = found[text]
      return result if result && before == text

      kept = @kept ||= [] #: Array[kept]
      kept.replace(found.values.last(KEPT - SWEPT)) if kept.size >= SWEPT && (kept.size % SWEPT).zero?
      # A tree holds the string it was made of, and `dup` of a frozen string
      # shares its bytes. Either would keep the text from going.
      copy = String.new(encoding: text.encoding) << text
      result = Prism.parse(copy)
      entry = [copy, result, {}] #: kept
      kept << entry
      found[text] = entry
      (@told ||= ObjectSpace::WeakMap.new)[result.value] = entry.last
      result
    end

    # What the block says of a tree, asked once for each tree that `of`
    # keeps: the same files are read again with a few others beside them for
    # each question. The answer must follow from the tree alone, and it is
    # shared, so no reader changes it.
    #: [Answer] (Prism::Node, Symbol) { () -> Answer } -> Answer
    def self.once(tree, name)
      told = @told && @told[tree]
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
