# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The attributes of a factory that the block of another attribute reads:
  #
  #     factory :order do
  #       transient { gift { nil } }
  #       customer
  #       note { gift&.message }
  #       buyer { customer }
  #     end
  #
  # FactoryBot runs such a block on an evaluator, and gives the evaluator of a
  # factory a method for each attribute of the factory, and for each one of the
  # traits it is built with (`Evaluator.define_attribute`). The signature of
  # Evaluator holds none of them, since each factory has its own.
  #
  # So a name that the factory, or a trait around the block, declares in the
  # same file is no finding there. One that no block around it declares stays,
  # as a misspelled one does, and so does one of another factory or of a trait
  # that is not around it, which may not be in the build.
  #
  # It is pure: a text and a diagnostic in. It knows Prism, the names of
  # FactoryBot's definitions, and nothing of Steep or files.
  class FactoryNames
    REFUSED = /\AType `::FactoryBot::(?:Evaluator|Decorator::AttributeHash)` does not have method `(\w+)`/ #: Regexp

    # The definitions whose blocks hold attributes. What a `transient` block
    # declares is the factory's or the trait's around it.
    HOLDERS = %i[factory trait].freeze #: Array[Symbol]

    # The definitions that give the attribute's name as their first argument.
    NAMED = %i[association sequence add_attribute].freeze #: Array[Symbol]

    # The other calls of a definition, which declare no attribute.
    OTHERS = %i[factory trait transient traits_for_enum after before callback to_create skip_create initialize_with aliases].to_set.freeze #: Set[Symbol]

    # @rbs @text: ^(String) -> String?
    # @rbs @answered: Hash[String, Set[[Integer, Integer]]]

    # @rbs &text: (String) -> String?
    #: () { (String) -> String? } -> void
    def initialize(&text)
      @text = text
      @answered = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(diagnostic)
      return false unless diagnostic.id == "Ruby::NoMethod" && REFUSED.match?(diagnostic.message)

      places = @answered[diagnostic.path] ||= Set.new.tap { |found| read(Trees.parse(@text.call(diagnostic.path) || "").value, Set.new, found) }
      places.include?([diagnostic.line, diagnostic.column])
    end

    private

    # Each call with no receiver and no argument, in a factory's block, of a
    # name that the blocks around it declare.
    # @rbs node: Prism::Node
    # @rbs names: Set[Symbol]
    # @rbs found: Set[[Integer, Integer]]
    #: (Prism::Node, Set[Symbol], Set[[Integer, Integer]]) -> void
    def read(node, names, found)
      if node.is_a?(Prism::CallNode) && node.receiver.nil?
        block = node.block
        if HOLDERS.include?(node.name) && block.is_a?(Prism::BlockNode)
          names |= declared(block.body)
        elsif names.include?(node.name) && node.arguments.nil? && block.nil?
          place = node.location
          found << [place.start_line, place.start_character_column]
        end
      end
      node.compact_child_nodes.each { read(_1, names, found) }
    end

    # The names that the statements of a definition's block declare.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Set[Symbol]
    def declared(body)
      return Set.new unless body.is_a?(Prism::StatementsNode)

      names = Set.new #: Set[Symbol]
      body.body.each do |node|
        next unless node.is_a?(Prism::CallNode) && node.receiver.nil?

        first = node.arguments&.arguments&.first
        block = node.block
        if node.name == :transient && block.is_a?(Prism::BlockNode) then names.merge(declared(block.body))
        elsif NAMED.include?(node.name) then names << first.unescaped.to_sym if first.is_a?(Prism::SymbolNode)
        elsif !OTHERS.include?(node.name) && node.arguments.nil? then names << node.name
        end
      end
      names
    end
  end
end
