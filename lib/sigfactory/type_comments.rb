# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, the comments out in which its author says the type
  # of a value, as `#:` behind it or as `@type var` above. The
  # checker takes such a type as given, and nothing holds a value to it while
  # the code runs, so sigfactory lists them apart from what it has shown. It
  # knows Prism and nothing of the checker, files, or Rails.
  module TypeComments
    # One comment: its line, and the type or, for a variable, `q: String`.
    Claim = Data.define(
      :line, #: Integer
      :type #: String
    )

    PREMISE = "The value is what the comment beside it says; nothing holds it to that while the code runs." #: String

    AFTER = /\A#:\s*(\S.*)\z/ #: Regexp
    VARIABLE = /\A#\s*@type\s+(?:var|ivar|gvar|const)\s+(\S.*)\z/ #: Regexp

    # The macros whose comment says no type of a value: rbs-inline
    # reads one behind a def or an attribute as the type of the method, and
    # one on a line of its own as the type of the def below.
    MACROS = %i[attr_reader attr_writer attr_accessor].freeze #: Array[Symbol]

    # @rbs text: String
    #: (String) -> Array[Claim]
    def self.of(text)
      return [] unless text.include?("#:") || text.include?("@type")

      result = Trees.of(text)
      declared = nil #: Set[Integer]?
      result.comments.filter_map do |comment|
        place = comment.location
        said = place.slice
        if (variable = VARIABLE.match(said))
          Claim.new(line: place.start_line, type: variable[1].to_s.strip)
        elsif (after = AFTER.match(said)) && comment.trailing?
          next if (declared ||= declarations(result.value)).include?(place.start_line)

          Claim.new(line: place.start_line, type: after[1].to_s.strip)
        end
      end
    end

    # The lines that a def's head or an attribute ends on. A def with no
    # `end` has its value there too, and the checker reads the comment as
    # that of the value.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[Integer]
    def self.declarations(tree)
      lines = Set.new #: Set[Integer]
      queue = [tree] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        case node
        when Prism::DefNode
          lines << (node.rparen_loc || node.parameters&.location || node.name_loc).end_line unless node.equal_loc
        when Prism::CallNode
          lines << node.location.end_line if node.receiver.nil? && MACROS.include?(node.name)
        end
      end
      lines
    end
  end
end
