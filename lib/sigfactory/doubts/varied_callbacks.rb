# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # The places that give a controller other callbacks in another process than
  # the one that booted.
  #
  #   skip_before_action :require_login if ENV["OPEN"]
  #
  # The booted app says which callbacks run, so a type that stands on one
  # holds in the next process only where every process gives the class the
  # same ones. This lists the forms whose text settles that: a macro under no
  # condition, with symbols, strings, lists of them, lambdas, or a constant
  # that the texts write with these and never change after (`OPEN << :show`).
  # Any other form counts, as do a module or a superclass that an expression
  # chooses (`include(ENV["OPEN"] ? OpenGate : ShutGate)`), and a class
  # method of the controller that changes its callbacks and that no text
  # calls, since what calls it is not in sight.
  #
  # It is pure: the texts and the names of the macros in, the places out,
  # each with the class or module it is on. It knows Prism and nothing of
  # files, Rails, or what the booted app holds.
  class VariedCallbacks
    # The macros of Rails that add or take away what runs around an action.
    ACTIONS = %w[before after around].flat_map { |time| ["", "prepend_", "append_", "skip_"].map { :"#{_1}#{time}_action" } }.to_set.freeze #: Set[Symbol]
    CHAINS = %i[set_callback skip_callback].to_set.freeze #: Set[Symbol]
    # A module may bring callbacks of its own, and `with_options` hands its
    # options on.
    BRINGS = %i[include prepend extend].to_set.freeze #: Set[Symbol]
    # The nodes of which a process may run one part and not another.
    BRANCHES = [Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode,
                Prism::AndNode, Prism::OrNode, Prism::RescueNode, Prism::RescueModifierNode].freeze #: Array[singleton(Prism::Node)]
    EXITS = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]
    # The calls on a list or a hash that change nothing and give no part of
    # it away.
    ASKS = %i[include? member? key? has_key? size length count empty? any? none? join inspect freeze frozen? to_set hash ==].to_set.freeze #: Set[Symbol]
    # The calls that take a constant by its name.
    NAMES = %i[const_get const_set remove_const class_eval module_eval instance_eval eval].to_set.freeze #: Set[Symbol]
    # The one value that a call gives and that every process has alike.
    ROUTES = /\A(?:::)?Rails\.application\.routes\.(?:url_helpers|mounted_helpers)\z/ #: Regexp
    # The settings of one environment, which the others never read.
    ENVIRONMENTS = %r{\Aconfig/environments/} #: Regexp

    # `owner` is nil where the text does not name the class.
    Place = Data.define(
      :owner, #: String?
      :path, #: String
      :line #: Integer
    )

    # What stands around a node.
    Around = Data.define(
      :owner, #: String?
      :branch, #: bool -- whether a process may leave the node out
      :given, #: Set[Symbol] -- the parameters of the macro around it, which every call of it settles
      :single, #: bool -- whether a def there is a method of the class that is open
      :instance #: bool -- whether an instance method is around it
    )

    # @rbs @trees: Hash[String, Prism::Node]
    # @rbs @macros: Set[Symbol]
    # @rbs @constants: Hash[Symbol, Array[Prism::Node?]]
    # @rbs @changed: Set[Symbol] -- the constants whose value some text may change
    # @rbs @called: Set[Symbol]
    # @rbs @places: Array[Place]

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs macros: Set[String] -- the methods of the texts that call a macro of a callback
    #: (Hash[String, Prism::Node], Set[String]) -> Array[Place]
    def self.places(trees, macros) = new(trees, macros).places

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs macros: Set[String]
    #: (Hash[String, Prism::Node], Set[String]) -> void
    def initialize(trees, macros)
      @trees = trees
      @macros = macros.to_set(&:to_sym)
      @constants = {}
      @changed = Set.new
      @called = Set.new
      @places = []
      trees.each_value do |root|
        gather(root)
        @changed.merge(leaked(root, Prism::ConstantReadNode, Prism::ConstantPathNode))
      end
    end

    #: () -> Array[Place]
    def places
      @trees.each do |path, node|
        visit(node, path, Around.new(owner: nil, branch: path.match?(ENVIRONMENTS) || exits?(node), given: Set.new, single: false, instance: false))
      end
      @places
    end

    private

    # Reads the calls and the writes of constants.
    #: (Prism::Node) -> void
    def gather(node)
      case node
      when Prism::CallNode
        @called << node.name
        first = node.arguments&.arguments&.first
        if NAMES.include?(node.name) && first
          name = first.unescaped if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          name ? @changed.merge(name.split(/\W+/).map(&:to_sym)) : @changed << :*
        end
      when Prism::ConstantWriteNode then (@constants[node.name] ||= []) << node.value
      when Prism::ConstantPathWriteNode then (name = node.target.name) && (@constants[name] ||= []) << node.value
      when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode then (@constants[node.name] ||= []) << nil
      when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        (name = node.target.name) && (@constants[name] ||= []) << nil
      when Prism::ConstantPathTargetNode then (name = node.name) && (@constants[name] ||= []) << nil
      end
      node.compact_child_nodes.each { gather(_1) }
    end

    #: (Prism::Node, String, Around) -> void
    def visit(node, path, around)
      inner = around
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        owner = written.start_with?("::") ? written : "#{around.owner}::#{written}"
        inner = around.with(owner:, single: false, instance: false)
        parent = node.superclass if node.is_a?(Prism::ClassNode)
        @places << Place.new(owner:, path:, line: node.location.start_line) if parent && !mixable?(parent, Set.new)
      when Prism::SingletonClassNode then inner = around.with(single: true)
      when Prism::DefNode
        own = !node.receiver.nil? || around.single
        waits(node, path, around) if own
        inner = around.with(branch: around.branch || exits?(node), given: macro?(node.name) ? given(node) : Set.new, instance: !own && !macro?(node.name))
      when Prism::BlockNode, Prism::LambdaNode then inner = around.with(branch: around.branch || exits?(node))
      when Prism::CallNode then call(node, path, around)
      when Prism::ConstantWriteNode
        made = node.value
        parent = made.arguments&.arguments&.first if made.is_a?(Prism::CallNode) && made.name == :new && made.receiver&.slice&.delete_prefix("::") == "Class"
        @places << Place.new(owner: "#{around.owner}::#{node.name}", path:, line: node.location.start_line) if parent && !mixable?(parent, Set.new)
      else inner = around.with(branch: true) if BRANCHES.any? { node.is_a?(_1) }
      end
      node.compact_child_nodes.each { visit(_1, path, inner) }
    end

    # Keeps the place of a macro that a process may run otherwise. One in an
    # instance method runs while an action does, which WrittenFirst reads.
    #: (Prism::CallNode, String, Around) -> void
    def call(node, path, around)
      return if around.instance

      values = [] #: Array[Prism::Node]
      node.arguments&.arguments&.each { values << _1 }
      name = node.name
      if %i[send __send__ public_send].include?(name) && ((first = values.first).is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
        name = first.unescaped.to_sym
        values = values.drop(1)
      end
      changes = ACTIONS.include?(name) || CHAINS.include?(name) || macro?(name) || name == :with_options
      return unless changes || BRINGS.include?(name)

      (block = node.block) && values << block
      return if !around.branch && values.all? { changes ? settled?(_1, around.given) : mixable?(_1, around.given) }

      receiver = node.receiver
      owners = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? [around.owner] : named(receiver, around.owner)
      # What a module is mixed into by another name is no controller that the
      # text shows, and a library does it all the time.
      # The controllers that hold the module around it may be meant, as in
      # `def self.included(base) = base.include(Gate)`.
      owners ||= changes ? [nil] : [around.owner].compact #: Array[String?]
      owners.each { @places << Place.new(owner: _1, path:, line: node.location.start_line) }
    end

    # A class method of a class that changes the callbacks and that no text
    # calls. One that a module gives its classes is for them to call, and a
    # class that does not call it goes without.
    #: (Prism::DefNode, String, Around) -> void
    def waits(node, path, around)
      return if !macro?(node.name) || @called.include?(node.name)

      @places << Place.new(owner: around.owner, path:, line: node.location.start_line)
    end

    #: (Symbol) -> bool
    def macro?(name) = @macros.include?(name)

    # What a constant may name from inside the owner, nil for another node.
    #: (Prism::Node, String?) -> Array[String]?
    def named(node, owner)
      return unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
      return [node.slice] if node.slice.start_with?("::")

      parts = owner.to_s.split("::").reject(&:empty?)
      (0..parts.size).map { |size| "::#{[*parts.first(size), node.slice].join("::")}" }
    end

    # The parameters that the def never writes.
    #: (Prism::DefNode) -> Set[Symbol]
    def given(node)
      names = Set.new #: Set[Symbol]
      written = Set.new #: Set[Symbol]
      queue = [node.parameters, node.body].compact #: Array[Prism::Node]
      while (one = queue.shift)
        case one
        when Prism::RequiredParameterNode, Prism::RequiredKeywordParameterNode then names << one.name
        when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode then names << one.name if settled?(one.value, Set.new)
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode then (name = one.name) && names << name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
          written << one.name
        end
        queue.concat(one.compact_child_nodes)
      end
      names - written - leaked(node, Prism::LocalVariableReadNode)
    end

    # The names, of constants or of locals, that some read hands to code that
    # may change the value: any but the arguments of a macro, the parts of
    # a list or a hash in them, and a call of ASKS.
    #: (Prism::Node, *singleton(Prism::Node)) -> Set[Symbol]
    def leaked(root, *kinds)
      found = Set.new #: Set[Symbol]
      pending = [[root, false]] #: Array[[Prism::Node, bool]]
      pending.each do |node, safe|
        if kinds.any? { node.is_a?(_1) } && (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) || node.is_a?(Prism::LocalVariableReadNode))
          (name = node.name) && found << name unless safe
        end
        kept = case node
               when Prism::ArgumentsNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::ParenthesesNode, Prism::StatementsNode, Prism::ImplicitNode, Prism::ConstantPathNode, Prism::BlockArgumentNode then safe
               # A copy holds the parts, which are symbols where the macro reads them.
               when Prism::SplatNode, Prism::AssocSplatNode, Prism::ClassNode then true
               else false
               end
        node.compact_child_nodes.each { |child| pending << [child, kept || (node.is_a?(Prism::CallNode) && passes?(node, child))] }
      end
      found
    end

    # Whether the call changes nothing of the part of it.
    #: (Prism::CallNode, Prism::Node) -> bool
    def passes?(node, part)
      return ASKS.include?(node.name) && node.block.nil? if part.equal?(node.receiver)
      return true if part.is_a?(Prism::BlockArgumentNode)

      part.equal?(node.arguments) && (ACTIONS.include?(node.name) || CHAINS.include?(node.name) || BRINGS.include?(node.name) || macro?(node.name) || node.name == :with_options)
    end

    # Whether every process gives the same module or class for the node.
    #: (Prism::Node, Set[Symbol]) -> bool
    def mixable?(node, given)
      case node
      when Prism::SelfNode then true
      when Prism::ConstantReadNode then module?(node.name)
      when Prism::ConstantPathNode then (name = node.name) ? module?(name) : false
      when Prism::LocalVariableReadNode then given.include?(node.name)
      when Prism::SplatNode then (value = node.expression) ? mixable?(value, given) : false
      when Prism::ParenthesesNode then (body = node.body) ? mixable?(body, given) : false
      when Prism::StatementsNode then node.body.size == 1 && mixable?(node.body.fetch(0), given)
      when Prism::CallNode
        return true if node.slice.match?(ROUTES)

        # `Class.new(Base) { ... }`, and a class that takes one number, as
        # `ActiveRecord::Migration[8.1]`.
        %w[Class Module Struct Data].include?(node.receiver&.slice.to_s.delete_prefix("::")) && (node.arguments&.arguments || []).all? { settled?(_1, given) } ||
          (node.name == :[] && node.receiver.is_a?(Prism::ConstantPathNode) && node.arguments&.arguments&.first.is_a?(Prism::FloatNode))
      else false
      end
    end

    # Whether the constant names one module or class. A name that no text
    # writes with `=` does.
    #: (Symbol) -> bool
    def module?(name)
      return false if @changed.include?(:*) && @constants.key?(name)

      values = @constants.fetch(name, [])
      @constants[name] = [nil]
      settled = values.all? { |value| !value.nil? && mixable?(value, Set.new) }
      values.empty? ? @constants.delete(name) : @constants[name] = values
      settled
    end

    # Whether every process gives the node the same value, as far as the
    # Whether every process gives the node the same value, as far as the
    # callbacks go: a lambda is asked for each request.
    #: (Prism::Node, Set[Symbol]) -> bool
    def settled?(node, given)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::IntegerNode, Prism::LambdaNode, Prism::BlockNode, Prism::ForwardingArgumentsNode
        true
      when Prism::ArrayNode, Prism::KeywordHashNode, Prism::HashNode then node.elements.all? { settled?(_1, given) }
      when Prism::AssocNode then settled?(node.key, given) && settled?(node.value, given)
      when Prism::SplatNode, Prism::BlockArgumentNode then (value = node.expression).nil? || settled?(value, given)
      when Prism::AssocSplatNode then (value = node.value).nil? || settled?(value, given)
      when Prism::ParenthesesNode then (body = node.body).nil? || settled?(body, given)
      when Prism::StatementsNode then node.body.size == 1 && settled?(node.body.fetch(0), given)
      when Prism::ImplicitNode then settled?(node.value, given)
      when Prism::LocalVariableReadNode then given.include?(node.name)
      when Prism::ConstantReadNode then constant?(node.name)
      when Prism::ConstantPathNode then (name = node.name) ? constant?(name) : false
      when Prism::CallNode
        receiver = node.receiver
        return settled?(receiver, given) if node.name == :freeze && receiver && node.arguments.nil?

        node.arguments.nil? && node.block.is_a?(Prism::BlockNode) && (receiver.nil? ? %i[proc lambda].include?(node.name) : node.name == :new && receiver.slice.delete_prefix("::") == "Proc")
      else false
      end
    end

    # A name that no text writes is a class or a module, or a library's.
    #: (Symbol) -> bool
    def constant?(name)
      values = @constants.fetch(name, [])
      return true if values.empty?
      # A list that a text changes after its write, or may.
      return false if (@changed.include?(name) || @changed.include?(:*)) && values.any? { !fixed?(_1) }

      # One that is written with itself settles nothing.
      @constants[name] = [nil]
      settled = values.all? { |value| !value.nil? && settled?(value, Set.new) }
      @constants[name] = values
      settled
    end

    # Whether no call can change the value.
    #: (Prism::Node?) -> bool
    def fixed?(node)
      case node
      when Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::IntegerNode, Prism::LambdaNode, Prism::ConstantReadNode, Prism::ConstantPathNode then true
      when Prism::CallNode
        list = node.receiver
        node.name == :freeze && (list.is_a?(Prism::StringNode) || (list.is_a?(Prism::ArrayNode) && list.elements.all? { fixed?(_1) }))
      else false
      end
    end

    # Whether the body may end before its last statement.
    #: (Prism::Node) -> bool
    def exits?(node)
      queue = node.compact_child_nodes
      while (one = queue.shift)
        return true if EXITS.any? { |kind| one.is_a?(kind) }

        queue.concat(one.compact_child_nodes) unless one.is_a?(Prism::DefNode) || one.is_a?(Prism::ClassNode) || one.is_a?(Prism::ModuleNode) || one.is_a?(Prism::BlockNode) || one.is_a?(Prism::LambdaNode)
      end
      false
    end
  end
end
