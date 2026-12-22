# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"
require_relative "signatures"

module Sigfactory
  # The names an object answers although no signature can hold them, so that
  # "does not have method" says nothing of them:
  #
  # - Any name on an `OpenStruct`, called with no arguments or as a writer.
  # - Any name on an object of a class of the app, where each `method_missing`
  #   of the app does no more than look the name up, as `@data[name]`.
  # - Where the class sends what it lacks to another object, as
  #   `SimpleDelegator` and `delegate_missing_to` do, or its
  #   `method_missing` does anything else, such as `super`, any name that
  #   some class is known to have. Which object it holds is not followed, but a
  #   name that nothing has is a mistake whatever it holds.
  #
  # A library's own `method_missing` does not count: Rails, RSpec, and most
  # gems answer a few names there and refuse the rest.
  #
  # It is pure: the facts with the classes of the checked files, the app's
  # texts, and a diagnostic in. It knows Prism and nothing of Steep or files.
  class AnsweredNames
    REFUSED = /\AType `(.+)` does not have method `(.+)`/ #: Regexp
    MISSING = "method_missing" #: String

    # The classes of Ruby's own library that send what they lack to the
    # object they hold, and the one whose instances answer any name.
    HOLDERS = %w[Delegator SimpleDelegator].freeze #: Array[String]
    STRUCT = "OpenStruct" #: String

    # The calls that take the name in a method_missing and refuse none of
    # them for want of a method, and what turns the name into their key.
    LOOKUPS = %i[[] []= fetch key? dig].freeze #: Array[Symbol]
    KEYS = %i[to_s to_sym].freeze #: Array[Symbol]

    # What the checker says of `OpenStruct.new(id: 1)`: the signatures of
    # another library name the class and do not say what `new` takes.
    UNEXPECTED = %w[Ruby::UnexpectedKeywordArgument Ruby::UnexpectedPositionalArgument].freeze #: Array[String]

    # @rbs @facts: ^() -> Facts
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @declared: ^(String) -> bool
    # @rbs @namespaces: Hash[String, Facts::Namespace]?
    # @rbs @names: Set[String]?
    # @rbs @answers: Hash[[String, bool], Symbol?]
    # @rbs @own: Symbol?

    # Each is asked for only where a diagnostic needs it: facts gives the
    # facts with the classes of the checked files merged in, texts every text
    # of the app by its path, and the block whether a signature declares a
    # method of the name on any class.
    # @rbs facts: ^() -> Facts
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &declared: (String) -> bool
    #: (^() -> Facts, ^() -> Hash[String, String]) { (String) -> bool } -> void
    def initialize(facts, texts, &declared)
      @facts = facts
      @texts = texts
      @declared = declared
      @namespaces = nil
      @names = nil
      @answers = {}
      @own = nil
    end

    # Whether the diagnostic refuses what the object answers.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(diagnostic)
      return struct?(diagnostic) if UNEXPECTED.include?(diagnostic.id)

      refused = REFUSED.match(diagnostic.message) or return false
      name = refused[2].to_s
      # The object of a type that is several at once is one of them, and the
      # checker does not say which of them it refuses.
      AnsweredNames.split(refused[1].to_s, " | ").all? do |arm|
        AnsweredNames.split(arm, " & ").any? { |part| answers?(part, name, diagnostic) }
      end
    end

    # The parts of a type that stand beside each other, without the
    # parentheses around it.
    # @rbs type: String
    # @rbs by: String
    #: (String, String) -> Array[String]
    def self.split(type, by)
      parts = [""] #: Array[String]
      depth = 0
      type.split(/(#{Regexp.escape(by)}|[\[\](){}])/).each do |piece|
        if piece == by && depth.zero?
          parts << ""
          next
        end
        depth += 1 if piece.match?(/\A[\[({]\z/)
        depth -= 1 if piece.match?(/\A[\])}]\z/)
        parts[-1] = "#{parts.last}#{piece}"
      end
      return parts if parts.size > 1 || !type.start_with?("(") || !type.end_with?(")")

      split(type[1...-1].to_s, by)
    end

    private

    # Whether an object of the type answers the name through a
    # method_missing.
    # @rbs type: String
    # @rbs name: String
    # @rbs diagnostic: Diagnostic
    #: (String, String, Diagnostic) -> bool
    def answers?(type, name, diagnostic)
      inner = type[/\Asingleton\((.+)\)\z/, 1]
      owner = (inner || type).delete_prefix("::").sub(/\[.*\]\z/m, "")
      return false unless owner.match?(/\A[A-Z]/)

      kind = missing(owner, !inner.nil?, [])
      kind == :any || (kind == :held && known?(name)) || (kind == :struct && (name.end_with?("=") || bare?(diagnostic, name)))
    end

    # Whether the refused call has no arguments. The checker points at the
    # name of a call, and at the start of one with `&.`.
    # @rbs diagnostic: Diagnostic
    # @rbs name: String
    #: (Diagnostic, String) -> bool
    def bare?(diagnostic, name)
      waiting = [Prism.parse(@texts.call[diagnostic.path] || "").value] #: Array[Prism::Node]
      while (node = waiting.shift)
        if node.is_a?(Prism::CallNode) && node.name == name.to_sym && (place = node.safe_navigation? ? node.location : node.message_loc) &&
           [place.start_line, place.start_character_column] == [diagnostic.line, diagnostic.column]
          return node.arguments.nil?
        end
        waiting.concat(node.compact_child_nodes)
      end
      false
    end

    # What the method_missing of a class or module, or of one it takes
    # methods from, answers, for itself or for its instances: any name, the names of
    # the object it holds, or any that an OpenStruct reads and writes.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs above: Array[String]
    #: (String, bool, Array[String]) -> Symbol?
    def missing(name, singleton, above)
      return (:struct if name == STRUCT) || (:held if HOLDERS.include?(name)) unless singleton || !(HOLDERS + [STRUCT]).include?(name)
      return if (namespace = namespaces[name]).nil? || above.include?(name)

      key = [name, singleton] #: [String, bool]
      @answers.fetch(key) do
        above += [name]
        mixed = singleton ? namespace.extends : namespace.includes + namespace.prepends
        from = mixed.map { missing(_1.delete_prefix("::"), false, above) }
        from.unshift(own) if namespace.defined_methods.any? { _1.name == MISSING && _1.singleton == singleton }
        # What delegate_missing_to writes is a method that Rails made.
        from << :held if namespace.generated_methods.any? { _1.name == MISSING && _1.singleton == singleton }
        superclass = namespace.superclass
        from << missing(superclass.delete_prefix("::"), singleton, above) if superclass
        @answers[key] = from.compact.min
      end
    end

    # What a method_missing of the app answers. The defs are read together
    # and not by their class, so that a def the facts do not place, or one
    # made from a symbol or a string, cannot pass for another.
    #: () -> Symbol
    def own
      @own ||= begin
        texts = @texts.call.values.select { _1.include?(MISSING) }
        texts.all? { looks_up?(Prism.parse(_1).value) } ? :any : :held
      end
    end

    # Whether each method_missing in the tree is a def that only looks the
    # name up.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def looks_up?(node)
      case node
      when Prism::DefNode then return only_lookups?(node.body) if node.name == MISSING.to_sym
      when Prism::SymbolNode, Prism::StringNode then return !node.unescaped.scrub.include?(MISSING)
      end
      node.compact_child_nodes.all? { looks_up?(_1) }
    end

    # Whether the only calls in the tree are look-ups, with what they are
    # written on and what makes their key. Another call may refuse the name:
    # `super`, `raise`, a send, or a method of the class that does one.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def only_lookups?(node)
      case node
      when nil then true
      when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode then false
      when Prism::CallNode
        return false unless LOOKUPS.include?(node.name) && node.block.nil? && held?(node.receiver)

        (node.arguments&.arguments || []).all? { |argument| key?(argument) || only_lookups?(argument) }
      else node.compact_child_nodes.all? { only_lookups?(_1) }
      end
    end

    # Whether a look-up is written on a variable, a constant, or a reader of
    # the object.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def held?(node)
      case node
      when Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode then true
      when Prism::CallNode then node.receiver.nil? && node.arguments.nil? && node.block.nil?
      else false
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def key?(node) = node.is_a?(Prism::CallNode) && KEYS.include?(node.name) && node.receiver.is_a?(Prism::LocalVariableReadNode) && node.block.nil?

    # The app's classes and modules by name, and the ones of a library with
    # the methods that the app gives them.
    #: () -> Hash[String, Facts::Namespace]
    def namespaces
      @namespaces ||= begin
        facts = @facts.call
        outside = (facts.outside || []).map { |row| row.namespace.with(defined_methods: row.app_methods, generated_methods: []) }
        (outside + facts.namespaces).to_h { [_1.name, _1] }
      end
    end

    # Whether some class is known to have a method of the name: a signature
    # declares it, the booted app holds it, or a model has a column or an
    # association that gives it.
    # @rbs name: String
    #: (String) -> bool
    def known?(name)
      bare = name.sub(/[=?!]\z/, "")
      @declared.call(name) || names.include?(name) || names.include?(bare)
    end

    #: () -> Set[String]
    def names
      @names ||= begin
        facts = @facts.call
        found = Set.new #: Set[String]
        (facts.namespaces + (facts.outside || []).map(&:namespace)).each { |one| (one.defined_methods + one.generated_methods).each { found << _1.name } }
        facts.models.each do |model|
          Signatures.queried(model).each { found << _1.name }
          model.virtual_attributes.each { found << _1.name }
          model.associations.each { found << _1.name }
        end
        found
      end
    end

    # Whether the diagnostic refuses what an OpenStruct takes: names with
    # their values, as keywords or in one Hash.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def struct?(diagnostic)
      text = @texts.call[diagnostic.path] || ""
      text.include?(STRUCT) && made?(Prism.parse(text).value, [diagnostic.line, diagnostic.column])
    end

    # Whether the place is the only argument of `OpenStruct.new`, and may be
    # a Hash.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, [Integer, Integer]) -> bool
    def made?(node, at)
      if node.is_a?(Prism::CallNode) && node.name == :new && node.receiver&.slice&.delete_prefix("::") == STRUCT
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        only = given.first
        if only && given.size == 1 && [only.location.start_line, only.location.start_character_column] == at
          return [Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::ArrayNode, Prism::SplatNode].none? { only.is_a?(_1) }
        end
      end
      node.compact_child_nodes.any? { made?(_1, at) }
    end
  end
end
