# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../ends/memo_ends"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # The methods that keep a value under a condition:
  #
  #     def current_customer
  #       @current_customer ||= Customer.find_by(id: session[:id]) if session[:id]
  #     end
  #
  # The type holds a nil, which is true: the condition may not hold. Behind a
  # login it does, but what shows that is a callback, a key that no code has
  # taken away since, and every way Rails may run the method that asks. So a
  # call that is refused for that nil alone is not reported
  # (CLI#beyond_conditions), wherever the value went (ConditionalNils), and
  # `sigfactory assumed` lists it. A misspelled call stays refused.
  # docs/open-questions/nil-of-a-memo-under-a-condition.md has what is unsure.
  #
  # It is pure: the texts and the decided types in, the methods out. One whose
  # type or variable a person wrote is not among them: the decisions hold
  # none. It knows Prism and nothing of Steep or files.
  module ConditionalReaders
    # What a `return` inside returns from is another def, or a lambda.
    MAKES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # Each such method as the checker names it, with its class and its name.
    # @rbs texts: Array[String]
    # @rbs decisions: Results::Decisions
    #: (Array[String], Results::Decisions) -> Hash[String, [String, String]]
    def self.of(texts, decisions)
      typed = decisions.methods.filter_map { [_1.owner, _1.name] if _1.type && !_1.singleton }.to_set
      variables = decisions.variables.filter_map { [_1.owner, _1.name] if _1.type }.to_set
      memos(texts).filter_map do |(owner, name), (kept, conditional)|
        ["#{owner}##{name}", [owner, name]] if conditional && typed.include?([owner, name]) && kept.all? { variables.include?([owner, _1]) }
      end.to_h
    end

    # Each method of an object whose body ends with memos, by its class and
    # its name, with their variables and whether one stands under a condition.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Hash[[String, String], [Array[String], bool]]
    def self.memos(texts)
      found = {} #: Hash[[String, String], [Array[String], bool]]
      texts.each do |text|
        waiting = [[Trees.of(text).value, "::"]] #: Array[[Prism::Node, String]]
        while (node, owner = waiting.pop)
          case node
          # Its defs are another object's.
          when Prism::SingletonClassNode then next
          when Prism::CallNode then next if node.block && %i[new class_eval class_exec instance_eval instance_exec].include?(node.name)
          when Prism::ClassNode, Prism::ModuleNode then owner = "#{owner}::".sub(/\A:+/, "::") + node.constant_path.slice.delete_prefix("::")
          when Prism::DefNode then (kept = names(node)) && found[[owner, node.name.to_s]] = kept
          end
          node.compact_child_nodes.each { waiting << [_1, owner] }
        end
      end
      found
    end

    # The variables that a def of an object ends with, and whether a condition
    # or a `return` stands in front of the `||=`.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> [Array[String], bool]?
    def self.names(node)
      ends = MemoEnds.ends_of(node.body) if node.receiver.nil?
      return if ends.nil?

      nodes = [node] #: Array[Prism::Node]
      nodes.each { |one| nodes.concat(one.compact_child_nodes) unless one != node && MAKES.any? { _1 === one } }
      [ends.compact.map { _1.name.to_s }.uniq, ends.size > 1 || nodes.any?(Prism::ReturnNode)]
    end
    private_class_method :names
  end
end
