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
  # that the texts write with these. Any other form counts, as does a class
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
      @called = Set.new
      @places = []
      trees.each_value { gather(_1) }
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
      when Prism::CallNode then @called << node.name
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
      when Prism::SingletonClassNode then inner = around.with(single: true)
      when Prism::DefNode
        own = !node.receiver.nil? || around.single
        waits(node, path, around) if own
        inner = around.with(branch: around.branch || exits?(node), given: own || macro?(node.name) ? given(node) : Set.new, instance: !own && !macro?(node.name))
      when Prism::BlockNode, Prism::LambdaNode then inner = around.with(branch: around.branch || exits?(node))
      when Prism::CallNode then call(node, path, around)
      else inner = around.with(branch: true) if BRANCHES.any? { node.is_a?(_1) }
      end
      node.compact_child_nodes.each { visit(_1, path, inner) }
    end

    # Keeps the place of a macro that a process may run otherwise. One in an
    # instance method runs while an action does, which WrittenFirst reads.
    #: (Prism::CallNode, String, Around) -> void
    def call(node, path, around)
      return if around.instance

      changes = ACTIONS.include?(node.name) || CHAINS.include?(node.name) || macro?(node.name) || node.name == :with_options
      return unless changes || BRINGS.include?(node.name)

      values = [] #: Array[Prism::Node]
      node.arguments&.arguments&.each { values << _1 }
      (block = node.block) && values << block
      return if !around.branch && (!changes || values.all? { settled?(_1, around.given) })

      receiver = node.receiver
      owners = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? [around.owner] : named(receiver, around.owner)
      # What a module is mixed into by another name is no controller that the
      # text shows, and a library does it all the time.
      owners ||= changes ? [nil] : [] #: Array[String?]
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
      names - written
    end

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

      # One that is written with itself settles nothing.
      @constants[name] = [nil]
      settled = values.all? { |value| !value.nil? && settled?(value, Set.new) }
      @constants[name] = values
      settled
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
