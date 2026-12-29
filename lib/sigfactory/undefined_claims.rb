# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "false_signatures"
require_relative "outline"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # Pure: what a gem's own signature files claim, the gem's texts, and the
  # classes and modules its files define in, the claims of a method that
  # nothing in the gem defines out. A line in sig/ outlives its method when
  # someone renames or removes it, and Steep passes each call of the old
  # name. A booted app answers for its names (FalseSignatures); nothing
  # boots a gem, so this reads the texts, and is exact or silent: a claim
  # stands wherever a method_missing, or a class or module from outside the
  # gem, may answer it, and one computed name given to a call that defines
  # keeps every claim of the gem. Which names the texts define, and where,
  # is Redefined's to say. Its definitions of any name count code that others
  # hand in, which could replace a method but is no method of the gem, so
  # this asks for itself which names the gem computes. It knows neither
  # files nor RBS.
  class UndefinedClaims
    # A def of one of these answers names that no text spells.
    ANSWERERS = %w[method_missing respond_to_missing?].freeze #: Array[String]

    # The calls that define a method of the name, or run the text, they are
    # given: a name the texts compute could be any.
    MAKERS = [*Redefined::NAMED_DEFINERS, *Redefined::EVALS, :eval].to_set.freeze #: Set[Symbol]

    # The calls that run, or give, the method of a name they are handed.
    SENDERS = [*Redefined::SENDS, *Redefined::METHOD_OBJECTS].to_set.freeze #: Set[Symbol]

    # The calls that hand a module to the object they are called on.
    MIXERS = %i[include extend prepend].freeze #: Array[Symbol]

    # @rbs @computed: bool
    # @rbs @spaces: Hash[String, Array[Outline::Namespace]]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @names: Set[String]
    # @rbs @every_object: ^(String) -> bool
    # @rbs @families: Hash[String, Set[String]?]

    # @rbs texts: Hash[String, String] -- the texts a user of the gem may load, so not its tests
    # @rbs &every_object: (String) -> bool -- whether a library declares the method on every object
    #: (Hash[String, String]) { (String) -> bool } -> void
    def initialize(texts, &every_object)
      @spaces = texts.each_value.flat_map { Outline.of(_1) }.group_by { bare(_1.name) }
      @definitions = Redefined.definitions(texts)
      @every_object = every_object
      @names = Set.new
      @computed = false
      @families = {}
      handed = sent = false
      texts.each_value do |text|
        root = Trees.parse(text).value
        read(root, own_makers(root)) do |node|
          handed ||= maker?(node)
          sent ||= sends?(node)
        end
      end
      @computed ||= handed && sent
    end

    # @rbs claims: Array[FalseSignatures::Claims::Method]
    #: (Array[FalseSignatures::Claims::Method]) -> Array[FalseSignatures::Finding]
    def of(claims)
      return [] if @computed

      claims.select { gone?(_1) }.map do |method|
        spelled = "#{method.owner}#{method.singleton ? "." : "#"}#{method.name}"
        FalseSignatures::Finding.new(at: method.at, message: "The signature declares #{spelled}, but the gem defines no #{method.name} there")
      end
    end

    private

    # A module's instance method may come from whatever includes it, and a
    # class that no text defines is not the gem's.
    # @rbs method: FalseSignatures::Claims::Method
    #: (FalseSignatures::Claims::Method) -> bool
    def gone?(method)
      owner = bare(method.owner)
      spaces = @spaces[owner] or return false
      return false if !method.singleton && spaces.any? { _1.kind == "module" }
      return false if @names.include?(method.name) || @names.include?(method.name.delete_suffix("="))
      return false if @every_object.call(method.name) || Class.method_defined?(method.name) || Class.private_method_defined?(method.name)

      family = @families.fetch(owner) { @families[owner] = family_of(owner) } or return false
      # Data.define installs [] on the class it returns. Data itself
      # does not answer it, and an ordinary subclass need not either.
      if method.singleton && method.name == "[]"
        family.each do |name|
          @spaces.fetch(name, []).each do |space|
            parent = space.superclass
            return false if space.record&.kind == "data" && parent && resolved(parent) == "Data"
          end
        end
      end
      kin = family | @spaces.keys.select { |name| related?(name, owner) }
      return false if kin.any? { |name| @spaces.fetch(name, []).any? { |space| space.defined_methods.any? { _1.name == method.name } } }
      return false if family.any? { ruby_answers?(_1, method.name) }

      @definitions.none? { |definition| reaches?(definition, kin) && gives?(definition, method.name) }
    end

    # Whether the class or module may take a method from the owner, so a
    # claim on the owner may speak of what the ones below define.
    # @rbs name: String
    # @rbs owner: String
    #: (String, String) -> bool
    def related?(name, owner)
      family = @families.fetch(name) { @families[name] = family_of(name) }
      family.nil? || family.include?(owner)
    end

    # The owner with every class and module its methods may come from, or
    # nil where one of them is neither the gem's nor Ruby's own.
    # @rbs owner: String
    #: (String) -> Set[String]?
    def family_of(owner)
      found = Set.new #: Set[String]
      queue = [owner]
      while (name = queue.shift)
        next unless found.add?(name)

        spaces = @spaces.fetch(name, nil)
        if spaces.nil?
          return nil unless ruby(name)

          next
        end
        spaces.each do |space|
          [space.superclass, *space.includes, *space.extends].compact.each do |reference|
            queue << (resolved(reference) or return nil)
          end
        end
      end
      found
    end

    # The class or module a written name means, tried from the innermost
    # namespace around it out.
    # @rbs reference: Outline::Reference
    #: (Outline::Reference) -> String?
    def resolved(reference)
      path = bare(reference.path)
      unless reference.path.start_with?("::")
        reference.nesting.map { bare(_1) }.sort_by { -_1.size }.each do |around|
          return "#{around}::#{path}" if @spaces.key?("#{around}::#{path}")
        end
      end
      path if @spaces.key?(path) || ruby(path)
    end

    # A class or module that Ruby's own C code defines: Ruby gives no place
    # for it, and no file of a library stands behind it.
    # @rbs name: String
    #: (String) -> Module?
    def ruby(name)
      # A superclass may be written as a call, as DelegateClass(Array) is.
      return nil unless name.match?(/\A[A-Z]\w*\z/) && Object.const_source_location(name, false)&.empty?

      value = Object.const_get(name, false)
      value if value.is_a?(Module)
    end

    # @rbs name: String
    # @rbs method: String
    #: (String, String) -> bool
    def ruby_answers?(name, method)
      return false if @spaces.key?(name)

      value = ruby(name) or return true
      value.method_defined?(method) || value.private_method_defined?(method) || value.respond_to?(method, true)
    end

    # A module's definitions count for every class: the texts may mix it in
    # by a call this does not read.
    # @rbs definition: Redefined::Definition
    # @rbs kin: Set[String]
    #: (Redefined::Definition, Set[String]) -> bool
    def reaches?(definition, kin)
      owners = definition.owners or return true
      owners.any? do |owner|
        name = bare(owner)
        spaces = @spaces[name]
        spaces.nil? || kin.include?(name) || spaces.any? { _1.kind == "module" }
      end
    end

    # @rbs definition: Redefined::Definition
    # @rbs name: String
    #: (Redefined::Definition, String) -> bool
    def gives?(definition, name)
      names = definition.names or return false
      names.any? { _1.is_a?(Regexp) ? _1.match?(name) : _1.to_s == name || ANSWERERS.include?(_1.to_s) }
    end

    # The names a text hands on as symbols or whole strings, which a way of
    # defining that Redefined does not know may be given, and whether it
    # gives a call that defines a name it computes.
    # @rbs root: Prism::Node
    # @rbs &seen: (Prism::Node) -> void
    # @rbs own: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) { (Prism::Node) -> void } -> void
    def read(root, own)
      queue = [root]
      while (node = queue.shift)
        @names << node.unescaped.scrub if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
        yield node
        @computed ||= node.is_a?(Prism::CallNode) && !(node.receiver.nil? && own.include?(node.name)) && makes?(node)
        queue.concat(node.compact_child_nodes)
      end
    end

    # The names of MAKERS that the text itself defines as methods, as an
    # interpreter defines eval: a call with no receiver there is its own.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def own_makers(root)
      own = Set.new #: Set[Symbol]
      queue = [root]
      while (node = queue.shift)
        own << node.name if node.is_a?(Prism::DefNode) && MAKERS.include?(node.name)
        queue.concat(node.compact_child_nodes)
      end
      own
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def makes?(call)
      arguments = call.arguments&.arguments || []
      return arguments.any? { !spelled?(_1) } if MAKERS.include?(call.name)
      return true if SENDERS.include?(call.name) && arguments.first && maker?(arguments.first)

      block = call.block
      return true if block.is_a?(Prism::BlockArgumentNode) && block.expression&.then { maker?(_1) }
      return false unless MIXERS.include?(call.name) && call.receiver

      # String#prepend takes any value, so only a constant tells a mixin.
      arguments.any? { |argument| constant?(argument) ? !own?(argument) : call.name != :prepend }
    end

    # A definer's name as a symbol, which a send of a computed name may
    # call. Alone it is data, as in a table of names that a checker reads.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def maker?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && MAKERS.include?(node.unescaped.scrub.to_sym)

    # Whether a call may run the method of a name the text computes. A
    # block argument that holds a symbol is left out: it hands the method
    # what the block yields, which no definer of a gem is called with.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def sends?(node)
      return false unless node.is_a?(Prism::CallNode) && SENDERS.include?(node.name)

      name = node.arguments&.arguments&.first
      !name.nil? && !name.is_a?(Prism::SymbolNode) && !name.is_a?(Prism::StringNode)
    end

    # Whether the text gives every name the argument may be. The place an
    # eval is given names nothing.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def spelled?(node)
      case node
      when Prism::SymbolNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::SourceFileNode, Prism::SourceLineNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::DefNode then true
      # A text that an eval runs may define, and a def in it is in no tree.
      when Prism::StringNode then !node.unescaped.match?(/\bdef\b|define/)
      when Prism::KeywordHashNode, Prism::HashNode, Prism::ArrayNode then node.elements.all? { spelled?(_1) }
      when Prism::AssocNode then spelled?(node.key) && spelled?(node.value)
      when Prism::CallNode then node.receiver.nil? && MAKERS.include?(node.name)
      else false
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def own?(node)
      name = bare(node.slice)
      @spaces.each_key.any? { _1 == name || _1.end_with?("::#{name}") }
    end

    # @rbs name: String
    #: (String) -> String
    def bare(name) = name.delete_prefix("::")
  end
end
