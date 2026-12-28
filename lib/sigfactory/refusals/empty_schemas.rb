# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The request for a type of an empty list or hash that strong parameters
  # take as a shape:
  #
  #     params.require(:order).permit(:note, tags: [], options: {})
  #
  # The checker asks for the type of each empty literal, since it may be filled
  # later. This one never is: Rails reads `[]` as "a list of plain values" and
  # `{}` as "any hash", so no type would say more.
  #
  # It is pure: a text and a diagnostic in, whether it is such a request out.
  # It knows Prism and nothing of Steep or files.
  module EmptySchemas
    ID = "Ruby::UnannotatedEmptyCollection" #: String

    # The methods of strong parameters that take a shape.
    TAKES = %i[permit expect expect!].freeze #: Array[Symbol]

    # @rbs diagnostic: Diagnostic
    # @rbs &text: (String) -> String?
    #: (Diagnostic) { (String) -> String? } -> bool
    def self.asks?(diagnostic)
      return false unless diagnostic.id == ID

      node = Trees.of(yield(diagnostic.path) || "").value #: Prism::Node
      shape = false
      loop do
        location = node.location
        return shape if (node.is_a?(Prism::ArrayNode) || node.is_a?(Prism::HashNode)) && node.elements.empty? &&
          location.start_line == diagnostic.line && location.start_character_column == diagnostic.column

        # Only a literal inside the arguments is read as a part of the shape.
        inside = node.is_a?(Prism::ArgumentsNode) || node.is_a?(Prism::KeywordHashNode) || node.is_a?(Prism::HashNode) || node.is_a?(Prism::ArrayNode) || node.is_a?(Prism::AssocNode)
        shape &&= inside
        shape = true if node.is_a?(Prism::CallNode) && TAKES.include?(node.name) && node.receiver
        below = node.compact_child_nodes.find { |child| holds?(child.location, diagnostic) }
        return false unless below

        node = below
      end
    end

    # @rbs location: Prism::Location
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location, Diagnostic) -> bool
    def self.holds?(location, diagnostic)
      at = [diagnostic.line, diagnostic.column]
      ([location.start_line, location.start_character_column] <=> at).to_i <= 0 && ([location.end_line, location.end_character_column] <=> at).to_i.positive?
    end
    private_class_method :holds?
  end
end
