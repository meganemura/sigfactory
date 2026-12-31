# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # Arguments in a form that the library takes and its signature leaves out,
  # each with the same call in a form that the signature has:
  #
  #     Order.where(["note LIKE ?", term])           where( "note LIKE ?", term )
  #     URI::HTTP.build({ host: "shop.example" })    build({ host: "shop.example", port: nil, ... })
  #
  # Active Record takes a condition in SQL with its values as one list too. The
  # signatures of `URI::HTTP.build` ask for every part, and Ruby for none. A
  # part that no such URI has, as `hots:`, is left out by Ruby without a word,
  # so a hash that names one stays as it is.
  #
  # The checker reads the values in both, and says what is left of its
  # refusals (LiteralShapes).
  #
  # It is pure: a call in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  module HandedForms
    CONDITIONS = %i[where not find_by find_by!].freeze #: Array[Symbol]
    WEB = %w[URI::HTTP URI::HTTPS ::URI::HTTP ::URI::HTTPS].freeze #: Array[String]

    # The parts that Ruby reads out of the hash, and the one that it takes
    # from the class whatever the hash says.
    PARTS = %w[userinfo host port path query fragment].freeze #: Array[String]
    SCHEME = "scheme" #: String

    # The comma behind a value, with the comments in front of it.
    COMMA = /\A(?:\s|#[^\n]*\n)*,/ #: Regexp

    # What marks the place of a value in a condition.
    MARKS = /[?%]|:\w/ #: Regexp

    # defines says whether a file of the project defines a method of a name.
    # @rbs call: Prism::CallNode
    # @rbs defines: ^(String) -> bool
    #: (Prism::CallNode, ^(String) -> bool, ?web: bool) -> Array[FilteredLists::place]
    def self.edits(call, defines, web: false)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      only = given.first
      return [] if given.size != 1 || only.nil?
      return listed(call, only) if CONDITIONS.include?(call.name) && !defines.call(call.name.to_s)

      call.name == :build && WEB.include?(call.receiver&.slice) ? parts(only, web && !defines.call("build")) : []
    end

    # The brackets of a list that starts with a text, or with a value that the
    # code does not show in front of others. A hash alone in a list is no
    # condition, while the signature takes one that stands by itself.
    # @rbs call: Prism::CallNode
    # @rbs list: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> Array[FilteredLists::place]
    def self.listed(call, list)
      return [] unless list.is_a?(Prism::ArrayNode) && (from = list.opening_loc) && (to = list.closing_loc) && from.slice == "["

      first = list.elements.first
      return [] unless first.is_a?(Prism::StringNode) || first.is_a?(Prism::InterpolatedStringNode) || (list.elements.size > 1 && !first.is_a?(Prism::SplatNode))

      last = list.elements.last
      return [] if last.nil? || (call.opening_loc.nil? && from.start_line != to.start_line)
      # `where(["paid", "shipped"])` has no place for the second one.
      return [] if first.is_a?(Prism::StringNode) && list.elements.size > 1 && !first.unescaped.match?(MARKS)

      # A comma of the call's own goes too: it cannot start a line, and a text that is no
      # Ruby would take every other edit of the file with it.
      own = call.closing_loc && call.slice.byteslice((to.end_offset - call.location.start_offset)..).to_s
      return [] if own&.match?(COMMA) && !own.start_with?(",")

      brackets = [FilteredLists.over(from, " "), FilteredLists.over(own&.start_with?(",") ? to.copy(length: 2) : to, " ")]
      tail = list.slice.byteslice((last.location.end_offset - list.location.start_offset)..).to_s
      comma = COMMA.match(tail)
      return brackets if comma.nil?
      return [] unless comma[0] == ","

      brackets.insert(1, FilteredLists.over(last.location.copy(start_offset: last.location.end_offset, length: 1), " "))
    end
    private_class_method :listed

    # The parts that the hash leaves out, each written as nil, one of them in
    # the place of the scheme, which the signature does not know.
    # @rbs hash: Prism::Node
    #: (Prism::Node, bool) -> Array[FilteredLists::place]
    def self.parts(hash, web)
      return [] unless hash.is_a?(Prism::HashNode) || hash.is_a?(Prism::KeywordHashNode)

      named = hash.elements.to_h do |pair|
        key = pair.key if pair.is_a?(Prism::AssocNode)
        [(key.unescaped if key.is_a?(Prism::SymbolNode)), pair]
      end
      left = PARTS - named.keys
      last = hash.elements.last
      return [] if last.nil? || named.size != hash.elements.size || !(named.keys - PARTS - [SCHEME]).empty?

      found = [] #: Array[FilteredLists::place]
      if (scheme = named[SCHEME])
        return [] unless scheme.is_a?(Prism::AssocNode) && (first = left.shift)

        if scheme.value.is_a?(Prism::StringNode)
          found << FilteredLists.over(scheme.location, "#{first}: nil")
        else
          return [] unless web

          # HTTP takes its scheme from the class. Keep the expression so
          # the checker still sees the calls that supply it.
          host = named["host"]
          return [] unless named.size == 2 && host.is_a?(Prism::AssocNode) && scheme.key.slice == "scheme:"
          return [] unless paired?(scheme.value, host.value)

          found << FilteredLists.over(scheme.key.location, "#{first}: (")
          found << FilteredLists.behind(scheme.value.location, "; nil)")
        end
      end
      found << FilteredLists.behind(last.location, left.map { ", #{_1}: nil" }.join) if left.any?
      found
    end
    private_class_method :parts

    # The scheme and host read from the same object.
    #: (Prism::Node, Prism::Node) -> bool
    def self.paired?(scheme, host)
      return false unless scheme.is_a?(Prism::CallNode) && host.is_a?(Prism::CallNode)
      return false unless scheme.name == :scheme && host.name == :host
      return false if scheme.arguments || host.arguments || scheme.block || host.block

      !scheme.receiver.nil? && scheme.receiver.slice == host.receiver&.slice
    end
    private_class_method :paired?
  end
end
