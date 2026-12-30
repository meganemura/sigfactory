# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # Arguments in a form that the library takes and its signature leaves out,
  # each with the same call in a form that the signature has:
  #
  #     Order.where(["note LIKE ?", term])           where( "note LIKE ?", term )
  #     URI::HTTP.build({ host: "shop.example" })    build(({ host: "shop.example" };[]))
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

    # The parts that Ruby reads out of the hash. It gives the scheme of the
    # class whatever the hash says.
    PARTS = %w[scheme userinfo host port path query fragment].freeze #: Array[String]

    # defines says whether a file of the project defines a method of a name.
    # @rbs call: Prism::CallNode
    # @rbs defines: ^(String) -> bool
    #: (Prism::CallNode, ^(String) -> bool) -> Array[FilteredLists::place]
    def self.edits(call, defines)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      only = given.first
      return [] if given.size != 1 || only.nil?
      return listed(only) if CONDITIONS.include?(call.name) && !defines.call(call.name.to_s)
      return [] unless call.name == :build && WEB.include?(call.receiver&.slice) && parts?(only)

      bare = only.is_a?(Prism::KeywordHashNode)
      [FilteredLists.front(only.location, bare ? "({" : "("), FilteredLists.behind(only.location, bare ? "};[])" : ";[])")]
    end

    # The brackets of a list that starts with a text, or with a value that the
    # code does not show in front of others. A hash alone in a list is no
    # condition, while the signature takes one that stands by itself.
    # @rbs list: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def self.listed(list)
      return [] unless list.is_a?(Prism::ArrayNode) && (from = list.opening_loc) && (to = list.closing_loc) && from.slice == "["

      first = list.elements.first
      return [] unless first.is_a?(Prism::StringNode) || first.is_a?(Prism::InterpolatedStringNode) || (list.elements.size > 1 && !first.is_a?(Prism::SplatNode))

      [from, to].map { FilteredLists.over(_1, " ") }
    end
    private_class_method :listed

    # @rbs hash: Prism::Node
    #: (Prism::Node) -> bool
    def self.parts?(hash)
      return false unless hash.is_a?(Prism::HashNode) || hash.is_a?(Prism::KeywordHashNode)

      hash.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && PARTS.include?(key.unescaped) }
    end
    private_class_method :parts?
  end
end
