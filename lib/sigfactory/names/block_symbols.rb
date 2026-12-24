# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "data_names"
require_relative "given_names"
require_relative "../literal"
require_relative "../outline"

module Sigfactory
  # Pure: the trees of a project's texts in, the places that make a proc of a
  # value that may be the name of a method which defines others, out:
  # `Box.hand(Box, :size, code, &name)` runs `Box.define_method(:size, code)`
  # where `name` holds :define_method. A literal symbol there is Redefined's
  # own, which asks this for every other value.
  #
  # A value counts unless the texts show what it is: a proc, a method object,
  # nil, or a symbol of another method, followed through locals, instance
  # variables, constants, and the parameters of a def by its calls. So no list
  # of the ways to compute a symbol is needed. A caller that no text holds is
  # taken to pass no such name, as everywhere in a reading of the texts. It
  # knows Prism and nothing of Rails or files.
  class BlockSymbols
    # The calls that run a block once, on one value or on none. The proc of a
    # symbol then calls its method with no argument, which defines nothing.
    ONE_VALUE = %i[instance_eval instance_exec].freeze #: Array[Symbol]

    # The calls that take the name of a method and call none by it.
    NAMING = %i[private public protected private_class_method public_class_method module_function private_constant respond_to?
                method_defined? instance_methods attr_reader].freeze #: Array[Symbol]

    # The calls that write a variable or a constant by its name, or make a
    # method that does. A send of one is read as the call; a text that spells
    # one elsewhere may run it on any name.
    WRITERS = %w[instance_variable_set const_set attr attr_accessor attr_writer].freeze #: Array[String]

    # Stands for a variable whose name the text does not give.
    ANY = :* #: Symbol

    # What stands for `alias` among the calls.
    ALIAS = :alias_method #: Symbol

    # The calls that run a proc.
    RUNS = %i[call []].freeze #: Array[Symbol]

    CALLABLES = %i[proc lambda].freeze #: Array[Symbol]

    # The calls that give a method object, a proc, or nil for any name.
    OBJECTS = %i[method public_method singleton_method].freeze #: Array[Symbol]

    # The calls whose first argument is the name of a method that they run,
    # hold, or ask for, or a key, or that a test stands in for, and that keep
    # it to themselves.
    ASKED = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, *NAMING, *DataNames::STUBS, :[], :[]=].freeze #: Array[Symbol]

    # A symbol in a string, which may be code that runs.
    NAMED_IN = /(?<![\w:\-]):([a-z_]\w*[?!=]?)/n #: Regexp

    # The calls that end a def with no value.
    RAISES = %i[raise fail].freeze #: Array[Symbol]

    # What RSpec's matchers that hand the block of `expect` a probe, which is
    # an object of RSpec's own, take after them.
    PROBED = %i[once twice thrice exactly at_least at_most times time].freeze #: Array[Symbol]
    PROBES = %i[yield_control yield_with_no_args yield_with_args yield_successive_args].freeze #: Array[Symbol]
    EXPECTS = %i[to not_to to_not].freeze #: Array[Symbol]

    # @rbs @trees: Array[[String, Prism::Node]]
    # @rbs @runs: ^(String) -> bool
    # @rbs @defs: Hash[Symbol, Array[Prism::DefNode]]
    # @rbs @calls: Hash[Symbol, Array[[Prism::CallNode, Prism::Node]]]
    # @rbs @writes: Hash[Symbol, Array[[Prism::Node?, Prism::Node]]]
    # @rbs @readers: Set[Symbol]
    # @rbs @writers: Set[Symbol] -- the variables that a macro made a writer for
    # @rbs @sent: Array[[String, String]] -- how each name that is not written whole starts and ends, where a send of it passes a value
    # @rbs @spelled: Set[String]
    # @rbs @supers: Set[Symbol]
    # @rbs @open: Set[Symbol]
    # @rbs @found: Array[[String, Prism::Node, Prism::Node, Prism::Node?]]
    # @rbs @bodies: Hash[Prism::DefNode, Prism::Node] -- the class or module that each def is written in
    # @rbs @probed: Array[Prism::CallNode]
    # @rbs @asked: Set[Prism::Node] -- the names that a call takes as its own first argument
    # @rbs @data: Hash[Prism::Node, Array[String]] -- as DataNames gives it, for every text
    # @rbs @kept: Array[Prism::Node] -- the symbols of a method that defines others which stand as a value

    # Runs says of a name whether the method of it defines methods or runs
    # another by name.
    #: (Array[[String, Prism::Node]]) { (String) -> bool } -> void
    def initialize(trees, &runs)
      @trees = trees
      @runs = runs
      @defs = Hash.new { |held, name| held[name] = [] }
      @calls = Hash.new { |held, name| held[name] = [] }
      @writes = Hash.new { |held, name| held[name] = [] }
      @readers = Set.new
      @writers = Set.new
      @sent = []
      @spelled = Set.new
      @supers = Set.new
      @open = Set.new
      @found = []
      @bodies = Hash.new.compare_by_identity
      @probed = []
      @asked = Set.new.compare_by_identity
      @data = Hash.new.compare_by_identity
      @kept = []
      trees.each { |path, tree| index(path, tree) }
      trees.each { |_, tree| @data.merge!(DataNames.in(tree)) } unless @kept.empty?
    end

    # Each place, with its path.
    #: () -> Array[[String, Prism::Node]]
    def places
      passed = probes
      @found.filter_map { |path, node, within, value| [path, node] unless value && (passed.include?(node) || settled?(value, within, Set.new)) }
    end

    private

    # Every def, call, and write of the texts by its name, and each value
    # that is made a proc. A nil value is a proc made in a way that shows none.
    #: (String, Prism::Node) -> void
    def index(path, tree)
      pending = [[tree, tree, nil, tree]] #: Array[[Prism::Node, Prism::Node, Symbol?, Prism::Node]]
      while (row = pending.pop)
        node, within, caller, body = row
        case node
        # A key names what it stands before.
        when Prism::AssocNode then @asked << node.key
        when Prism::DefNode
          within = node
          @defs[node.name] << node
          @bodies[node] = body
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then body = node
        when Prism::SuperNode, Prism::ForwardingSuperNode then @supers << within.name if within.is_a?(Prism::DefNode)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
          @writes[node.name] << [node.value, within]
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then @writes[node.target.name || :""] << [node.value, within]
        when Prism::InstanceVariableTargetNode, Prism::InstanceVariableOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          @writes[node.name || :""] << [nil, within]
        when Prism::SymbolNode, Prism::StringNode
          sent = caller && ClosedWorld::SENDS.include?(caller) && WRITERS.include?(node.unescaped)
          @kept << node if node.is_a?(Prism::SymbolNode) && !@asked.include?(node) && @runs.call(node.unescaped)
          @kept << node if node.is_a?(Prism::StringNode) && node.unescaped.b.scan(NAMED_IN).flatten.any? { |word| @runs.call(word.to_s) }
          @spelled << node.unescaped unless sent || (caller && NAMING.include?(caller))
          @found << [path, node, within, nil] if node.unescaped == "to_proc" && caller && (caller == ALIAS || ClosedWorld::SENDS.include?(caller) || ClosedWorld::METHOD_OBJECTS.include?(caller))
        when Prism::BlockArgumentNode
          held = node.expression
          named = held.is_a?(Prism::SymbolNode) && held.unescaped == "to_proc"
          @found << [path, node, within, named ? nil : held] if held && !(caller && ONE_VALUE.include?(caller))
        when Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          @writes[:"@#{node.is_a?(Prism::CallTargetNode) ? node.name.to_s.delete_suffix("=") : node.read_name}"] << [node.is_a?(Prism::CallOrWriteNode) ? node.value : nil, within]
        when Prism::CallNode then called(path, node, within)
        end
        inner = node.is_a?(Prism::ArgumentsNode) || node.is_a?(Prism::BlockArgumentNode) ? caller : nil
        inner = ALIAS if node.is_a?(Prism::AliasMethodNode)
        inner = node.name if node.is_a?(Prism::CallNode) && !(ONE_VALUE.include?(node.name) && many?(node))
        node.compact_child_nodes.each { pending << [_1, within, inner, body] }
      end
    end

    #: (String, Prism::CallNode, Prism::Node) -> void
    def called(path, node, within)
      @calls[node.name] << [node, within]
      @asked << (_ = node.arguments&.arguments&.first) if ASKED.include?(node.name) && node.arguments
      # `text.encode(xml: :attr)` picks a form of the text.
      if node.name == :encode && (options = node.arguments&.arguments&.last).is_a?(Prism::KeywordHashNode)
        options.elements.each { @asked << _1.value if _1.is_a?(Prism::AssocNode) }
      end
      @probed << node if EXPECTS.include?(node.name)
      arguments = node.arguments&.arguments || []
      name = node.name
      name, arguments = Outline.literal_name(arguments.first)&.then { Literal.symbol(_1) }, arguments.drop(1) if ClosedWorld::SENDS.include?(name)
      case name
      when :to_proc then @found << [path, node, within, node.receiver] if node.receiver
      when nil then @sent << ends(node.arguments&.arguments&.first) unless arguments.empty?
      when :attr_reader then arguments.each { @readers << Literal.symbol(_1.unescaped) if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      when :attr_accessor, :attr_writer, :attr
        arguments.each { |each| (written = Outline.literal_name(each)) ? @writers << :"@#{written}" : @writers << ANY }
      when :instance_variable_set, :const_set
        written = arguments.first
        if written.is_a?(Prism::SymbolNode) || written.is_a?(Prism::StringNode) then @writes[Literal.symbol(written.unescaped)] << [arguments[1], within]
        else @open << name
        end
      end
    end

    # The text that a name put together starts with, and the one it ends with.
    #: (Prism::Node?) -> [String, String]
    def ends(node)
      parts = node.is_a?(Prism::InterpolatedSymbolNode) || node.is_a?(Prism::InterpolatedStringNode) ? node.parts : [] #: Array[Prism::Node]
      [Outline.literal_name(parts.first), Outline.literal_name(parts.last)].map(&:to_s) #: [String, String]
    end

    # Whether an instance_exec passes more than one value.
    #: (Prism::CallNode) -> bool
    def many?(node)
      arguments = node.arguments&.arguments || []
      arguments.size > 1 || arguments.any? { _1.is_a?(Prism::SplatNode) } || !@defs[node.name].empty?
    end

    # Whether the texts show that a value is no name of a method that defines
    # others. Seen holds the slots on the way here: one that only holds itself
    # holds nothing.
    #: (Prism::Node?, Prism::Node, Set[untyped]) -> bool
    def settled?(node, within, seen)
      case node
      when nil, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::LambdaNode, Prism::StringNode, Prism::HashNode then true
      when Prism::SymbolNode then !@runs.call(node.unescaped)
      when Prism::StatementsNode then settled?(node.body.last, within, seen)
      when Prism::ParenthesesNode then settled?(node.body, within, seen)
      when Prism::ElseNode then settled?(node.statements, within, seen)
      when Prism::OrNode then settled?(node.left, within, seen) && settled?(node.right, within, seen)
      # What the left side gives alone is nil or false.
      when Prism::AndNode then settled?(node.right, within, seen)
      when Prism::IfNode then settled?(node.statements, within, seen) && settled?(node.subsequent, within, seen)
      when Prism::UnlessNode then settled?(node.statements, within, seen) && settled?(node.else_clause, within, seen)
      when Prism::CaseNode
        settled?(node.else_clause, within, seen) && node.conditions.all? { _1.is_a?(Prism::WhenNode) && settled?(_1.statements, within, seen) }
      when Prism::LocalVariableReadNode then local?(node.name, within, seen)
      when Prism::InstanceVariableReadNode, Prism::ConstantReadNode then held?(node.name, seen, unwritten: node.is_a?(Prism::InstanceVariableReadNode))
      when Prism::ConstantPathNode then held?(node.name || :"", seen, unwritten: false)
      when Prism::CaseMatchNode
        settled?(node.else_clause, within, seen) && node.conditions.all? { _1.is_a?(Prism::InNode) && settled?(_1.statements, within, seen) }
      # The `ensure` gives its value nowhere, but by a return.
      when Prism::BeginNode
        settled?(node.else_clause || node.statements, within, seen) && rescues(node).all? { settled?(_1.statements, within, seen) }
      when Prism::CallNode then RAISES.include?(node.name) && node.receiver.nil? && !@defs.key?(node.name) || given?(node, within, seen)
      else false
      end
    end

    # Whether every write of an instance variable or a constant, by its name
    # on any object, is settled.
    #: (Symbol, Set[untyped], unwritten: bool) -> bool
    def held?(name, seen, unwritten:)
      return true unless seen.add?(name)
      writer = unwritten ? :instance_variable_set : :const_set
      return false if @open.include?(writer) || WRITERS.any? { @spelled.include?(_1) } || !(@writes.key?(name) || unwritten)

      return false if (@writers.include?(name) || @writers.include?(ANY)) && !set?(name, seen)

      @writes[name].all? { |value, within| value && settled?(value, within, seen) }
    end

    # Whether each call of the writer that a macro made for a variable passes
    # a settled value.
    #: (Symbol, Set[untyped]) -> bool
    def set?(name, seen)
      writer = "#{name.to_s.delete_prefix("@")}="
      return false if @spelled.include?(writer) || @sent.any? { |first, last| writer.start_with?(first) && writer.end_with?(last) }

      @calls[writer.to_sym].all? { |call, within| (value = call.arguments&.arguments&.first) && settled?(value, within, seen) }
    end

    # Whether each binding of a local in its def, or in its text, is settled.
    #: (Symbol, Prism::Node, Set[untyped]) -> bool
    def local?(name, within, seen)
      return true unless seen.add?([name, within])

      pending = [within] #: Array[Prism::Node]
      pending.all? do |node|
        pending.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          node.name != name || settled?(node.value, within, seen)
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
          node.name != name || (within.is_a?(Prism::DefNode) && passed?(within, node, seen))
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockLocalVariableNode, Prism::LocalVariableTargetNode,
             Prism::LocalVariableOperatorWriteNode
          node.name != name
        else true
        end
      end
    end

    # Whether every call of a def by its name passes a settled value for a
    # parameter. A def that a text names, calls with super, or defines as an
    # operator may be called in a way not followed here.
    #: (Prism::DefNode, Prism::Node, Set[untyped]) -> bool
    def passed?(definition, parameter, seen)
      name = definition.name
      return false if @supers.include?(name) || @spelled.include?(name.to_s) || !name.match?(/\A[a-z_]\w*[?!]?\z/i)

      parameters = definition.parameters
      return false if parameters.nil? || !parameters.posts.empty?

      keyword = parameters.keywords.include?(parameter)
      place = [*parameters.requireds, *parameters.optionals].index(parameter)
      return false unless keyword || place
      return false if parameter.is_a?(Prism::OptionalParameterNode) && !settled?(parameter.value, definition, seen)
      return false if parameter.is_a?(Prism::OptionalKeywordParameterNode) && !settled?(parameter.value, definition, seen)

      @calls[name == :initialize ? :new : name].all? do |call, within|
        arguments = call.arguments&.arguments || []
        next false if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        settled?(keyword ? option(arguments.last, parameter) : arguments[place || 0], within, seen)
      end
    end

    # The value that a call passes under a keyword, itself where it is not
    # written out.
    #: (Prism::Node?, Prism::Node) -> Prism::Node?
    def option(last, parameter)
      return unless last.is_a?(Prism::KeywordHashNode)

      name = parameter.is_a?(Prism::RequiredKeywordParameterNode) || parameter.is_a?(Prism::OptionalKeywordParameterNode) ? parameter.name.to_s : ""
      last.elements.each do |each|
        return each unless each.is_a?(Prism::AssocNode) && (key = each.key).is_a?(Prism::SymbolNode)
        return each.value if key.unescaped == name
      end
      nil
    end

    # Whether a call gives a settled value: a proc or a method object made in
    # place, or a reader of the object's own that `attr_reader` made.
    #: (Prism::CallNode, Prism::Node, Set[untyped]) -> bool
    def given?(node, within, seen)
      if RUNS.include?(node.name) && (codes = lambdas(node.receiver, within))
        return codes.all? { settled?(_1.body, within, seen) }
      end
      arguments = node.arguments&.arguments || []
      # `def method` with no parameter answers no `method(:callback)`.
      made = OBJECTS.include?(node.name) && arguments.size == 1 && arguments.first.is_a?(Prism::SymbolNode) && @defs[node.name].all? { _1.parameters.nil? }
      return results?(node, within, seen) if @defs.key?(node.name) && !@defs[node.name].empty? && !made

      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      if CALLABLES.include?(node.name) then node.receiver.nil?
      elsif OBJECTS.include?(node.name) then !arguments.empty?
      elsif node.name == :to_proc then !node.receiver.nil? && settled?(node.receiver, within, seen)
      elsif node.name == :new then node.receiver&.slice&.delete_prefix("::") == "Proc"
      else own && arguments.empty? && node.block.nil? && @readers.include?(node.name) && held?(:"@#{node.name}", seen, unwritten: true)
      end
    end

    # Whether a call on self gives a settled value by every def of its name in
    # the texts: each way out of each of them, a return in a block included. A
    # def of the class or the module around the call has to be one of them,
    # else a method of a library may answer. A name that a text spells may be
    # defined by other means. A method that no text shows, as one of a class
    # below made by a computed name, gives such a symbol only where a text
    # writes it as a value, so one that does holds all of these.
    #: (Prism::CallNode, Prism::Node, Set[untyped]) -> bool
    def results?(node, within, seen)
      name = node.name
      return false if handed?
      return false unless (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && within.is_a?(Prism::DefNode)
      return false if @spelled.include?(name.to_s) || @readers.include?(name) || !name.match?(/\A[a-z_]\w*[?!]?\z/i)
      return false unless @defs[name].any? { @bodies[_1].equal?(@bodies[within]) && _1.receiver.class == within.receiver.class }

      @defs[name].all? do |each|
        next true unless seen.add?(each)

        settled?(each.body, each, seen) && exits(each.body).all? do |exit|
          given = exit.arguments&.arguments || []
          given.size > 1 || settled?(given.first, each, seen)
        end
      end
    end

    # Whether a text writes the symbol of a method that defines others as a
    # value, which a method of no text may give back. A key, the name that a
    # send takes, and what a call takes as plain data (DataNames) are none,
    # unless a text has a method of that call's name. A symbol made of a string
    # or of data is not seen, here or in any other text.
    #: () -> bool
    def handed?
      @kept.any? do |node|
        taken = @data[node]
        taken.nil? || taken.any? { |each| @defs.key?(Literal.symbol(each.delete("=~"))) }
      end
    end

    # The returns that leave a def: not the ones of a lambda or of a def in it.
    #: (Prism::Node?) -> Array[Prism::ReturnNode]
    def exits(node)
      return [] if node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)
      return [node] if node.is_a?(Prism::ReturnNode)

      node.compact_child_nodes.flat_map { exits(_1) }
    end

    #: (Prism::BeginNode) -> Array[Prism::RescueNode]
    def rescues(node)
      found = [node.rescue_clause].compact #: Array[Prism::RescueNode]
      found.each { |each| each.subsequent&.then { found << _1 } }
    end

    # The block arguments that pass on the probe which RSpec hands the block of
    # `expect { |b| lock.with_lock(&b) }.to yield_control`. None where a text
    # defines one of the names on the way.
    #: () -> Set[Prism::Node]
    def probes
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      return found if [:expect, *EXPECTS, *PROBES, *PROBED].any? { @defs.key?(_1) } || [:expect, *PROBES].any? { @spelled.include?(_1.to_s) }

      @probed.each do |call|
        next unless (expect = call.receiver).is_a?(Prism::CallNode) && expect.name == :expect && expect.receiver.nil? && expect.arguments.nil?
        next unless probe?(call.arguments&.arguments || []) && (block = expect.block).is_a?(Prism::BlockNode)

        given = block.parameters
        names = given.is_a?(Prism::BlockParametersNode) ? given.parameters&.requireds || [] : [] #: Array[Prism::Node]
        next unless names.size == 1 && (name = names.first).is_a?(Prism::RequiredParameterNode)

        nodes = [block.body].compact #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        # The name bound again, in any way, may be another value.
        next if nodes.any? { !_1.is_a?(Prism::LocalVariableReadNode) && _1.respond_to?(:name) && !_1.is_a?(Prism::CallNode) && (_ = _1).name == name.name }

        nodes.each { found << _1 if _1.is_a?(Prism::BlockArgumentNode) && (held = _1.expression).is_a?(Prism::LocalVariableReadNode) && held.name == name.name }
      end
      found
    end

    # Whether an expectation is one matcher that hands on a probe.
    #: (Array[Prism::Node]) -> bool
    def probe?(given)
      matcher = given.first
      return false unless given.size == 1 && matcher.is_a?(Prism::CallNode)
      return probe?([matcher.receiver].compact) if PROBED.include?(matcher.name)

      matcher.receiver.nil? && PROBES.include?(matcher.name)
    end

    # The lambdas that a local may hold, where each binding of it is one that
    # no `next` or `return` leaves early with another value, or nil.
    #: (Prism::Node?, Prism::Node) -> Array[Prism::LambdaNode]?
    def lambdas(node, within)
      return unless node.is_a?(Prism::LocalVariableReadNode)

      found = [] #: Array[Prism::LambdaNode]
      pending = [within] #: Array[Prism::Node]
      pending.each do |each|
        pending.concat(each.compact_child_nodes)
        next unless each.is_a?(Prism::LocalVariableWriteNode) && each.name == node.name

        held = each.value
        found << held if held.is_a?(Prism::LambdaNode) && !left?(held.body)
      end
      found if !found.empty? && found.size == GivenNames.bindings(within, node.name)
    end

    #: (Prism::Node?) -> bool
    def left?(node)
      return false if node.nil?

      node.is_a?(Prism::NextNode) || node.is_a?(Prism::ReturnNode) || node.compact_child_nodes.any? { left?(_1) }
    end
  end
end
