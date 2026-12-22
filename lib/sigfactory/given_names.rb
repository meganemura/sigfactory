# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "literal"
require_relative "closed_world"

module Sigfactory
  # Which names a parameter can hold, where a method calls by a name one of
  # its callers gives it, as `def self.load(records, direction)` does with
  # `records.public_send(direction)`. It is pure: the app's texts in, the
  # names out, or nil where a caller the texts do not show may give another.
  #
  # Only a class method qualifies, and only of a class that no text hands on.
  # Code outside the texts then never holds the class, so each call of the
  # method is one the texts write. An instance travels to a library too
  # easily (a job's perform, a Rack app's call), so an instance method's
  # callers are never all known.
  #
  # It knows Prism and nothing of Rails or files.
  class GivenNames
    # The classes of Ruby's own that run no hook on a class derived from them.
    CORE = %w[Object Array Hash String Struct Data].to_set.freeze #: Set[String]

    # The calls that give back their receiver, a method of it, or a value
    # that holds it, so a constant they are called on is handed on.
    KEEPERS = %i[
      itself tap then yield_self freeze dup clone send public_send __send__ try try!
      method public_method instance_method public_instance_method singleton_class singleton_method
      instance_eval instance_exec class_eval class_exec module_eval module_exec
      presence with_options in? to_enum enum_for name to_s inspect
    ].concat(ClosedWorld::MIXERS).to_set.freeze #: Set[Symbol]

    # The calls that find a class by a name or from another class, and the
    # ones that give many at once.
    LOOKUPS = %i[const_get constantize safe_constantize const_missing module_parent superclass attached_object].to_set.freeze #: Set[Symbol]
    COLLECTIONS = %i[constants each_object subclasses descendants].to_set.freeze #: Set[Symbol]

    # The calls that give the classes below their receiver.
    FAMILIES = %i[subclasses descendants].to_set.freeze #: Set[Symbol]

    # The methods Ruby defines for a class itself, every hook among them
    # (method_added, inherited, const_missing), and the names it asks a value
    # for by itself. Ruby may call a class method of such a name with no text
    # that says so. load is left out: Kernel's is a function that only a
    # written call runs.
    ASKED = %i[coerce call each exception deconstruct deconstruct_keys refined _load _dump marshal_load marshal_dump init_with encode_with].freeze #: Array[Symbol]
    RUBYS = (Class.instance_methods + Class.private_instance_methods + Module.private_instance_methods + ASKED - [:load]).to_set.freeze #: Set[Symbol]

    # Whether Ruby may call a method of the name by itself.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def self.rubys?(name) = RUBYS.include?(name) || name.match?(/\A(?:to_|respond_to)|_missing\??\z|\W\z/)

    # @rbs @calls: Hash[Symbol, Array[Prism::CallNode]]
    # @rbs @above: Set[String]
    # @rbs @named: Set[String]
    # @rbs @apart: Array[[Set[String], Set[String]]]
    # @rbs @spelled: Set[String]
    # @rbs @handed: Set[String]
    # @rbs @renamed: Set[String]
    # @rbs @supers: Set[Symbol]
    # @rbs @parents: Hash[String, Array[String?]]
    # @rbs @looked_up: bool
    # @rbs @unread: Array[String]
    # @rbs @partly: Array[Regexp]

    # Unread are sources that hold Ruby no one parsed, such as a template
    # with no handler sigfactory reads. Others are the trees of files the
    # check leaves out: a script that spells `:load` for its own ends names no
    # method of a class it never mentions.
    #: (Array[Prism::Node], ?Array[String], ?Array[Prism::Node]) -> void
    def initialize(trees, unread = [], others = [])
      @unread = unread
      @calls = {}
      @above = Set.new
      @named = Set.new
      @spelled = Set.new
      @handed = Set.new
      @renamed = Set.new
      @supers = Set.new
      @parents = {}
      @looked_up = false
      @partly = []
      trees.each { read(_1, nil, nil, :instance) }
      whole = @spelled
      @apart = others.map do |tree|
        @spelled = Set.new
        @named = Set.new
        read(tree, nil, nil, :instance)
        [@spelled, @named]
      end
      @spelled = whole
    end

    # The names a local of the def can hold where the text reads it, nil
    # where that is not settled. Owner is the last name of the class whose
    # body holds the def.
    #: (Prism::DefNode, String, Symbol) -> Array[Symbol]?
    def of(method, owner, name)
      return nil unless method.receiver.is_a?(Prism::SelfNode) && closed?(owner)
      return nil if GivenNames.rubys?(method.name) || spelled?(owner, method.name.to_s) || @supers.include?(method.name)
      return nil if @partly.any? { method.name.match?(_1) }
      return nil unless GivenNames.bindings(method, name) == 1
      return nil if @unread.any? { _1.match?(/\b(?:#{owner}|#{Literal.pattern(method.name.to_s)}|constantize|safe_constantize|const_get)\b|\.class\b/) }

      index = (method.parameters&.requireds || []).index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == name } or return nil
      # Every call of the name counts, also one with no receiver in another
      # class or outside any: `def Box.last = pick(:last)` is written there,
      # and a block can run with this class as self.
      calls = @calls.fetch(method.name, []).reject { short?(_1, index) }
      return nil if calls.empty?

      names = calls.map { |call| given(call, index) }
      names.include?(nil) ? nil : names.compact.uniq
    end

    # How often a tree binds a local of the name: as a parameter, or by any
    # write or target.
    #: (Prism::Node, Symbol) -> Integer
    def self.bindings(node, name)
      own = case node
            when Prism::LocalVariableReadNode, Prism::CallNode, Prism::DefNode then 0
            when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode,
                 Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
                 Prism::BlockLocalVariableNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
                 Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
              node.name == name ? 1 : 0
            else 0
            end
      node.compact_child_nodes.sum(own) { bindings(_1, name) }
    end

    private

    # Whether a text may name the method for a call by name on its class. In
    # a file apart, only where the file mentions the class, or asks a value
    # for its class.
    #: (String, String) -> bool
    def spelled?(owner, name)
      word = /\b(?:#{Regexp.escape(owner)}|class)\b/
      @spelled.include?(name) || @apart.any? do |spelled, named|
        spelled.include?(name) && (named.include?(owner) || named.include?("class") || spelled.any? { !_1.valid_encoding? || _1.match?(word) })
      end
    end

    # Whether no text hands the class on: each place that names it calls a
    # method of it, derives from it, or looks a constant up in it, no string
    # spells it, its own class methods keep self to themselves, and nothing
    # above it is a library's, whose inherited hook would hold it.
    #: (String) -> bool
    def closed?(owner)
      return false if @looked_up || @handed.include?(owner) || [@spelled, *@apart.map(&:first)].any? { |words| words.any? { _1 == owner || _1.end_with?("::#{owner}") } }

      # A class gives only its own family, so one that is no class of Ruby's
      # own, under its own name, gives none of the owner's.
      return false if @above.any? { CORE.include?(_1) || _1 == "BasicObject" || _1 == owner || @renamed.include?(_1) }

      parents = @parents[owner] or return false
      parents.all? { _1.nil? || CORE.include?(_1) } && @parents.none? { |_, above| above.include?(owner) }
    end

    # A call that passes too few arguments to give the parameter one never
    # runs the method: Ruby raises on it.
    #: (Prism::CallNode, Integer) -> bool
    def short?(call, index)
      arguments = call.arguments&.arguments || []
      arguments.size <= index && arguments.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
    end

    # Only a symbol stays the name the caller wrote: a string can be changed
    # in place before the call by a name reads it.
    #: (Prism::CallNode, Integer) -> Symbol?
    def given(call, index)
      arguments = (call.arguments&.arguments || []).first(index + 1)
      return nil if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      node = arguments[index]
      Literal.symbol(node.unescaped) if node.is_a?(Prism::SymbolNode)
    end

    # Host is the last name of the enclosing class or module. Place says
    # what self is there: `:body` that class or module, `:meta` the body of
    # its singleton class, whose defs are its class methods, and `:instance`
    # one of its objects.
    #: (Prism::Node, Prism::Node?, String?, Symbol) -> void
    def read(node, parent, host, place)
      case node
      when Prism::ClassNode
        name = node.constant_path.slice.split("::").last.to_s
        (@parents[name] ||= []) << node.superclass&.slice&.delete_prefix("::")
        return read_body(node, name)
      when Prism::ModuleNode
        return read_body(node, node.constant_path.slice.split("::").last.to_s)
      when Prism::SingletonClassNode then place = :meta
      when Prism::BlockNode, Prism::LambdaNode then place = :body
      when Prism::DefNode
        place = node.receiver || place == :meta ? :body : :instance
        @supers << node.name if GivenNames.super?(node)
      when Prism::SymbolNode, Prism::StringNode
        @spelled << node.unescaped
      when Prism::SelfNode
        @handed << host if host && place != :instance && !kept?(node, parent)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        @named << node.name.to_s
        @handed << node.name.to_s unless kept?(node, parent)
      when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        # A name given again by hand may be another class.
        @handed << node.name.to_s
        @renamed << node.name.to_s
      when Prism::CallNode
        (@calls[node.name] ||= []) << node
        partly(node)
        @named << "class" if node.name == :class
        # `self.class` is the class itself, and a module's class methods can
        # hand on the class that takes them. A keeper with no receiver is called
        # on self, so it hands on the class as `self.itself` does.
        @handed << host if host && (ClosedWorld::MIXERS.include?(node.name) || (KEEPERS.include?(node.name) && node.receiver.nil? && place != :instance) || (node.name == :class && !kept?(node, parent)))
        above = node.receiver
        if FAMILIES.include?(node.name) && (above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)) then @above << above.name.to_s
        elsif COLLECTIONS.include?(node.name) || (LOOKUPS.include?(node.name) && !literal?(node) && !kept?(node, parent)) then @looked_up = true
        end
      end
      node.compact_child_nodes.each { read(_1, node, host, place) }
    end

    # Keeps the names that a call by a partly computed name, such as
    # `send("#{key}_at", value)`, can have. Assigned lets such a call pass
    # where none of the names that build an object fits, and the method this
    # reader answers for is not one it knows.
    #: (Prism::CallNode) -> void
    def partly(node)
      first = node.arguments&.arguments&.first
      return unless first.is_a?(Prism::InterpolatedStringNode) || first.is_a?(Prism::InterpolatedSymbolNode)
      return unless [ClosedWorld::SENDS, ClosedWorld::TRIES, ClosedWorld::METHOD_OBJECTS].any? { _1.include?(node.name) }

      head, tail = [first.parts.first, first.parts.last].map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : "" }
      @partly << /\A#{head}.*#{tail}\z/m
    end

    # Whether a lookup names its constant with a literal, which `spelled`
    # holds.
    #: (Prism::CallNode) -> bool
    def literal?(node)
      first = node.arguments&.arguments&.first || node.receiver
      first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
    end

    #: (Prism::ClassNode | Prism::ModuleNode, String) -> void
    def read_body(node, name)
      node.superclass&.then { read(_1, node, nil, :instance) } if node.is_a?(Prism::ClassNode)
      node.body&.then { read(_1, node, name, :body) }
    end

    # Whether the place that reads a class keeps it from going on as a value.
    #: (Prism::Node, Prism::Node?) -> bool
    def kept?(node, parent)
      case parent
      when Prism::CallNode then parent.receiver.equal?(node) && !KEEPERS.include?(parent.name)
      # `def Box.x` and `class << Box` run code with Box as self outside the
      # body that names it, where a self is not known to be Box.
      when Prism::DefNode, Prism::SingletonClassNode then node.is_a?(Prism::SelfNode)
      when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantPathNode, Prism::RescueNode then true
      else false
      end
    end

    #: (Prism::Node) -> bool
    def self.super?(node)
      return true if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)

      node.compact_child_nodes.any? { super?(_1) }
    end
  end
end
