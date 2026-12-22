# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "literal"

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
      itself tap then yield_self freeze dup clone extend include prepend send public_send __send__ try try!
      method public_method instance_method public_instance_method singleton_class singleton_method
      instance_eval instance_exec class_eval class_exec module_eval module_exec
      presence with_options in? to_enum enum_for name to_s inspect
    ].to_set.freeze #: Set[Symbol]

    # The calls that mix a module into a class.
    MIXERS = %i[include extend prepend].to_set.freeze #: Set[Symbol]

    # The calls that find a class by a name or from another class, and the
    # ones that give many at once.
    LOOKUPS = %i[const_get constantize safe_constantize const_missing module_parent superclass attached_object].to_set.freeze #: Set[Symbol]
    COLLECTIONS = %i[constants each_object subclasses descendants].to_set.freeze #: Set[Symbol]

    # @rbs @calls: Hash[Symbol, Array[Prism::CallNode]]
    # @rbs @spelled: Set[String]
    # @rbs @handed: Set[String]
    # @rbs @supers: Set[Symbol]
    # @rbs @parents: Hash[String, Array[String?]]
    # @rbs @looked_up: bool
    # @rbs @unread: Array[String]

    # Unread are sources that hold Ruby no one parsed, such as a template
    # with no handler sigfactory reads.
    #: (Array[Prism::Node], ?Array[String]) -> void
    def initialize(trees, unread = [])
      @unread = unread
      @calls = {}
      @spelled = Set.new
      @handed = Set.new
      @supers = Set.new
      @parents = {}
      @looked_up = false
      trees.each { read(_1, nil, nil, :instance) }
    end

    # The names a local of the def can hold where the text reads it, nil
    # where that is not settled. Owner is the last name of the class whose
    # body holds the def.
    #: (Prism::DefNode, String, Symbol) -> Array[Symbol]?
    def of(method, owner, name)
      return nil unless method.receiver.is_a?(Prism::SelfNode) && closed?(owner)
      return nil if @spelled.include?(method.name.to_s) || @supers.include?(method.name)
      return nil unless GivenNames.bindings(method, name) == 1
      return nil if @unread.any? { _1.match?(/\b(?:#{owner}|#{Regexp.escape(method.name.to_s)}|constantize|safe_constantize|const_get)\b|\.class\b/) }

      index = (method.parameters&.requireds || []).index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == name } or return nil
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

    # Whether no text hands the class on: each place that names it calls a
    # method of it, derives from it, or looks a constant up in it, no string
    # spells it, its own class methods keep self to themselves, and nothing
    # above it is a library's, whose inherited hook would hold it.
    #: (String) -> bool
    def closed?(owner)
      return false if @looked_up || @handed.include?(owner) || @spelled.any? { _1 == owner || _1.end_with?("::#{owner}") }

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
        @handed << node.name.to_s unless kept?(node, parent)
      when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        # A name given again by hand may be another class.
        @handed << node.name.to_s
      when Prism::CallNode
        (@calls[node.name] ||= []) << node
        # `self.class` is the class itself, and a module's class methods can
        # hand on the class that takes them.
        @handed << host if host && (MIXERS.include?(node.name) || (node.name == :class && !kept?(node, parent)))
        @looked_up = true if COLLECTIONS.include?(node.name) || (LOOKUPS.include?(node.name) && !literal?(node) && !kept?(node, parent))
      end
      node.compact_child_nodes.each { read(_1, node, host, place) }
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
      when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantPathNode, Prism::DefNode, Prism::RescueNode, Prism::SingletonClassNode then true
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
