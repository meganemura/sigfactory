# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "results"

module Sigfactory
  # What a view gives for a name that a delegate asks it for, as
  # `delegate :tag, :link_to, to: :context` does in a class that a helper
  # hands itself to: the method of the app's own that answers, or the type
  # that a contract gives the method of Rails. The delegate hands its
  # arguments on as they came, so a method of Rails with several overloads
  # says what the delegate returns only where each returns the same, or where
  # the delegate is called with no argument, as `tag.div` calls `tag`.
  #
  # An object that holds the helper is a view, or one of a class whose
  # statement includes it, which Signatures asks too. `cart.extend(CartHelper)`
  # gives one that no statement shows, so a text that names the module in
  # another place than such a statement ends the answers for it (held).
  #
  # It is pure: the text of a method's type in, what it returns out.
  # Signatures finds the method (Writer#view_answer), and Results gives the
  # delegate the type.
  module ViewAnswers
    # home is the module of the app whose def answers, named from the root,
    # type what every call returns, and bare what a call with no argument does.
    Answer = Data.define(
      :home, #: String?
      :type, #: String?
      :bare #: String?
    )


    # An overload with no parameter and no block it must have.
    BARE = /\A\(\)\s*(?:\?\{.*\}\s*)?->/ #: Regexp

    # What the overloads of a method return, nil where neither every call nor
    # a call with no argument has a type. A type that speaks of the object or
    # of a type variable says nothing on another object.
    # @rbs text: String
    #: (String) -> Answer?
    def self.of(text)
      overloads = split(text)
      types = overloads.map { returned(_1) }
      return Answer.new(home: nil, type: types.first, bare: nil) if types.none?(&:nil?) && types.uniq.one?

      # Ruby's checkers take the first overload that fits.
      first = overloads.index { _1.match?(BARE) } or return
      type = types.fetch(first) or return
      Answer.new(home: nil, type: nil, bare: type) if first.zero?
    end

    # The overloads of a method type: an arm with no arrow is a part of the
    # type that the overload before it returns.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.split(text)
      Results.arms(text).each_with_object([]) do |arm, found| #$ Array[String]
        if arrow(arm) || found.empty? then found << arm
        else found[-1] = "#{found.last} | #{arm}"
        end
      end
    end

    # The modules of those named that the texts hand to nothing but an
    # `include` or a `helper` in the body of a class or module.
    # @rbs names: Array[String]
    # @rbs texts: Array[String] -- every text of the app
    #: (Array[String], Array[String]) -> Set[String]
    def self.held(names, texts)
      lasts = names.group_by { _1.split("::").last.to_s }
      open = texts.each_with_object(Set.new) do |text, found| #$ Set[String]
        # The module that Rails makes for a controller holds every helper.
        return Set.new if !text.valid_encoding? || text.include?("_helpers") && text.match?(/(?<!\w)_helpers\b/)

        here = lasts.keys.select { !found.include?(_1) && text.include?(_1) }
        next if here.empty?

        parsed = Prism.parse(text)
        next found.merge(here) unless parsed.success?

        found.merge(here & named(parsed.value))
      end
      lasts.reject { |last, _| open.include?(last) }.values.flatten.to_set
    end

    MIXES = %i[include helper].freeze #: Array[Symbol]

    # The last names of the constants that a tree reads otherwise than to
    # mix them in, and the words of its strings and symbols.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.named(tree)
      found = [] #: Array[String]
      pending = [[tree, false]] #: Array[[Prism::Node, bool]]
      while (node, body = pending.pop)
        case node
        when Prism::ClassNode
          pending.push([node.superclass, false]) if node.superclass
          pending.push([node.body, true]) if node.body
        when Prism::ModuleNode
          pending.push([node.body, true]) if node.body
        when Prism::StatementsNode
          node.body.each { pending << [_1, body] }
        when Prism::ConstantReadNode
          found << node.name.to_s
        when Prism::ConstantPathNode
          # `Messages::Row` names Row, and Messages is only on the way.
          found << node.name.to_s
          pending << [node.parent, false] if node.parent && !constant?(node.parent)
        when Prism::StringNode, Prism::SymbolNode
          found.concat(node.unescaped.scan(/\w+/).flatten.map(&:to_s))
        when Prism::CallNode
          mixed = body && node.receiver.nil? && MIXES.include?(node.name) && node.block.nil?
          node.compact_child_nodes.each do |child|
            given = mixed && child.is_a?(Prism::ArgumentsNode) ? child.arguments.reject { constant?(_1) } : [child]
            given.each { pending << [_1, false] }
          end
        else
          node.compact_child_nodes.each { pending << [_1, false] }
        end
      end
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # @rbs overload: String
    #: (String) -> String?
    def self.returned(overload)
      at = arrow(overload) or return
      type = overload[(at + 2)..].to_s.strip
      type unless overload.start_with?("[") || type.match?(/(?<![\w:])(?:untyped|self|instance|class|void|top|bot)\b/)
    end

    # Where the arrow of the method itself stands, past its parameters and
    # its block.
    # @rbs overload: String
    #: (String) -> Integer?
    def self.arrow(overload)
      depth = 0
      overload.each_char.with_index do |char, index|
        if "([{".include?(char) then depth += 1
        elsif ")]}".include?(char) then depth -= 1
        elsif char == "-" && depth.zero? && overload[index + 1] == ">" then return index
        end
      end
      nil
    end
  end
end
