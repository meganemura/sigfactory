# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Pure: the app's texts in; whether what a call stands on may be a
  # controller or a mailer, out. VoidResults asks it of a call whose receiver
  # the checker gave no answer for, as in a template or a test that it does
  # not read: `@stories.index(story)` says nothing of the action `index`.
  #
  # A controller is made by Rails, one a request, and code reaches it as self
  # or by its name (`controller`, `@controller`, `StoriesController.new`). So
  # a receiver is none where it names none and no code of the app hands one
  # on. Self, or a name of one, that stands where a value is taken counts as
  # handed on (leaks), so no other name of the app's can hold one. What a
  # receiver may be is an allowlist: a value that a gem hands a block, and an
  # object of a class that is computed, may each be a controller. It does not
  # follow a gem that keeps the controller and gives it back under another
  # name, or hands it to a def.
  #
  # It knows Prism and nothing of the checker or files.
  class ControllerReach
    ANY = "*" #: String

    # What a test calls the object it is about, and a test about one.
    TESTED = %w[subject described_class].freeze #: Array[String]
    ABOUT = /(?:Controller|Mailer)\b|:(?:controller|mailer)\b/ #: Regexp
    NAMED = /(?:controller|mailer)\z/i #: Regexp
    # The key under which Rails keeps the controller of a request.
    KEPT = "action_controller.instance" #: String
    # In a text that is not read as code, the name where a value is taken.
    PASSED = /[(,=\[]\s*@?\w*(?:controller|mailer)\b(?!\s*[.:=])/ #: Regexp

    # The calls on self that give self back or hand it to their block.
    HANDS = %w[tap then yield_self itself instance_eval to_enum enum_for dup clone binding].freeze #: Array[String]
    # The macros that hand the controller to a callback that takes a parameter.
    CALLBACKS = /\A(?:(?:prepend|append|skip)_)?(?:before|after|around)_action\z|\A(?:layout|(?:before|after|around)_(?:deliver|render))\z/ #: Regexp
    # The calls whose block runs on another self.
    MOVES = %w[class_eval class_exec module_eval module_exec instance_eval instance_exec included prepended define_method on_load new].freeze #: Array[String]
    # Ruby's own calls that hand their block what the receiver holds.
    ITERATORS = %w[each map flat_map collect select filter filter_map reject find detect each_with_index each_with_object each_slice each_cons each_entry
                   each_key each_value each_pair each_index sort_by min_by max_by sum any? all? none? one? count partition group_by times upto downto step
                   find_index take_while drop_while to_h inject reduce zip cycle].freeze #: Array[String]

    # @rbs @texts: Hash[String, String]
    # @rbs @leaks: Set[String]
    # @rbs @foreign: Hash[String, Set[Symbol]]
    # @rbs @path: String
    # @rbs @routes: Set[Symbol]
    # @rbs @about: bool
    # @rbs @classes: Set[String]

    # texts are read as Ruby, the templates' among them; words are not.
    # @rbs texts: Hash[String, String]
    # @rbs words: Array[String]
    #: (Hash[String, String], Array[String]) -> void
    def initialize(texts, words)
      @texts = texts
      @leaks = Set.new
      @foreign = {}
      @path = ""
      @routes = Set.new
      @about = false
      @classes = Set.new
      @leaks << ANY if words.any? { _1.match?(PASSED) }
      trees = texts.transform_values { Prism.parse(_1).value }
      @classes = controller_classes(trees.values)
      trees.each do |path, tree|
        @path = path
        text = texts.fetch(path)
        @routes = routes(tree)
        @about = text.match?(ABOUT)
        read(tree, nil, false, true)
      end
    end

    # The classes and modules whose code hands self on, ANY where the text
    # does not say whose object it is.
    attr_reader :leaks #: Set[String]

    # Whether the text shows that the receiver is no controller, as long as
    # none is handed on.
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> bool
    def apart?(path, node)
      @texts.key?(path) && other?(path, node)
    end

    private

    # @rbs path: String
    # @rbs node: Prism::Node?
    #: (String, Prism::Node?) -> bool
    def other?(path, node)
      case node
      when Prism::CallNode
        return false if names?(node)

        on = node.receiver
        return !HANDS.include?(node.name.to_s) if on.nil? || on.is_a?(Prism::SelfNode)
        return constant?(on) && !controller_class?(on) if %i[new allocate].include?(node.name)

        other?(path, on)
      when Prism::LocalVariableReadNode then !node.name.start_with?("_") && !node.name.match?(NAMED) && !@foreign.fetch(path, Set.new).include?(node.name)
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && other?(path, body.body.last)
      when Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode then !node.name.to_s.match?(NAMED)
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode,
           Prism::ArrayNode, Prism::HashNode, Prism::IntegerNode, Prism::RangeNode, Prism::RegularExpressionNode then true
      else false
      end
    end

    # Whether the call itself names a controller, or takes the name of one.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def names?(node)
      return true if node.name.match?(NAMED) || (node.receiver.nil? && TESTED.include?(node.name.to_s))

      (node.arguments&.arguments || []).any? { |each| (each.is_a?(Prism::StringNode) || each.is_a?(Prism::SymbolNode)) && (each.unescaped.scrub.match?(NAMED) || each.unescaped == KEPT) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # Whether a constant names a class of controllers or mailers, by its own
    # name or by what the texts say it inherits from.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def controller_class?(node) = node.slice.match?(NAMED) || @classes.include?(last(node))

    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def last(node) = node.slice.split("::").last.to_s

    # The last part of the name of each class that inherits from a controller,
    # or constant that holds one, though its name does not say so.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[String]
    def controller_classes(trees)
      pairs = [] #: Array[[String, String]]
      nodes = trees.dup #: Array[Prism::Node]
      while (node = nodes.pop)
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode then pairs << [last(node.constant_path), node.superclass.slice] if node.superclass
        when Prism::ConstantWriteNode then pairs << [node.name.to_s, node.value.slice]
        when Prism::ConstantPathWriteNode then pairs << [last(node.target), node.value.slice]
        end
      end
      found = Set.new #: Set[String]
      loop do
        more = pairs.select { |name, from| !found.include?(name) && from.split(/\W+/).any? { _1.match?(NAMED) || found.include?(_1) } }
        return found if more.empty?

        found.merge(more.map(&:first))
      end
    end

    # Finds where self, or a name of a controller, stands where a value is
    # taken. value says that it does at this node.
    # @rbs node: Prism::Node?
    # @rbs owner: String? -- the class or module written around the node
    # @rbs object: bool -- whether self is an object of it there
    # @rbs value: bool
    #: (Prism::Node?, String?, bool, bool) -> void
    def read(node, owner, object, value)
      case node
      when nil then nil
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        inner = name.start_with?("::") || owner.nil? || owner == ANY ? "::#{name.delete_prefix("::")}" : "#{owner}::#{name}"
        read(node.body, inner, false, true)
      when Prism::SingletonClassNode then read(node.body, owner, false, true)
      when Prism::DefNode
        around = @routes
        @routes = routes(node)
        read(node.parameters, owner, node.receiver.nil?, true)
        read(node.body, owner, node.receiver.nil?, true)
        @routes = around
      when Prism::SelfNode then @leaks << owner if value && object && owner
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then @leaks << ANY if value && node.name.match?(NAMED) && !@routes.include?(node.name)
      # What stands left of && is given only where it is no object, and a text
      # takes a string of what stands in it.
      when Prism::AndNode
        read(node.left, owner, object, false)
        read(node.right, owner, object, value)
      when Prism::EmbeddedStatementsNode then (node.statements&.body || []).each { read(_1, owner, object, false) }
      when Prism::IfNode, Prism::UnlessNode
        read(node.predicate, owner, object, false)
        (node.compact_child_nodes - [node.predicate]).each { read(_1, owner, object, value) }
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then read(node.value, owner, object, !node.name.match?(NAMED))
      when Prism::CallNode then call(node, owner, object, value)
      else node.compact_child_nodes.each { read(_1, owner, object, true) }
      end
    end

    # The locals of a def, or of the text outside any, that hold the name a
    # route gives, as `controller = route.defaults[:controller]` does: every
    # place that sets one takes such a key.
    # @rbs scope: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def routes(scope)
      found = Set.new #: Set[Symbol]
      others = Set.new #: Set[Symbol]
      queue = scope.compact_child_nodes #: Array[Prism::Node]
      while (node = queue.shift)
        next if node.is_a?(Prism::DefNode)

        queue.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode then (key?(node.value) ? found : others) << node.name
        when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode then others << node.name
        when Prism::ParametersNode then others.merge(node.slice.scan(/[a-z_]\w*/).map { _1.to_s.to_sym })
        end
      end
      found - others
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def key?(node)
      key = node.is_a?(Prism::CallNode) && node.name == :[] ? node.arguments&.arguments&.first : nil
      (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && key.unescaped == "controller"
    end

    # @rbs node: Prism::CallNode
    # @rbs owner: String?
    # @rbs object: bool
    # @rbs value: bool
    #: (Prism::CallNode, String?, bool, bool) -> void
    def call(node, owner, object, value)
      name = node.name.to_s
      on = node.receiver
      own = on.nil? || on.is_a?(Prism::SelfNode)
      given = node.arguments&.arguments || []
      @leaks << ANY if name == "receiver" || (on && on.slice.delete_prefix("::") == "ObjectSpace")
      @leaks << ANY if value && given.empty? && node.block.nil? && name.match?(NAMED)
      @leaks << ANY if value && %w[new allocate].include?(name) && on && (on.slice.match?(NAMED) || (@about && on.slice == "described_class"))
      @leaks << ANY if value && @about && on.nil? && name == "subject"
      @leaks << ANY if value && given.any? { _1.is_a?(Prism::StringNode) && _1.unescaped == KEPT }
      @leaks << ANY if name == "instance_variable_get" && given.none? { _1.is_a?(Prism::SymbolNode) && !_1.unescaped.match?(NAMED) }
      if own && HANDS.include?(name)
        @leaks << owner if object && owner
      elsif on && HANDS.include?(name)
        # `controller.tap { |c| ... }` hands it on as `foo(controller)` does.
        read(on, owner, object, true)
        on = nil
      end
      callback(node, owner || ANY) if on.nil? && name.match?(CALLBACKS)
      read(on, owner, object, false)
      given.each { read(_1, owner, object, true) }
      block = node.block
      return read(block, owner, object, true) unless block.is_a?(Prism::BlockNode)

      foreign(block) unless ITERATORS.include?(name) && !own
      # A block in the body of a class may run on an object of it, and one
      # that another class runs on an object of any.
      moved = owner.nil? && MOVES.include?(name)
      read(block.parameters, moved ? ANY : owner, true, true)
      read(block.body, moved ? ANY : owner, true, true)
    end

    # A callback that takes a parameter, or an object that Rails calls with
    # the controller, has it under another name.
    # @rbs node: Prism::CallNode
    # @rbs owner: String
    #: (Prism::CallNode, String) -> void
    def callback(node, owner)
      given = node.arguments&.arguments || []
      @leaks << owner unless given.all? { |each| [Prism::SymbolNode, Prism::StringNode, Prism::KeywordHashNode, Prism::LambdaNode, Prism::NilNode, Prism::FalseNode].any? { |kind| each.is_a?(kind) } }
      queue = [*given, node.block].compact #: Array[Prism::Node]
      while (part = queue.shift)
        queue.concat(part.compact_child_nodes) unless part.is_a?(Prism::BlockNode) || part.is_a?(Prism::LambdaNode)
        next unless part.is_a?(Prism::BlockNode) || part.is_a?(Prism::LambdaNode)

        @leaks << owner unless names(part).all? { _1&.match?(NAMED) }
      end
    end

    # The names of a block's parameters, nil for one without a plain name.
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    #: (Prism::BlockNode | Prism::LambdaNode) -> Array[Symbol?]
    def names(block)
      written = block.parameters
      return [] if written.nil?
      return [nil] unless written.is_a?(Prism::BlockParametersNode)

      (written.parameters&.compact_child_nodes || []).map { _1.is_a?(Prism::RequiredParameterNode) ? _1.name : nil }
    end

    # The names under which a call that is none of Ruby's own iterators hands
    # its block a value.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> void
    def foreign(block)
      names = block.parameters&.slice.to_s.scan(/[a-z_]\w*/).map { _1.to_s.to_sym }
      (@foreign[@path] ||= Set.new).merge(names)
    end
  end
end
