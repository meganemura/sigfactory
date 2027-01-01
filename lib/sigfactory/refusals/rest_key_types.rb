# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The refusals of a key that is no Symbol, where `**rest` takes it:
  #
  #     map "--version" => :version
  #     map %w[-v --version] => :version
  #
  # Since Ruby 2.7 a method with a `**rest` takes a key of any class there. RBS
  # has no word for the class of such a key, so the checker takes each for a
  # Symbol, and refuses the class body of many a command line tool.
  #
  # The refusal says which method it is about: the checker asks for `::Symbol`
  # only where the signature has a `**rest`, and for the names alone
  # (`:size`) where it has none. There Ruby raises, and the refusal stays. It
  # stays as well
  #
  # - for a String that spells a keyword of the method (`"size" => 1` for
  #   `size:`), which Ruby hands to the rest and not to the keyword,
  # - for a method that the app's code may define, since its body may take its
  #   own keys for symbols, and
  # - for a hash in braces, which is a positional argument.
  #
  # It is pure: a text, a diagnostic, and whether the app's code defines a
  # method of a name in. It knows Prism and nothing of Steep or files.
  class RestKeyTypes
    REFUSED = /\ACannot pass a value of type `(.+)` as an argument of type `(?:\((.+ \| )?::Symbol\)|::Symbol)`\z/m #: Regexp

    # @rbs @text: ^(String) -> String?
    # @rbs @defined: ^(String) -> bool

    # defined says whether the app's code may define a method of the name.
    # @rbs defined: ^(String) -> bool
    # @rbs &text: (String) -> String?
    #: (^(String) -> bool) { (String) -> String? } -> void
    def initialize(defined, &text)
      @defined = defined
      @text = text
    end

    # Whether the refusal is of such a key.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def taken?(diagnostic)
      return false unless diagnostic.id == "Ruby::ArgumentTypeMismatch" && (refused = REFUSED.match(diagnostic.message))
      # A call without braces starts where its first key does, and a method
      # that takes a Symbol there is refused the whole hash.
      return false if refused[1].to_s.start_with?("::Hash[", "{")

      call, key = keyed(diagnostic)
      return false unless call && key
      return false if key.is_a?(Prism::StringNode) && refused[2].to_s.split(" | ").include?(key.unescaped.to_sym.inspect)

      !@defined.call(call.name == :new ? "initialize" : call.name.to_s)
    end

    private

    # The call that holds a key at the place without braces, and the key.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> [Prism::CallNode?, Prism::Node?]
    def keyed(diagnostic)
      Trees.nodes(Trees.of(@text.call(diagnostic.path) || "").value).each do |node|
        next unless node.is_a?(Prism::CallNode)

        # `list["a" => 1]` has the keys in its last argument as well.
        last = node.arguments&.arguments&.last
        next unless last.is_a?(Prism::KeywordHashNode)

        last.elements.each do |pair|
          next unless pair.is_a?(Prism::AssocNode)

          at = pair.key.location
          return [node, pair.key] if at.start_line == diagnostic.line && at.start_character_column == diagnostic.column
        end
      end
      [nil, nil]
    end
  end
end
