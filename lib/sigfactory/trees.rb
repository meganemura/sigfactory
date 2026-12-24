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

    # @rbs text: String
    #: (String) -> Prism::ParseResult
    def self.of(text)
      return Prism.parse(text) if text.bytesize < SHORT

      kept = @kept ||= {} #: Hash[String, [String, Prism::ParseResult]]
      kept.compare_by_identity
      # A string can be changed in place, so the copy says what was parsed.
      before, result = kept[text]
      return result if result && before == text

      kept.shift while kept.size >= KEPT
      result = Prism.parse(text)
      kept[text] = [text.dup, result]
      result
    end
  end
end
