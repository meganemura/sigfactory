# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../facts"
require_relative "../trees"

module Sigfactory
  # The callbacks of the app's controllers that the booted app may not say
  # right. The facts hold the chain of one boot, in the test environment and
  # before any request:
  #
  #   before_action :load
  #   prepend_before_action(:copy) if Rails.env.production?
  #
  # In production `copy` runs first, and in the facts it is no callback. The
  # same holds for a callback that code adds once the app is up.
  #
  # So a line that adds or takes away a callback is sure only where every boot
  # runs it: in the body of a class or a module, or in what that body runs
  # there and then, with no condition around it and no way out before it. Of
  # every other line the names are given here, and `apply` tells the facts of
  # them: such a callback is one that may not run, and it may run ahead of all
  # others. It is pure: the texts in, the names out. It knows Prism and
  # nothing of files or the booted app.
  module UnsureCallbacks
    # The macros that add or take away a callback that runs before an action
    # or around one.
    MACROS = %i[before_action prepend_before_action append_before_action skip_before_action around_action prepend_around_action append_around_action
                skip_around_action set_callback skip_callback].to_set.freeze #: Set[Symbol]
    # What brings the callbacks of a module along.
    MIXES = %i[include prepend extend].to_set.freeze #: Set[Symbol]
    # The calls whose block runs there and then in every boot, or on each
    # class that takes the module.
    THERE = %i[included prepended class_methods concerning with_options each to_prepare on_load after_initialize configure class_eval class_exec instance_eval
               instance_exec tap then].to_set.freeze #: Set[Symbol]
    # The hooks that Ruby runs with the class that takes a module or inherits.
    HOOKS = %i[included prepended extended inherited].to_set.freeze #: Set[Symbol]
    # The options that name actions and not methods.
    OPTIONS = %w[only except raise].freeze #: Array[String]
    # The names of a chain and of its kinds, which `set_callback` takes first.
    CHAIN = %w[process_action before after around].freeze #: Array[String]
    # The files of tests: no app runs them.
    TESTS = %r{\A(?:test|spec|features)/} #: Regexp

    # What a text says of the callbacks that no boot settles.
    Found = Data.define(
      :names, #: Set[String]
      :any, #: String? -- the first place whose names the text does not give
      :modules #: Set[String] -- the modules mixed in there, by their last names
    )

    # The facts with the callbacks told as the ones they may be.
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    #: (Facts, Hash[String, String]) -> Facts
    def self.apply(facts, texts)
      return facts if facts.controllers.empty?

      found = read(texts)
      return facts if found.names.empty? && found.any.nil?

      facts.with(controllers: facts.controllers.map do |one|
        loose = found.any ? one.defined.keys.to_set | found.names : found.names
        one.with(callbacks: one.callbacks.map { found.any || loose.include?(_1.method.to_s) ? _1.with(conditional: true) : _1 },
                 arounds: one.arounds + loose.sort.map { Facts::ActionCallback.new(method: _1, only: nil, except: [], conditional: true, conditions: nil) })
      end)
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Found
    def self.read(texts)
      found = Found.new(names: Set.new, any: nil, modules: Set.new)
      brought = {} #: Hash[String, Set[String]]
      macros = {} #: Hash[Symbol, Set[String]]
      open = Set.new #: Set[Symbol]
      words = /_action\b|_callback\b|\b(?:include|prepend|extend)\b/
      # A macro of the app's own, as `allow_everyone`, may be called where no
      # boot is sure to come, or by another such macro, so the texts that name
      # one are read again until no new one is found.
      loop do
        known = macros.transform_values(&:dup)
        opened = open.dup
        texts.sort.each do |path, text|
          next if path.match?(TESTS) || !text.scrub.match?(words)

          walk = Walk.new(path, brought, macros, known, open)
          walk.visit(Trees.of(text).value, true, nil)
          found = found.with(names: found.names | walk.names, any: found.any || walk.any, modules: found.modules | walk.modules)
        end
        break if macros == known && open == opened

        words = /\b(?:#{macros.keys.map { Regexp.escape(_1.name) }.join("|")})(?![\w?!])/
      end
      found.with(names: found.modules.reduce(found.names) { |all, name| all | brought.fetch(name, Set.new) })
    end

    # One text, read from the top.
    class Walk
      attr_reader :names #: Set[String]
      attr_reader :any #: String?
      attr_reader :modules #: Set[String]

      # @rbs @path: String
      # @rbs @brought: Hash[String, Set[String]]
      # @rbs @macros: Hash[Symbol, Set[String]]
      # @rbs @known: Hash[Symbol, Set[String]]
      # @rbs @open: Set[Symbol]
      # @rbs @given: Set[Symbol]
      # @rbs @of_class: bool
      # @rbs @macro: Symbol?
      # @rbs @taken: Set[Symbol]

      # @rbs path: String
      # @rbs brought: Hash[String, Set[String]] -- the names of the callbacks that each module of the texts holds, by its last name
      # @rbs macros: Hash[Symbol, Set[String]] -- those of each class method of the texts, filled here
      # @rbs known: Hash[Symbol, Set[String]] -- the ones found before
      # @rbs open: Set[Symbol] -- the ones that make up a name, filled here
      #: (String, Hash[String, Set[String]], Hash[Symbol, Set[String]], Hash[Symbol, Set[String]], Set[Symbol]) -> void
      def initialize(path, brought, macros, known, open)
        @path = path
        @brought = brought
        @macros = macros
        @known = known
        @open = open
        @of_class = false
        @macro = nil
        @taken = Set.new
        @names = Set.new
        @modules = Set.new
        @any = nil
        @given = Set.new
      end

      # @rbs node: Prism::Node
      # @rbs sure: bool -- whether every boot runs the node
      # @rbs within: String? -- the last name of the module around it
      #: (Prism::Node, bool, String?) -> void
      def visit(node, sure, within)
        case node
        when Prism::ModuleNode then within = node.constant_path.slice.split("::").last
        when Prism::ClassNode then within = nil
        when Prism::SingletonClassNode
          kept = @of_class
          @of_class = true
          node.compact_child_nodes.each { visit(_1, sure, within) }
          @of_class = kept
          return
        when Prism::DefNode then return define(node, sure, within)
        when Prism::StatementsNode then return in_turn(node, sure, within)
        when Prism::CallNode
          calls(node, sure, within)
          return parts(node, sure, within)
        when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode, Prism::AndNode, Prism::OrNode,
             Prism::RescueModifierNode, Prism::LambdaNode
          sure = false
        when Prism::BeginNode then sure &&= node.rescue_clause.nil?
        end
        node.compact_child_nodes.each { visit(_1, sure, within) }
      end

      private

      # Only a class answers `before_action`, so a method that calls it on
      # itself is a macro, as a concern's `allow_everyone` is: it runs where a
      # class body calls it, and those calls are read by its name. A hook runs
      # on the class it is given.
      # @rbs node: Prism::DefNode
      # @rbs sure: bool
      # @rbs within: String?
      #: (Prism::DefNode, bool, String?) -> void
      def define(node, sure, within)
        body = node.body or return
        kept = @given
        around = @macro
        first = node.parameters&.requireds&.first
        hook = !node.receiver.nil? && HOOKS.include?(node.name) && first.is_a?(Prism::RequiredParameterNode)
        @given = hook && first.is_a?(Prism::RequiredParameterNode) ? Set[first.name] : Set.new
        taken = @taken
        @macro = hook ? nil : node.name
        @taken = parameters(node)
        visit(body, true, within)
        @given = kept
        @macro = around
        @taken = taken
      end

      # The parameters that hold what the caller gave: none that the body
      # writes, and none with a default.
      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> Set[Symbol]
      def parameters(node)
        list = node.parameters or return Set.new
        names = Set.new #: Set[Symbol]
        list.requireds.each { names << _1.name if _1.is_a?(Prism::RequiredParameterNode) }
        rest = list.rest
        name = rest.name if rest.is_a?(Prism::RestParameterNode)
        names << name if name
        pending = [node.body].compact #: Array[Prism::Node]
        while (one = pending.pop)
          case one
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
            names.delete(one.name)
          end
          pending.concat(one.compact_child_nodes)
        end
        names
      end

      # The statements of a body: what follows a way out may not run.
      # @rbs node: Prism::StatementsNode
      # @rbs sure: bool
      # @rbs within: String?
      #: (Prism::StatementsNode, bool, String?) -> void
      def in_turn(node, sure, within)
        node.body.each do |each|
          visit(each, sure, within)
          sure = false if leaves?(each)
        end
      end

      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def leaves?(node)
        return true if node.is_a?(Prism::NextNode) || node.is_a?(Prism::BreakNode) || node.is_a?(Prism::ReturnNode)
        return false if node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)

        node.compact_child_nodes.any? { leaves?(_1) }
      end

      # @rbs node: Prism::CallNode
      # @rbs sure: bool
      # @rbs within: String?
      #: (Prism::CallNode, bool, String?) -> void
      def parts(node, sure, within)
        [node.receiver, node.arguments].compact.each { visit(_1, sure, within) }
        block = node.block or return
        kept = @of_class
        @of_class = true if node.name == :class_methods
        visit(block, sure && (THERE.include?(node.name) || block.is_a?(Prism::BlockArgumentNode)), within)
        @of_class = kept
      end

      # @rbs node: Prism::CallNode
      # @rbs sure: bool
      # @rbs within: String?
      #: (Prism::CallNode, bool, String?) -> void
      def calls(node, sure, within)
        if MACROS.include?(node.name)
          names, open = named(node)
          (@brought[within] ||= Set.new).merge(names) if within
          macro = @macro
          if macro && here?(node.receiver)
            (@macros[macro] ||= Set.new).merge(names)
            @open << macro if open && !handed?(node)
          end
          return if sure && here?(node.receiver)

          @names.merge(names)
          @any ||= "#{@path}:#{node.location.start_line}" if open
        elsif @known.key?(node.name)
          runs(node, node.name, sure && here?(node.receiver), node.arguments&.arguments || [])
        elsif MIXES.include?(node.name) &&
              !(sure && here?(node.receiver))
          (node.arguments&.arguments || []).each do |argument|
            @modules << argument.slice.split("::").last.to_s if argument.is_a?(Prism::ConstantReadNode) || argument.is_a?(Prism::ConstantPathNode)
          end
        elsif (index = (node.arguments&.arguments || []).index { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && macro?(_1.unescaped.scrub.to_sym) })
          # `OrdersController.send(:before_action, :copy)`.
          told = (node.arguments&.arguments || []).drop(index + 1)
          name = node.arguments&.arguments&.[](index)
          name = name.unescaped.scrub.to_sym if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)
          return runs(node, name, false, told) if name.is_a?(Symbol) && @known.key?(name)

          names, open = given(node, told)
          @names.merge(names)
          @any ||= "#{@path}:#{node.location.start_line}" if open || names.empty?
        end
      end

      # @rbs name: Symbol
      #: (Symbol) -> bool
      def macro?(name) = MACROS.include?(name) || @known.key?(name)

      # A call of a macro of the app's own. In a macro it runs where that one
      # is called.
      # @rbs node: Prism::CallNode
      # @rbs name: Symbol
      # @rbs sure: bool
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Symbol, bool, Array[Prism::Node]) -> void
      def runs(node, name, sure, arguments)
        _, open = given(node, arguments)
        names = @known.fetch(name) | called(node)
        macro = @macro
        if macro && here?(node.receiver)
          (@macros[macro] ||= Set.new).merge(names)
          @open << macro if @open.include?(name) || (open && !handed?(node))
        end
        return if sure

        @names.merge(names)
        @any ||= "#{@path}:#{node.location.start_line}" if open || @open.include?(name)
      end

      # Whether every argument that spells no name is a parameter handed on,
      # so the call of the method around it spells the name.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def handed?(node)
        block = node.block
        return false if block.is_a?(Prism::BlockArgumentNode) && !(block.expression.nil? || block.expression.is_a?(Prism::SymbolNode))

        (node.arguments&.arguments || []).all? do |argument|
          argument = argument.expression if argument.is_a?(Prism::SplatNode)
          case argument
          when Prism::LocalVariableReadNode then @taken.include?(argument.name)
          when nil, Prism::SymbolNode, Prism::StringNode, Prism::KeywordHashNode, Prism::HashNode, Prism::LambdaNode, Prism::ForwardingArgumentsNode
            true
          else false
          end
        end
      end

      # Whether the call is on the class whose body is being read, on one
      # that a hook is given, or in a file that the boot runs.
      # @rbs receiver: Prism::Node?
      #: (Prism::Node?) -> bool
      def here?(receiver)
        receiver.nil? || receiver.is_a?(Prism::SelfNode) || (receiver.is_a?(Prism::LocalVariableReadNode) && @given.include?(receiver.name)) || @path.start_with?("config/")
      end

      # The methods that a macro names, and whether the text leaves some out.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> [Set[String], bool]
      def named(node) = given(node, node.arguments&.arguments || [])

      # @rbs node: Prism::CallNode
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Array[Prism::Node]) -> [Set[String], bool]
      def given(node, arguments)
        names = Set.new #: Set[String]
        open = false
        arguments.each do |argument|
          case argument
          when Prism::SymbolNode, Prism::StringNode then names << argument.unescaped.scrub unless CHAIN.include?(argument.unescaped.scrub)
          when Prism::KeywordHashNode, Prism::HashNode
            argument.elements.each do |pair|
              key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
              next if key.is_a?(Prism::SymbolNode) && OPTIONS.include?(key.unescaped)

              names.merge(called(pair.is_a?(Prism::AssocNode) ? pair.value : pair))
            end
          when Prism::LambdaNode then names.merge(called(argument))
          else open = true
          end
        end
        block = node.block
        names.merge(called(block)) if block
        open = true if block.is_a?(Prism::BlockArgumentNode) && !block.expression.is_a?(Prism::SymbolNode)
        [names, open]
      end

      # The names that a node calls or spells.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Set[String]
      def called(node)
        found = Set.new #: Set[String]
        pending = [node] #: Array[Prism::Node]
        while (one = pending.pop)
          found << one.name.to_s if one.is_a?(Prism::CallNode)
          found << one.unescaped.scrub if one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::StringNode)
          pending.concat(one.compact_child_nodes)
        end
        found
      end
    end
    private_constant :Walk
  end
end
