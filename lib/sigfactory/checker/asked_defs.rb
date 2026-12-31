# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text and the lines of some calls in, the same text with the
  # inside of every def that holds none of those lines blanked, every line
  # and column kept, out. ScarpProject asks Steep about a few refused calls
  # of a file (Project#refused_by_choice). Steep has no way to check a part
  # of a file, and in a long one it spent most of the time on the other
  # defs. What it says of a call never depends on them: it takes a method's
  # type from its signature, never from its body, and a local ends with its
  # def.
  #
  # It cuts only what it is sure of. The code outside every def stays, since
  # a local there is seen by all of it. So does a def written with `=`, and
  # a whole text that Ruby refuses once cut, as when a heredoc opened before
  # the def has its text inside it. It knows Prism and nothing of Steep or
  # files.
  module AskedDefs
    # A comment Steep reads as a start or an end counts for the lines
    # between, wherever the two are written.
    IGNORES = "steep:ignore" #: String

    # @rbs text: String
    # @rbs lines: Array[Integer]
    #: (String, Array[Integer]) -> String
    def self.only(text, lines)
      return text if !text.valid_encoding? || text.include?(IGNORES)

      result = Trees.parse(text)
      return text unless result.success?

      bytes = text.b
      ranges = unasked(result.value, lines)
      # A heredoc can end after the def that opened it, or start in
      # its parameter list. Cutting just one end can turn string content
      # into valid Ruby that introduces locals outside the def.
      if !ranges.empty? && text.include?("<<")
        Trees.nodes(result.value).each do |node|
          case node
          when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode
            next unless node.heredoc? && (opening = node.opening_loc) && (closing = node.closing_loc)

            first = opening.start_offset
            last = closing.end_offset
            ranges.reject! do |range|
              (first < range.begin && range.begin < last) || (first < range.end && range.end < last)
            end
          end
        end
      end
      # From the last one back, since a character of several bytes becomes
      # one space.
      ranges.sort_by { -_1.begin }.each do |range|
        inside = (bytes[range] || "").force_encoding(text.encoding)
        bytes[range] = blank(inside).b
      end
      cut = bytes.force_encoding(text.encoding)
      Prism.parse_success?(cut) ? cut : text
    end

    # The bytes from the end of what each def takes to its `end`, for the
    # outermost defs that hold none of the lines.
    # @rbs root: Prism::Node
    # @rbs lines: Array[Integer]
    #: (Prism::Node, Array[Integer]) -> Array[Range[Integer]]
    def self.unasked(root, lines)
      found = [] #: Array[Range[Integer]]
      queue = [root] #: Array[Prism::Node]
      while (node = queue.pop)
        if node.is_a?(Prism::DefNode) && (last = node.end_keyword_loc) && lines.none? { _1.between?(node.location.start_line, node.location.end_line) }
          head = node.rparen_loc || node.parameters&.location || node.name_loc
          found << (head.end_offset...last.start_offset)
        else
          queue.concat(node.compact_child_nodes)
        end
      end
      found
    end

    # A def on one line needs something between its name and its `end`.
    # @rbs inside: String
    #: (String) -> String
    def self.blank(inside)
      blanked = inside.gsub(/[^\r\n]/, " ")
      blanked.include?("\n") ? blanked : blanked.sub(" ", ";")
    end
  end
end
