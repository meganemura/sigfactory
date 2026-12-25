# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../facts"
require_relative "../trees"

module Sigfactory
  # Finds the refusals of a nil that a writer of a model puts in a column of
  # its own only until the next lines give it a value:
  #
  #     def sku=(text)
  #       self.product_id = nil
  #       if (product = Product.find_by(sku: text))
  #         self.product_id = product.id
  #       end
  #     end
  #
  # The column takes no null in the database, so its writer takes no nil in
  # the signatures. Rails keeps any value in the record until it is saved,
  # and here the code clears an old one first. Where no value comes, a
  # validation or the database says so, as for a record that never had one.
  #
  # It counts where a literal nil goes to a column through `self`, and the
  # statement behind it writes the same column and saves nothing. A nil that
  # stays, or one that goes to a method of the app, keeps its refusal.
  #
  # It is pure: a diagnostic, the text of its file, and the facts in. It knows
  # Prism and nothing of Steep or files.
  class ClearedColumns
    REFUSED = /\ACannot pass a value of type `nil` as an argument of type/ #: Regexp

    # What may put the record in the database between the two.
    SAVES = /\b(?:save|update\w*|insert\w*|upsert\w*|create\w*|touch|toggle|increment|decrement)!?(?!\w)/ #: Regexp

    # @rbs @facts: Facts
    # @rbs @defines: ^(String, String?) -> bool
    # @rbs @text: ^(String) -> String?

    # defines says whether the app may define a method of the name on an
    # object of the class.
    # @rbs facts: Facts
    # @rbs defines: ^(String, String?) -> bool
    # @rbs &text: (String) -> String?
    #: (Facts, ^(String, String?) -> bool) { (String) -> String? } -> void
    def initialize(facts, defines, &text)
      @facts = facts
      @defines = defines
      @text = text
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def cleared?(diagnostic)
      return false unless diagnostic.id == "Ruby::ArgumentTypeMismatch" && REFUSED.match?(diagnostic.message)

      cleared_in?(Trees.parse(@text.call(diagnostic.path) || "").value, diagnostic, [])
    end

    private

    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    # @rbs nesting: Array[String]
    #: (Prism::Node, Diagnostic, Array[String]) -> bool
    def cleared_in?(node, diagnostic, nesting)
      nesting = [*nesting, node.constant_path.slice.delete_prefix("::")] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      if node.is_a?(Prism::StatementsNode)
        node.body.each_with_index do |one, at|
          name = nil_to(one)
          next unless name && one.is_a?(Prism::CallNode) && one.arguments&.arguments&.first&.location&.then { [_1.start_line, _1.start_character_column] } == [diagnostic.line, diagnostic.column]

          behind = node.body.drop(at + 1).drop_while { nil_to(_1) }.first
          return column?(nesting.join("::"), name) && !behind.nil? && !behind.slice.match?(SAVES) && writes?(behind, one.name)
        end
      end
      node.compact_child_nodes.any? { cleared_in?(_1, diagnostic, nesting) }
    end

    # The name that `self.name = nil` writes.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def nil_to(node)
      return unless node.is_a?(Prism::CallNode) && node.attribute_write? && node.receiver.is_a?(Prism::SelfNode)

      given = node.arguments&.arguments || []
      node.name.to_s.delete_suffix("=") if given.one? && given.first.is_a?(Prism::NilNode)
    end

    # Whether the name is a column that takes no null, written by Rails.
    # @rbs owner: String
    # @rbs name: String
    #: (String, String) -> bool
    def column?(owner, name)
      column = @facts.model(owner)&.attributes&.find { _1.name == name }
      !column.nil? && !column.null && !@defines.call("#{name}=", owner)
    end

    # Whether the node writes a value to the name through `self`.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def writes?(node, name)
      return false if node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)
      return true if node.is_a?(Prism::CallNode) && node.name == name && node.receiver.is_a?(Prism::SelfNode) && nil_to(node).nil?

      node.compact_child_nodes.any? { writes?(_1, name) }
    end
  end
end
