# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../trees"

module Sigfactory
  # The sends of a spec that call by a name which `let` writes, as a request
  # spec does for each verb:
  #
  #   shared_examples "a signed request" do
  #     before { send(verb, path) }
  #   end
  #   it_behaves_like("a signed request") { let(:verb) { "get" } }
  #
  # Pure: the texts of the app in, the names that each such send can call by
  # out, by the offset of the read. A name counts only where every place that
  # spells it, in any text, is a `let` of it with one literal in its block or
  # the first argument of such a send, so nothing changes the string before
  # Ruby reads it. Whether some code gives the example another method of the
  # name, or another `let`, is the caller's to ask of the definitions
  # (asked). It knows Prism and nothing of the checker or files.
  class LetNames
    LETS = %i[let let!].freeze #: Array[Symbol]
    # The blocks that RSpec runs on an example. The block of `let` is left
    # out, since its value would be what the send gives.
    ON_EXAMPLE = (ClosedWorld::SPEC_EXAMPLES - %i[its around let let! subject]).freeze #: Array[Symbol]

    # What the texts give: the names by send, and the methods that no code
    # may give another body, the names of the blocks around the sends too.
    Found = Data.define(
      :sent, #: Hash[String, Hash[Integer, Array[String]]]
      :asked #: Array[String]
    )

    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String] -- the texts that no one could parse
    #: (Hash[String, String], ?Array[String]) -> Found
    def self.of(texts, unread = [])
      none = Found.new(sent: {}, asked: [])
      sends = texts.select { |path, text| ClosedWorld.spec?(path) && text.match?(/send\b|\b__send__\b/) }.to_h { |path, text| [path, sends(Trees.of(text).value)] }.reject { _2.empty? }
      return none if sends.empty?

      values = sends.values.flatten(1).map { _1[0].name }.uniq.to_h { |name| [name, values(name, sends, texts, unread)] }.compact
      sent = sends.filter_map do |path, given|
        kept = given.select { |read, _| values.key?(read.name) }
        [path, kept.to_h { |read, _| [read.location.start_offset, values.fetch(read.name)] }] unless kept.empty?
      end.to_h
      return none if sent.empty? || texts.each_value.any? { |text| lets_otherwise?(text) }

      around = sends.values.flatten(1).select { |read, _| values.key?(read.name) }.flat_map(&:last)
      Found.new(sent:, asked: (values.keys + LETS + around).map(&:to_s).uniq)
    end

    # Each read of a bare name that a send on the example calls by, with the
    # names of RSpec's blocks around it. Another block, a def, or a class may
    # run on any object.
    #: (Prism::Node) -> Array[[Prism::CallNode, Array[Symbol]]]
    def self.sends(root)
      found = [] #: Array[[Prism::CallNode, Array[Symbol]]]
      pending = [[root, [], false]] #: Array[[Prism::Node, Array[Symbol], bool]]
      while (node, around, example = pending.pop)
        case node
        when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::LambdaNode, Prism::BlockNode then next
        when Prism::CallNode
          first = node.arguments&.arguments&.first
          found << [first, around] if example && ClosedWorld::SENDS.include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && first.is_a?(Prism::CallNode) && first.variable_call?
          block = node.block
          if block.is_a?(Prism::BlockNode) && !example && opens?(node, !around.empty?)
            pending << [block.body, around + [node.name], ON_EXAMPLE.include?(node.name)] if block.body
            pending.concat([node.receiver, node.arguments].compact.map { [_1, around, example] })
            next
          end
        end
        pending.concat(node.compact_child_nodes.map { [_1, around, example] })
      end
      found
    end
    private_class_method :sends

    # Whether the call's block is one of RSpec's groups, or inside one an example
    # or a hook of it.
    #: (Prism::CallNode, bool) -> bool
    def self.opens?(node, inside)
      receiver = node.receiver
      return ClosedWorld::SPEC_GROUPS.include?(node.name) || (inside && ON_EXAMPLE.include?(node.name)) if receiver.nil?

      receiver.slice.delete_prefix("::") == "RSpec" && ClosedWorld::SPEC_GROUPS.include?(node.name)
    end
    private_class_method :opens?

    # What the name's `let`s give, nil where a place that spells it is
    # anything else.
    # @rbs name: Symbol
    # @rbs sends: Hash[String, Array[[Prism::CallNode, Array[Symbol]]]]
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    #: (Symbol, Hash[String, Array[[Prism::CallNode, Array[Symbol]]]], Hash[String, String], Array[String]) -> Array[String]?
    def self.values(name, sends, texts, unread)
      word = name.to_s
      return if word.match?(/[^a-z0-9_]/) || unread.any? { _1.b.match?(/(?<![A-Za-z0-9_])#{word}(?![A-Za-z0-9_])/n) }

      given = [] #: Array[String]
      texts.each do |path, text|
        next unless text.include?(word)

        # By place, since a short text is parsed anew each time.
        known = Set.new #: Set[Integer]
        sends.fetch(path, []).each { |read, _| known << read.location.start_offset }
        Trees.nodes(Trees.of(text).value).each do |node|
          if node.is_a?(Prism::CallNode) && (value = let(node, name))
            given << value
            known << (node.arguments&.arguments || []).fetch(0).location.start_offset
          end
          return nil if !known.include?(node.location.start_offset) && spells?(node, name)
        end
      end
      given.uniq unless given.empty?
    end
    private_class_method :values

    # The literal that a `let` of the name gives, nil for any other call.
    #: (Prism::CallNode, Symbol) -> String?
    def self.let(node, name)
      return unless LETS.include?(node.name) && node.receiver.nil?

      given = node.arguments&.arguments || []
      first = given.first
      return unless given.size == 1 && first.is_a?(Prism::SymbolNode) && first.unescaped == name.to_s

      block = node.block
      body = block.body if block.is_a?(Prism::BlockNode) && block.parameters.nil?
      value = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.size == 1
      value.unescaped if (value.is_a?(Prism::StringNode) || value.is_a?(Prism::SymbolNode)) && value.unescaped.match?(/\A[a-z_][A-Za-z0-9_]*[?!=]?\z/)
    end
    private_class_method :let

    # Whether the node may name the method: a call of it on any receiver, a
    # def, or a symbol or a string that holds the word, as code in a string
    # does. A local, a parameter, and a key read without its symbol are none.
    #: (Prism::Node, Symbol) -> bool
    def self.spells?(node, name)
      case node
      when Prism::CallNode, Prism::DefNode then node.name == name || node.name == :"#{name}="
      when Prism::CallTargetNode then node.name == :"#{name}="
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.read_name == name
      when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode then node.unescaped.b.match?(/(?<![A-Za-z0-9_])#{name}(?![A-Za-z0-9_])/n)
      else false
      end
    end
    private_class_method :spells?

    # Whether the text names a method with a `let` whose name it computes, runs
    # `let` by its name, or answers any name on an object that no class
    # shows, as a module that the examples hold may.
    #: (String) -> bool
    def self.lets_otherwise?(text)
      return false unless text.match?(/\blet\b|method_missing|ExampleGroup/)

      pending = [[Trees.of(text).value, false]] #: Array[[Prism::Node, bool]]
      while (node, plain = pending.pop)
        case node
        when Prism::ClassNode
          plain = !node.superclass&.slice.to_s.match?(/ExampleGroup|Test|Spec/)
        when Prism::ModuleNode, Prism::BlockNode, Prism::SingletonClassNode then plain = false
        when Prism::DefNode then return true if node.name == :method_missing && !plain
        when Prism::CallNode
          first = node.arguments&.arguments&.first
          return true if LETS.include?(node.name) && !first.is_a?(Prism::SymbolNode)
        when Prism::SymbolNode, Prism::StringNode
          return true if %w[let let! method_missing].include?(node.unescaped)
        end
        pending.concat(node.compact_child_nodes.map { [_1, plain] })
      end
      false
    end
    private_class_method :lets_otherwise?
  end
end
