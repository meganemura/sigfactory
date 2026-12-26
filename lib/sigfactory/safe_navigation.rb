# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # What a condition gives where a `&.` in it stands on a nil. The checkers
  # follow `order&.paid?` to the reads behind it, and nothing further:
  # behind `order&.note.present?`, `order&.status == "paid"`, or
  # `return if order&.note.blank?` they still take `order` for nil.
  #
  # Ruby gives nil for `order&.status` where order is nil, so what the whole
  # condition gives there can be worked out from the text, as long as each
  # call on the way is one that nil and plain values answer as Ruby and
  # Active Support say (`ANSWERS`): `nil == "paid"` is false. Where the
  # condition is false then, order is not nil wherever it is true, and the
  # other way round. Any other call on the way, and any value the text does
  # not spell, leaves the answer open.
  #
  # It is pure: a node in, and it knows Prism alone.
  class SafeNavigation
    # What the text does not say.
    UNKNOWN = Object.new.freeze #: Object

    # A text of at least one character that the source does not give.
    FILLED = Object.new.freeze #: Object

    # The values that are one plain object, not nil.
    SPELLED = [Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode].freeze #: Array[singleton(Prism::Node)]

    NONE = Set.new.freeze #: Set[Prism::Node]

    # The calls worked out on each plain value.
    ANSWERS = {
      NilClass => %i[nil? to_s to_i to_a to_f == != ! present? blank? presence in?],
      TrueClass => %i[! == != nil? present? blank?],
      FalseClass => %i[! == != nil? present? blank?],
      Integer => %i[== != > < >= <= zero? positive? negative? nil?],
      Float => %i[== != > < >= <= zero? positive? negative? nil?],
      String => %i[== != empty? size length nil? present? blank? presence in? to_i to_s],
      Symbol => %i[== != nil? in?],
      Array => %i[include? empty? any? none? size length nil? present? blank?]
    }.freeze #: Hash[Class, Array[Symbol]]

    # The calls between a value and one the text spells.
    COMPARES = %i[== != > < >= <= include? empty? any? none? zero? positive? negative? size length].freeze #: Array[Symbol]

    # The classes and modules of Ruby that a plain value looks a method up in.
    PLAIN = %w[NilClass TrueClass FalseClass Integer Float Numeric String Symbol Array Comparable Enumerable Kernel Object BasicObject].freeze #: Array[String]

    # @rbs @replaced: Set[Symbol]

    # @rbs texts: Array[String]
    #: (Array[String]) -> void
    def initialize(texts)
      @replaced = Set.new #: Set[Symbol]
      names = [*ANSWERS.values.flatten, :try, :===].uniq.map { Regexp.escape(_1) }
      texts.each do |text|
        # A name as a string or a symbol may be handed to define_method or
        # alias_method.
        text.scan(/(?:define_method|alias_method|\balias)[\s(]*:?["']?(#{names.join("|")})(?![\w?!=])/) { @replaced << $1.to_s.to_sym }
        note(Trees.parse(text).value, true) if text.match?(/\bdef\s+(?:#{names.join("|")})(?![\w?!=])/)
      end
    end

    # Whether the condition holds where a `&.` in it stands on a nil, with
    # the receiver of each `&.` and the call itself, whose nil alone settles
    # that, the outer ones last. With false they are not nil wherever the
    # condition is true, with true wherever it is false. nil where no `&.` settles it, or where they
    # do not agree. filled are the nodes in it whose value is a text that is
    # never empty: `nil.to_s == params[:id]` is false where the route gives
    # the id.
    # @rbs condition: Prism::Node
    # @rbs filled: Set[Prism::Node]
    #: (Prism::Node, ?Set[Prism::Node]) -> [bool, Array[Prism::Node]]?
    def settled(condition, filled = NONE)
      return if writes?(condition)

      found = links(condition).filter_map do |link|
        value = value(condition, link, filled)
        receiver = link.receiver
        [value ? true : false, [receiver, link]] if receiver && !UNKNOWN.equal?(value)
      end #: Array[[bool, Array[Prism::Node]]]
      answers = found.map(&:first).uniq
      [answers.fetch(0), found.flat_map(&:last)] if answers.size == 1
    end

    # The receivers of the value of a `case` that are not nil in a `when`
    # whose every value the text spells, none of them nil:
    # `case order&.status when "paid"`.
    # @rbs value: Prism::Node
    # @rbs branch: Prism::WhenNode
    #: (Prism::Node, Prism::WhenNode) -> Array[Prism::Node]
    def chosen(value, branch)
      return [] if @replaced.include?(:===) || writes?(value) || !branch.conditions.all? { SPELLED.include?(_1.class) }

      links(value).select { value(value, _1, NONE).nil? }.flat_map { |link| [link.receiver, link].compact }
    end

    private

    # Notes the defs that a plain value may answer with: those outside the
    # app's own classes.
    # @rbs node: Prism::Node
    # @rbs lands: bool
    #: (Prism::Node, bool) -> void
    def note(node, lands)
      case node
      when Prism::ClassNode then lands = PLAIN.include?(node.constant_path.slice.delete_prefix("::"))
      when Prism::ModuleNode, Prism::BlockNode, Prism::LambdaNode then lands = true
      when Prism::DefNode then @replaced << node.name if lands && node.receiver.nil?
      end
      node.compact_child_nodes.each { note(_1, lands) }
    end

    # The calls that give nil on a nil receiver, `&.` and `try`, the inner
    # ones first.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::CallNode]
    def links(node)
      return [] if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

      inner = node.compact_child_nodes.flat_map { links(_1) }
      node.is_a?(Prism::CallNode) && gives_nil?(node) ? [*inner, node] : inner
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def gives_nil?(node) = !node.receiver.nil? && (node.safe_navigation? || (node.name == :try && !node.arguments.nil? && !@replaced.include?(:try)))

    # Whether the condition writes a local, which may be the one it reads.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def writes?(node) = node.class.name.to_s.match?(/Write|Target/) || node.compact_child_nodes.any? { writes?(_1) }

    # The value of the node where the receiver of the link is nil.
    # @rbs node: Prism::Node?
    # @rbs link: Prism::CallNode
    # @rbs filled: Set[Prism::Node]
    #: (Prism::Node?, Prism::CallNode, Set[Prism::Node]) -> untyped
    def value(node, link, filled)
      return nil if link.equal?(node)
      return FILLED if node && filled.include?(node)

      case node
      when Prism::NilNode then nil
      when Prism::TrueNode then true
      when Prism::FalseNode then false
      when Prism::IntegerNode, Prism::FloatNode then node.value
      when Prism::StringNode then node.unescaped
      when Prism::SymbolNode then node.unescaped.to_sym
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? value(body.body.first, link, filled) : UNKNOWN
      when Prism::ArrayNode
        elements = node.elements.map { value(_1, link, filled) }
        elements.any? { UNKNOWN.equal?(_1) || FILLED.equal?(_1) } ? UNKNOWN : elements
      when Prism::CallNode then answer(node, link, filled)
      else UNKNOWN
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs link: Prism::CallNode
    # @rbs filled: Set[Prism::Node]
    #: (Prism::CallNode, Prism::CallNode, Set[Prism::Node]) -> untyped
    def answer(node, link, filled)
      receiver = node.receiver ? value(node.receiver, link, filled) : UNKNOWN #: untyped
      return UNKNOWN if UNKNOWN.equal?(receiver)
      return nil if receiver.nil? && gives_nil?(node)

      given = (node.arguments&.arguments || []).map { value(_1, link, filled) }
      name = node.name
      return UNKNOWN if given.size > 1 || @replaced.include?(name) || node.block || given.any? { UNKNOWN.equal?(_1) }
      return compared(receiver, name, given) if [receiver, *given].any? { FILLED.equal?(_1) }
      return UNKNOWN if !ANSWERS.fetch(receiver.class, []).include?(name)

      blank =
        case receiver
        when String then receiver.match?(/\A[[:space:]]*\z/)
        when Array then receiver.empty?
        else !receiver
        end
      case name
      when :present? then !blank
      when :blank? then blank
      when :presence then blank ? nil : receiver
      when :in? then given.first.is_a?(Array) ? given.first.include?(receiver) : UNKNOWN
      else given.empty? ? receiver.public_send(name) : receiver.public_send(name, given.first)
      end
    rescue ArgumentError, TypeError, NoMethodError
      # A comparison that Ruby refuses raises in the app too.
      UNKNOWN
    end

    # What `==` and `!=` give where one side is a text that is not empty and
    # the other is no such text. Whether two texts are the same stays open.
    # @rbs receiver: untyped
    # @rbs name: Symbol
    # @rbs given: Array[untyped]
    #: (untyped, Symbol, Array[untyped]) -> untyped
    def compared(receiver, name, given)
      return UNKNOWN unless given.one? && %i[== !=].include?(name)

      other = FILLED.equal?(receiver) ? given.first : receiver
      other.nil? || other == "" ? name == :!= : UNKNOWN
    end
  end
end
