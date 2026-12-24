# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The slices that start where the value does:
  #
  #     digest[0, 8].upcase
  #     day = at.to_s[..9]
  #     File.join(dir, digest[0, 2])
  #
  # `String#[]` and `Array#[]` give nil only for a place behind the end, and
  # the start of a value is never one: an empty string gives an empty one. The
  # signature has one answer for every place, a value or nil. `edits` writes
  # `(digest[0, 8]||::Kernel.raise)` in place of such a slice, and the checker
  # says what is left of its refusals (LiteralShapes). A size that the text
  # does not give may be negative, and that gives nil.
  #
  # It is pure: a call and the methods the checker found for it in, the places
  # of its text and what to write there out. It knows Prism and nothing of
  # Steep or files.
  module LeadingSlices
    CALLED = /\[\s*(?:0\s*[,.]|\.\.)|\bslice\(/ #: Regexp

    NAMES = %i[[] slice].freeze #: Array[Symbol]

    # Whose method the slice has to be. A line may hold others of the name,
    # and the checker's calls have no column: these two take no two places.
    OWN = %w[::String#[] ::String#slice ::Array#[] ::Array#slice].freeze #: Array[String]
    BESIDE = %w[::Hash#[] ::MatchData#[]].freeze #: Array[String]

    # The places, each as FilteredLists gives it.
    # @rbs call: Prism::CallNode
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::CallNode) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(call, &reached)
      return [] unless leading?(call)

      names = reached.call(call)
      return [] unless names.intersect?(OWN) && (names - OWN - (call.arguments&.arguments&.one? ? [] : BESIDE)).empty?

      [FilteredLists.front(call.location, "("), FilteredLists.behind(call.location, "||::Kernel.raise)")]
    end

    # Whether the call takes a slice from the start, by numbers written out.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.leading?(call)
      return false unless NAMES.include?(call.name) && call.receiver && !call.safe_navigation? && !call.block

      from, size, *more = call.arguments&.arguments || [] #: Array[Prism::Node]
      if from.is_a?(Prism::RangeNode)
        size.nil? && (from.left.nil? || zero?(from.left)) && (from.right.nil? || from.right.is_a?(Prism::IntegerNode))
      else
        more.empty? && zero?(from) && size.is_a?(Prism::IntegerNode) && !size.value.negative?
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.zero?(node) = node.is_a?(Prism::IntegerNode) && node.value.zero?
    private_class_method :zero?
  end
end
