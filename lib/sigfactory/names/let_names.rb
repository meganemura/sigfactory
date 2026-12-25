# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../redefined"
require_relative "app_paths"
require_relative "elsewhere"
require_relative "given_names"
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
      return none if stubbed?(texts, values.keys, sends)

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

    # Whether a text may stub one of the names on an example under a name that
    # it does not spell there: `allow(self).to receive(name)`. One on a
    # constant's class changes the objects of that class alone, and an
    # example's has no name. Where a def is handed the name, its callers say it.
    # @rbs texts: Hash[String, String]
    # @rbs names: Array[Symbol]
    # @rbs sends: Hash[String, Array[[Prism::CallNode, Array[Symbol]]]]
    #: (Hash[String, String], Array[Symbol], Hash[String, Array[[Prism::CallNode, Array[Symbol]]]]) -> bool
    def self.stubbed?(texts, names, sends)
      held = nil #: Set[String]?
      texts.each_value.any? do |text|
        next false unless text.match?(STUBBED)

        root = Trees.of(text).value
        unsaid(root, -> { held ||= constants(texts) }).any? do |given|
          said = given.is_a?(Prism::LocalVariableReadNode) ? handed(root, given, texts, sends.transform_values { |list| list.map(&:first).select { names.include?(_1.name) } }) : nil
          said.nil? || said.intersect?(names)
        end
      end
    end
    private_class_method :stubbed?

    # The names of the constants that a text gives a value, which may be an
    # example: `Me = self`, `stub_const("Me", self)`. A name that such a call
    # does not spell may be any, as "" says.
    #: (Hash[String, String]) -> Set[String]
    def self.constants(texts)
      texts.each_value.flat_map { Trees.nodes(Trees.of(_1).value) }.each_with_object(Set.new) do |node, found| #$ Set[String]
        case node
        when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantPathTargetNode then found << node.name.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then found << node.target.name.to_s
        when Prism::CallNode
          next unless %i[stub_const const_set].include?(node.name)

          first = node.arguments&.arguments&.first
          # "#{described_class}::LIMIT" still says the name.
          said = first.is_a?(Prism::InterpolatedStringNode) ? first.parts.last : first
          word = said.is_a?(Prism::SymbolNode) || said.is_a?(Prism::StringNode) ? said.unescaped : ""
          found << (first.is_a?(Prism::InterpolatedStringNode) && !word.include?("::") ? "" : word.split("::").last.to_s)
        when Prism::SymbolNode, Prism::StringNode then found << "" if %w[stub_const const_set].include?(node.unescaped)
        end
      end
    end
    private_class_method :constants

    # What the stubs of a tree take for a name and do not spell. One on the
    # class of a constant is left out, where no text gives the constant a value
    # and it is none of RSpec's, whose groups are examples' classes.
    #: (Prism::Node, ^() -> Set[String]) -> Array[Prism::Node]
    def self.unsaid(root, held)
      elsewhere = Set.new #: Set[Integer]
      nodes = Trees.nodes(root)
      nodes.each do |node|
        next unless node.is_a?(Prism::CallNode) && AppPaths::SAYS.include?(node.name) && (on = node.receiver).is_a?(Prism::CallNode) && on.receiver.nil? && AppPaths::FOR.include?(on.name)

        target = on.arguments&.arguments || []
        constant = target.first
        next unless target.size == 1 && (constant.is_a?(Prism::ConstantReadNode) || constant.is_a?(Prism::ConstantPathNode))
        next if constant.slice.match?(/\A(?:::)?RSpec\b/) || held.().intersect?(["", constant.name.to_s])

        stub = node.arguments&.arguments&.first
        stub = (_ = stub.receiver) while stub.is_a?(Prism::CallNode) && stub.receiver
        elsewhere << stub.location.start_offset if stub
      end
      nodes.flat_map do |node|
        next [] unless node.is_a?(Prism::CallNode) && AppPaths::STUBS.include?(node.name) && !elsewhere.include?(node.location.start_offset)

        (node.arguments&.arguments || []).reject { spelled?(_1) }
      end
    end
    private_class_method :unsaid

    # The names that the callers of the def around a read write for it, each as
    # a symbol in its place; nil where one writes something else, or where a
    # text may call the def by its name.
    # settled holds the names that the sends take.
    #: (Prism::Node, Prism::LocalVariableReadNode, Hash[String, String], Hash[String, Array[Prism::CallNode]]) -> Array[Symbol]?
    def self.handed(root, read, texts, settled)
      at = read.location.start_offset
      method = Trees.nodes(root).filter_map { _1 if _1.is_a?(Prism::DefNode) && _1.location.start_offset < at && at < _1.location.end_offset }.max_by { _1.location.start_offset } or return
      place = method.parameters&.requireds&.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == read.name }
      return if place.nil? || GivenNames.bindings(method, read.name) != 1 || GivenNames.rebinds?(method, blocks: true)
      # A block has a Binding, which could write the local before the read.
      return if Trees.nodes(method).any? { |node| AGAIN.any? { node.is_a?(_1) } || ((node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && node.location.start_offset < at) }

      least, = Redefined.arity(method)
      word = method.name.to_s
      found = [] #: Array[Symbol]
      texts.each do |path, text|
        known = settled.fetch(path, []).map { _1.location.start_offset }
        Trees.nodes(Trees.of(text).value).each do |node|
          case node
          when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode then return if node.unescaped.b.include?(word)
          when Prism::CallNode
            given = node.arguments&.arguments || []
            if node.name == method.name
              name = given[place]
              return unless name.is_a?(Prism::SymbolNode) && given.take(place).none? { _1.is_a?(Prism::SplatNode) }

              found << name.unescaped.to_sym
            elsif ClosedWorld::SENDS.include?(node.name) && given.any? && !spelled?(given.fetch(0)) && !known.include?(given.fetch(0).location.start_offset)
              passed = Elsewhere.passes(node)
              return if passed.nil? || passed >= least
            end
          end
        end
      end
      found
    end
    private_class_method :handed

    # What may run an earlier line of a def once more.
    AGAIN = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::RetryNode, Prism::RedoNode].freeze #: Array[Class]

    STUBBED = /\b(?:#{AppPaths::STUBS.map(&:to_s).join("|")})\b/ #: Regexp

    # Whether the text spells each name that a stub takes: its first argument,
    # or the keys of a hash. What a stub says of it, as `with(row)` does, is
    # no argument of its own.
    #: (Prism::Node) -> bool
    def self.spelled?(given)
      case given
      when Prism::SymbolNode, Prism::StringNode then true
      when Prism::KeywordHashNode, Prism::HashNode then given.elements.all? { _1.is_a?(Prism::AssocNode) && spelled?(_1.key) }
      else false
      end
    end
    private_class_method :spelled?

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
