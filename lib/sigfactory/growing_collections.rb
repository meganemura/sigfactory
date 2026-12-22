# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Which variables of a class hold an array or a hash that the class made
  # itself, whatever is stored in it later, and which methods the checker may
  # read with such a variable as `::Array[untyped]` or `::Hash[untyped,
  # untyped]`. A store changes what a collection holds and never its class,
  # so its count is an Integer and its elements are untyped.
  # Pure: the defs of one class in, names and defs out. CollectionFlow says
  # which collections change; this file only gives back the methods whose
  # every use of one is on the lists below, so a use that no list names
  # keeps the hold.
  class GrowingCollections
    # The calls on such a collection that give back the collection itself.
    ITSELF = %i[itself tap freeze push append << prepend unshift insert concat replace fill keep_if delete_if map! collect!
                select! filter! reject! sort! sort_by! reverse! rotate! shuffle! clear update merge! store].freeze #: Array[Symbol]

    # Those that give it back where they take a block, and an enumerator
    # where they take none.
    WALKS = %i[each each_index reverse_each each_pair each_key each_value each_with_index each_entry].freeze #: Array[Symbol]

    # The calls that give an element, or a new collection of elements, so
    # untyped or a collection of untyped.
    ELEMENTS = %i[[] at first last dig fetch sample shift pop delete delete_at slice slice! find detect select filter reject
                  sort sort_by uniq compact reverse take take_while drop drop_while dup clone values_at flatten rotate shuffle
                  keys values key min max min_by max_by except].freeze #: Array[Symbol]

    # Those of the above that give a hash's pairs, which RBS types as two
    # elements and no more, so a store into one makes its type wrong.
    PAIRS = %i[first find detect sort sort_by take take_while drop drop_while shift min max min_by max_by uniq].freeze #: Array[Symbol]

    # The calls that give a value nothing can be stored in. They end every
    # chain, since their type reads no element.
    SCALARS = %i[count size length empty? any? none? all? one? include? member? key? has_key? value? has_value? join
                 index find_index rindex ! nil? == !=].freeze #: Array[Symbol]

    # What a number, a text, or a bool answers with another one. Any other
    # call on a scalar may make a new list, as `split` and `times` do.
    PLAIN = %i[+ - * / % < > <= >= <=> +@ -@ to_s to_i to_f to_sym zero? positive? negative? even? odd? abs strip
               upcase downcase capitalize].freeze #: Array[Symbol]

    # The calls whose block is given elements, or an index, and nothing else.
    GIVES = (WALKS + SCALARS + %i[map collect flat_map collect_concat filter_map select filter reject find detect find_all partition
                                  sort_by min_by max_by sum group_by to_h uniq take_while drop_while each_slice each_cons
                                  delete_if keep_if map! collect! select! filter! reject! sort_by! transform_values
                                  to_set index_by] - %i[join ! nil? == != empty? size length include? member?]).uniq.freeze #: Array[Symbol]

    # The two types a collection keeps, by the literal it starts as.
    ARRAY = "::Array[untyped]" #: String
    HASH = "::Hash[untyped, untyped]" #: String

    # @rbs @methods: Array[Assigned::Def]
    # @rbs @open: Set[String]
    # @rbs @nodes: Hash[Assigned::Def, Array[Prism::Node]]
    # @rbs @changing: Array[Symbol]
    # @rbs @named: Set[String]
    # @rbs @hashes: Set[String]
    # @rbs @roots: Set[String]

    # What a related class has to know: the variables that some write here
    # gives another value than a collection it makes, and as `name()` the
    # methods called on self, whose parameters this class fills too.
    attr_reader :others #: Set[String]

    # @rbs methods: Array[Assigned::Def]
    # @rbs foreign: Set[String] -- variables a related class or a module writes otherwise
    # @rbs changing: Array[Symbol] -- the calls that may change their receiver or hand it out
    # @rbs named: Set[String] -- the methods some text names as a value, which anyone may call
    #: (Array[Assigned::Def], changing: Array[Symbol], named: Set[String], ?foreign: Set[String]) -> void
    def initialize(methods, changing:, named:, foreign: Set.new)
      @methods = methods
      @changing = changing
      @named = named
      @nodes = methods.to_h { [_1, below(_1.node)] }
      @open = Set.new
      @hashes = Set.new
      @roots = Set.new
      @others = Set.new
      settle(foreign)
    end

    # Whether every use the def makes of the changed collections is one the
    # lists name, so the types the checker gives it hold after any store.
    # @rbs entry: Assigned::Def
    # @rbs unsafe: Set[String] -- the names of changed collections the def uses
    #: (Assigned::Def, Set[String]) -> bool
    def reads_only?(entry, unsafe)
      fn = entry.node.name
      return false unless unsafe.all? { open?(_1) }

      nodes = @nodes.fetch(entry)
      return false if literal_handed_on?(entry, nodes)

      # With every store in the def on a collection itself, nothing here
      # stores in a value it holds, so such a value may be any that no chain
      # made. A store in an element may land in one the def also has by name.
      rooted = nodes.all? { |node| (stored = store(node)).nil? || root?(fn, stored.first) }
      nodes.none? do |node|
        case node
        when Prism::CallNode
          # A store is let go only into an open collection or an element of
          # one. The type of anything else may name what it held before.
          (@changing.include?(node.name) && !stored_in?(fn, node.receiver)) || !handed?(fn, node.arguments, rooted) ||
            (node.block.is_a?(Prism::BlockArgumentNode) && !handed?(fn, node.block, rooted))
        when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::YieldNode, Prism::SuperNode, Prism::SplatNode
          !handed?(fn, node, rooted)
        when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::CallOrWriteNode,
             Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          !stored_in?(fn, node.receiver)
        else false
        end
      end
    end

    # The type of each write that gives an open instance variable a
    # collection, by the write's place. A line that writes one variable an
    # array and a hash settles neither.
    #: () -> Hash[[String, Integer, String], String?]
    def writes
      found = {} #: Hash[[String, Integer, String], String?]
      @nodes.each do |entry, nodes|
        nodes.each do |node|
          next unless node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode)
          next unless @open.include?(node.name.to_s) && (type = literal(node.value))

          place = [entry.path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
          found[place] = found.key?(place) && found[place] != type ? nil : type
        end
      end
      found
    end

    private

    #: (Prism::Node) -> Array[Prism::Node]
    def below(root)
      nodes = [root] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end

    # A name is open when every value it may take is a collection the class
    # makes, an element of one, or another open name. Taken as open first and
    # dropped until nothing changes, so two names that write each other stand.
    # @rbs foreign: Set[String]
    #: (Set[String]) -> void
    def settle(foreign)
      values = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[Symbol, Prism::Node?]]]
      given = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[Symbol, Prism::CallNode]]]
      closed = Set.new #: Set[String]
      @nodes.each do |entry, nodes|
        fn = entry.node.name
        calls = nodes.filter_map { |node| [node.block, node] if node.is_a?(Prism::CallNode) }.to_h #: Hash[Prism::Node?, Prism::CallNode]
        nodes.each do |node|
          case node
          when Prism::LocalVariableWriteNode then values["#{fn}:#{node.name}"] << [fn, node.value]
          when Prism::InstanceVariableWriteNode then values[node.name.to_s] << [fn, node.value]
          when Prism::InstanceVariableOrWriteNode
            # `@xs ||= [1]` gives its value the literal's own type.
            empty?(node.value) ? values[node.name.to_s] << [fn, node.value] : closed << node.name.to_s
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            closed << node.name.to_s
          when Prism::LocalVariableTargetNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode,
               Prism::LocalVariableOperatorWriteNode
            closed << "#{fn}:#{node.name}"
          when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
               Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode, Prism::RestParameterNode,
               Prism::KeywordRestParameterNode, Prism::BlockParameterNode
            # Each block below takes its own plain parameters back out.
            closed << "#{fn}:#{node.name}" if node.name && !plain_block(calls, nodes, node) && !filled_here?(entry, node, foreign)
          when Prism::BlockNode
            next unless (call = calls[node])

            block_names(node).each { given["#{fn}:#{_1}"] << [fn, call] }
          when Prism::LambdaNode
            %i[_1 _2 _3 _4 _5 _6 _7 _8 _9 it].each { closed << "#{fn}:#{_1}" }
          end
        end
        # A binding or a string run in the def may write any local of it.
        next unless nodes.any? { _1.is_a?(Prism::CallNode) && FRAMED.include?(_1.name) }

        nodes.each { closed << "#{fn}:#{_1.name}" if _1.is_a?(Prism::LocalVariableWriteNode) }
      end
      # A write is known by its line, so of two on one line neither is.
      writes = @nodes.flat_map { |entry, nodes| nodes.filter_map { |node| ivar_write(entry, node) } } #: Array[[String, Integer, String]]
      writes.tally.each { |(_, _, name), count| closed << name if count > 1 }
      @nodes.each { |entry, nodes| parameters(entry, nodes, foreign, values, closed) }
      @methods.each { values[_1.node.name.to_s].concat(results(_1)) }
      @roots = values.reject { |name, _| given.key?(name) }.select { |_, all| all.all? { |_, value| literal(value) } }.keys.to_set
      @open = (values.keys | given.keys | @methods.map { _1.node.name.to_s }).to_set - closed - foreign
      loop do
        size = @hashes.size
        values.each { |name, all| @hashes << name if all.any? { |fn, value| hash_in?(fn, value) } }
        given.each { |name, all| @hashes << name if all.any? { |fn, call| hash_in?(fn, call.arguments) || (call.name == :tap && hash_in?(fn, call.receiver)) } }
        break if @hashes.size == size
      end
      loop do
        size = @open.size
        @open.select! do |name|
          values[name].all? { |fn, value| value.nil? || value?(name, fn, value) } && given[name].all? { |fn, call| gives?(fn, call) }
        end
        break if @open.size == size
      end
      @others = ((values.keys.to_set | closed) - @open).select { _1.start_with?("@") }.to_set
      @nodes.each do |entry, nodes|
        nodes.each do |node|
          case node
          when Prism::CallNode then @others << "#{node.name}()" if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          when Prism::SuperNode, Prism::ForwardingSuperNode then @others << "#{entry.node.name}()"
          end
        end
      end
    end

    # @rbs entry: Assigned::Def
    # @rbs node: Prism::Node
    #: (Assigned::Def, Prism::Node) -> [String, Integer, String]?
    def ivar_write(entry, node)
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
           Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        [entry.path, node.location.start_line, node.name.to_s]
      end
    end

    FRAMED = %i[binding eval instance_eval class_eval module_eval instance_exec send __send__ public_send method public_method].freeze #: Array[Symbol]

    # Whether only calls the class itself writes on self give a parameter
    # its value: a required one of a private method that no text names.
    # @rbs entry: Assigned::Def
    # @rbs param: Prism::Node
    # @rbs foreign: Set[String]
    #: (Assigned::Def, Prism::Node, Set[String]) -> bool
    def filled_here?(entry, param, foreign)
      name = entry.node.name.to_s
      return false unless entry.visibility == :private && entry.node.name != :initialize && !entry.node.receiver
      return false if @named.include?(name) || @named.include?(CollectionFlow::ANY_NAME) || foreign.include?("#{name}()")
      return false if @methods.count { _1.node.name == entry.node.name } != 1

      entry.node.parameters&.requireds&.any? { _1.equal?(param) } || false
    end

    # The values the class's own calls give the parameters above. A call
    # whose arguments do not line up with them closes them all.
    # @rbs entry: Assigned::Def
    # @rbs nodes: Array[Prism::Node]
    # @rbs foreign: Set[String]
    # @rbs values: Hash[String, Array[[Symbol, Prism::Node?]]]
    # @rbs closed: Set[String]
    #: (Assigned::Def, Array[Prism::Node], Set[String], Hash[String, Array[[Symbol, Prism::Node?]]], Set[String]) -> void
    def parameters(entry, nodes, foreign, values, closed)
      nodes.each do |node|
        if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
          entry.node.parameters&.requireds&.each { closed << "#{entry.node.name}:#{_1.name}" if _1.is_a?(Prism::RequiredParameterNode) }
        end
        next unless node.is_a?(Prism::CallNode) && (callee = @methods.find { _1.node.name == node.name })

        required = callee.node.parameters&.requireds&.grep(Prism::RequiredParameterNode) || [] #: Array[Prism::RequiredParameterNode]
        required.select! { filled_here?(callee, _1, foreign) }
        next if required.empty?

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        params = callee.node.parameters
        whole = (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && given.size == required.size && params &&
                params.compact_child_nodes.all?(Prism::RequiredParameterNode) &&
                given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        required.each_with_index do |param, index|
          whole ? values["#{node.name}:#{param.name}"] << [entry.node.name, given[index]] : closed << "#{node.name}:#{param.name}"
        end
      end
    end

    # What a def ends with, and what each return gives.
    # @rbs entry: Assigned::Def
    #: (Assigned::Def) -> Array[[Symbol, Prism::Node?]]
    def results(entry)
      returns = @nodes.fetch(entry).filter_map do |node|
        next unless node.is_a?(Prism::ReturnNode)

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        given.size > 1 ? node : given.first
      end
      [entry.node.body, *returns].map { [entry.node.name, _1] }
    end

    # The values an expression may give, through its branches. One that gives
    # nil or a scalar holds nothing, so it is left out.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def outcomes(node)
      case node
      when nil, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode then []
      when Prism::ParenthesesNode, Prism::ElseNode then outcomes(node.is_a?(Prism::ElseNode) ? node.statements : node.body)
      when Prism::StatementsNode then outcomes(node.body.last)
      when Prism::IfNode then outcomes(node.statements) + outcomes(node.subsequent)
      when Prism::UnlessNode then outcomes(node.statements) + outcomes(node.else_clause)
      when Prism::CaseNode then node.conditions.flat_map { _1.is_a?(Prism::WhenNode) ? outcomes(_1.statements) : [_1] } + outcomes(node.else_clause)
      when Prism::AndNode, Prism::OrNode then outcomes(node.left) + outcomes(node.right)
      when Prism::BeginNode
        rescues = [] #: Array[Prism::RescueNode]
        clause = node.rescue_clause
        while clause
          rescues << clause
          clause = clause.subsequent
        end
        (node.else_clause ? outcomes(node.else_clause) : outcomes(node.statements)) + rescues.flat_map { outcomes(_1.statements) }
      # Each return is read on its own.
      when Prism::ReturnNode then (node.arguments&.arguments&.size || 0) > 1 ? [node] : []
      else [node]
      end
    end

    # Whether a parameter is one that a block's call gives, and not one of a
    # def, a lambda, or a parameter with a default.
    # @rbs calls: Hash[Prism::Node?, Prism::CallNode]
    # @rbs nodes: Array[Prism::Node]
    # @rbs param: Prism::Node
    #: (Hash[Prism::Node?, Prism::CallNode], Array[Prism::Node], Prism::Node) -> bool
    def plain_block(calls, nodes, param)
      return false unless param.is_a?(Prism::RequiredParameterNode)

      nodes.any? { |node| node.is_a?(Prism::BlockNode) && calls.key?(node) && names_in(node.parameters).any? { _1.equal?(param) } }
    end

    # @rbs name: String
    # @rbs fn: Symbol
    # @rbs value: Prism::Node
    #: (String, Symbol, Prism::Node) -> bool
    def value?(name, fn, value)
      # A local keeps the type of its literal, so only an empty one is
      # untyped inside. An instance variable is read by the type written.
      return true if name.start_with?("@") && literal(value)

      outcomes(value).all? { empty?(_1) || %i[itself element scalar].include?(kind(fn, _1)) }
    end

    # Whether the block of a call is given only elements of an open name.
    # @rbs fn: Symbol
    # @rbs call: Prism::CallNode
    #: (Symbol, Prism::CallNode) -> bool
    def gives?(fn, call)
      from = kind(fn, call.receiver)
      return false unless from == :itself || from == :element
      return false if hash_in?(fn, call.receiver) && !splits_pairs?(call)

      GIVES.include?(call.name) || call.name == :tap || (%i[inject reduce].include?(call.name) && !call.arguments) || collects?(call)
    end

    # Whether the block of a call on a hash takes each pair apart, as
    # `|key, value|` does. A block with one name holds the pair itself.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def splits_pairs?(call)
      return true if %i[each_key each_value transform_values tap].include?(call.name)
      return false if %i[each_slice each_cons inject reduce].include?(call.name)

      block = call.block
      params = block.parameters if block.is_a?(Prism::BlockNode)
      return true if params.nil?
      return params.maximum > 1 && !%i[each_with_index each_with_object].include?(call.name) if params.is_a?(Prism::NumberedParametersNode)
      return false unless params.is_a?(Prism::BlockParametersNode)

      requireds = params.parameters&.requireds || [] #: Array[Prism::Node]
      requireds.first.is_a?(Prism::MultiTargetNode) || (requireds.size > 1 && !%i[each_with_index each_with_object].include?(call.name))
    end

    # `each_with_object([])`, whose object is untyped inside as the literal is.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def collects?(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::Node]
      call.name == :each_with_object && arguments.one? && arguments.all? { empty?(_1) }
    end

    # What a chain of calls that starts at an open name gives: the collection
    # itself, an element or a collection of elements, a scalar, or a value the
    # chain made, whose type may say what it holds. nil starts elsewhere.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> Symbol?
    def kind(fn, node)
      case node
      when Prism::LocalVariableReadNode then @open.include?("#{fn}:#{node.name}") ? :itself : nil
      when Prism::ItLocalVariableReadNode then @open.include?("#{fn}:it") ? :itself : nil
      when Prism::InstanceVariableReadNode then @open.include?(node.name.to_s) ? :itself : nil
      when Prism::InstanceVariableOrWriteNode then @open.include?(node.name.to_s) ? :itself : nil
      when Prism::InstanceVariableWriteNode, Prism::LocalVariableWriteNode
        name = node.is_a?(Prism::LocalVariableWriteNode) ? "#{fn}:#{node.name}" : node.name.to_s
        @open.include?(name) && (literal(node.value).nil? || empty?(node.value)) ? :itself : nil
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? kind(fn, body.body.first) : nil
      when Prism::CallNode
        return gives_open?(node) ? :itself : nil if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

        from = kind(fn, node.receiver) or return
        return :scalar if SCALARS.include?(node.name)
        return :made if from == :made
        return PLAIN.include?(node.name) && !node.block ? :scalar : :made if from == :scalar
        return from if ITSELF.include?(node.name) || (WALKS.include?(node.name) && node.block)

        return :made if PAIRS.include?(node.name) && hash_in?(fn, node.receiver)

        ELEMENTS.include?(node.name) || (%i[inject reduce].include?(node.name) && !node.arguments) || collects?(node) ? :element : :made
      end
    end

    # Whether an expression names a hash literal, or a name that may hold one.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> bool
    def hash_in?(fn, node)
      return false unless node

      below(node).any? do |part|
        case part
        when Prism::HashNode then true
        when Prism::LocalVariableReadNode then @hashes.include?("#{fn}:#{part.name}")
        when Prism::ItLocalVariableReadNode then @hashes.include?("#{fn}:it")
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableWriteNode then @hashes.include?(part.name.to_s)
        when Prism::CallNode
          (part.receiver.nil? || part.receiver.is_a?(Prism::SelfNode)) && (@hashes.include?(part.name.to_s) || @hashes.include?("@#{part.name}"))
        else false
        end
      end
    end

    # The calls that give one object methods of its own, or run a block or a
    # string in which a def does.
    OWN = %i[extend singleton_class define_singleton_method instance_eval instance_exec].freeze #: Array[Symbol]

    # The classes a literal array or hash runs the methods of.
    ABOVE = %w[Array Hash Object BasicObject].freeze #: Array[String]

    # Whether some code may give a collection a method of its own: `def
    # xs.count`, `class << xs`, `xs.extend(Loud)`. Such an object answers
    # count with anything, whoever holds it, so with one of these no
    # collection's own answers are known. Only code whose object is a class
    # by the text, or self where self is no collection, is passed over: a
    # constant may name a collection as a local may.
    # @rbs roots: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.own_methods?(roots)
      nodes = roots.dup
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      classes = nodes.filter_map { |node| node.constant_path.slice[/\w+\z/] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) }.to_set
      nodes.each do |node|
        case node
        when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
             Prism::ConstantPathTargetNode then classes.delete(node.name.to_s)
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode then classes.delete(node.target.name.to_s)
        end
      end
      return true if nodes.any? { |node| (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && OWN.any? { |name| name.name == node.unescaped } }

      roots.any? { |root| gives_own?(root, true, classes) }
    end

    # @rbs node: Prism::Node
    # @rbs plain: bool -- whether self is no collection here
    # @rbs classes: Set[String] -- the constants the texts make a class or a module
    #: (Prism::Node, bool, Set[String]) -> bool
    def self.gives_own?(node, plain, classes)
      inside = plain
      case node
      when Prism::ClassNode then inside = !ABOVE.include?(node.constant_path.slice[/\w+\z/])
        # The body runs with the class as self, and its defs with an
        # instance, so only a def asks which class it is.
        return node.compact_child_nodes.any? { gives_own_body?(_1, inside, classes) }
      when Prism::ModuleNode then return node.compact_child_nodes.any? { gives_own_body?(_1, false, classes) }
      when Prism::SingletonClassNode
        return true unless class?(node.expression, plain, classes)

        inside = true
      when Prism::DefNode
        return true if node.receiver && !class?(node.receiver, plain, classes)

        inside = true if node.receiver
      when Prism::CallNode
        return true if node.name == :extend_object
        return true if OWN.include?(node.name) && !class?(node.receiver, plain, classes)
      end
      node.compact_child_nodes.any? { gives_own?(_1, inside, classes) }
    end

    # The statements of a class's or a module's body, where self is the
    # class, and the defs in it, where self is an instance.
    # @rbs node: Prism::Node
    # @rbs instance: bool -- whether an instance is no collection
    # @rbs classes: Set[String]
    #: (Prism::Node, bool, Set[String]) -> bool
    def self.gives_own_body?(node, instance, classes)
      case node
      when Prism::DefNode
        return node.compact_child_nodes.any? { gives_own?(_1, instance, classes) } unless node.receiver

        !class?(node.receiver, true, classes) || node.compact_child_nodes.any? { gives_own?(_1, true, classes) }
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then gives_own?(node, true, classes)
      when Prism::BlockNode then gives_own?(node, instance, classes)
      when Prism::CallNode
        (OWN.include?(node.name) && !class?(node.receiver, true, classes)) || node.name == :extend_object ||
          node.compact_child_nodes.any? { gives_own_body?(_1, instance, classes) }
      else node.compact_child_nodes.any? { gives_own_body?(_1, instance, classes) }
      end
    end

    # @rbs node: Prism::Node?
    # @rbs plain: bool
    # @rbs classes: Set[String]
    #: (Prism::Node?, bool, Set[String]) -> bool
    def self.class?(node, plain, classes)
      case node
      when nil, Prism::SelfNode then plain
      when Prism::ConstantReadNode, Prism::ConstantPathNode then classes.include?(node.slice[/\w+\z/].to_s)
      else false
      end
    end

    # Whether a name CollectionFlow follows is open, a reader that Ruby made
    # for an open variable included.
    # @rbs name: String
    #: (String) -> bool
    def open?(name) = @open.include?(name) || (@open.include?("@#{name}") && @methods.none? { _1.node.name.to_s == name })

    # Whether a call on self gives an open collection back.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def gives_open?(call)
      defined = @methods.any? { _1.node.name == call.name }
      return @open.include?(call.name.to_s) if defined

      !call.arguments && !call.block && @open.include?("@#{call.name}")
    end

    # What a store changes, in an array of one, or nil for any other node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> [Prism::Node?]?
    def store(node)
      case node
      when Prism::CallNode then [node.receiver] if @changing.include?(node.name)
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::CallOrWriteNode,
           Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then [node.receiver]
      end
    end

    # Whether an expression names a collection that a literal of this class
    # made, and no element of one: every value of the name is a literal.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> bool
    def root?(fn, node)
      name = case node
             when Prism::LocalVariableReadNode then "#{fn}:#{node.name}"
             when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode then node.name.to_s
             when Prism::ParenthesesNode
               body = node.body
               return body.is_a?(Prism::StatementsNode) && body.body.one? && root?(fn, body.body.first)
             when Prism::CallNode
               return %i[<< push append].include?(node.name) && root?(fn, node.receiver) if node.receiver
               return false if @methods.any? { _1.node.name == node.name }

               "@#{node.name}"
             end
      name ? @open.include?(name) && @roots.include?(name) : false
    end

    # Whether a part of an argument or an element is a value a chain made:
    # what takes it may store in it by the type the chain gave.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> bool
    def made_within?(fn, node)
      return false unless node

      case kind(fn, node)
      when :made then true
      when nil then node.compact_child_nodes.any? { made_within?(fn, _1) }
      else false
      end
    end

    # Whether a store lands in an open collection or in an element of one.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> bool
    def stored_in?(fn, node) = %i[itself element].include?(kind(fn, node))

    # Whether what takes these values can store in none of them against its
    # type: each is an open collection, an element, or a plain value.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    # @rbs rooted: bool -- whether the def stores only in collections themselves
    #: (Symbol, Prism::Node?, bool) -> bool
    def handed?(fn, node, rooted)
      return true unless node
      return node.compact_child_nodes.none? { made_within?(fn, _1) } if rooted

      node.compact_child_nodes.all? { plain?(fn, _1) }
    end

    # Whether a local is read here and nowhere else in its def: whatever is
    # stored in its value later, no type of the def speaks of it.
    # @rbs fn: Symbol
    # @rbs node: Prism::LocalVariableReadNode
    #: (Symbol, Prism::LocalVariableReadNode) -> bool
    def read_once?(fn, node)
      @nodes.all? do |entry, nodes|
        entry.node.name != fn || nodes.count { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == node.name } <= 1
      end
    end

    # @rbs fn: Symbol
    # @rbs node: Prism::Node
    #: (Symbol, Prism::Node) -> bool
    def plain?(fn, node)
      case node
      when Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode, Prism::StringNode,
           Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode,
           Prism::LambdaNode, Prism::RangeNode, Prism::RegularExpressionNode then true
      when Prism::ArgumentsNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::BlockArgumentNode, Prism::SplatNode, Prism::AssocSplatNode
        node.compact_child_nodes.all? { plain?(fn, _1) }
      when Prism::ParenthesesNode, Prism::IfNode, Prism::AndNode, Prism::OrNode
        outcomes(node).all? { _1.equal?(node) ? false : plain?(fn, _1) }
      when Prism::LocalVariableReadNode then stored_in?(fn, node) || read_once?(fn, node)
      else empty?(node) || %i[itself element scalar].include?(kind(fn, node))
      end
    end

    # Whether a literal that holds something is more than written down: its
    # value where it stands has the literal's own type, `(@xs = [1]).first`.
    # initialize gives its last value to nobody.
    # @rbs entry: Assigned::Def
    # @rbs nodes: Array[Prism::Node]
    #: (Assigned::Def, Array[Prism::Node]) -> bool
    def literal_handed_on?(entry, nodes)
      filled = nodes.select { _1.is_a?(Prism::InstanceVariableWriteNode) && @open.include?(_1.name.to_s) && !empty?(_1.value) && literal(_1.value) }
      return false if filled.empty?

      dropped = nodes.flat_map { |node| node.is_a?(Prism::StatementsNode) ? node.body[..-2] || [] : [] } #: Array[Prism::Node?]
      body = entry.node.body
      dropped << body.body.last if entry.node.name == :initialize && body.is_a?(Prism::StatementsNode)
      filled.any? { |write| dropped.none? { _1.equal?(write) } }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def literal(node)
      case node
      when Prism::ArrayNode then ARRAY
      when Prism::HashNode then HASH
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def empty?(node) = (node.is_a?(Prism::ArrayNode) || node.is_a?(Prism::HashNode)) && node.elements.empty?

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Array[Symbol]
    def block_names(block)
      params = block.parameters
      return %i[_1 _2 _3 _4 _5 _6 _7 _8 _9] if params.is_a?(Prism::NumberedParametersNode)
      return [:it] if params.is_a?(Prism::ItParametersNode)

      names_in(params).map(&:name)
    end

    # The plain names of a block's parameters, those of `(k, v)` included.
    # @rbs params: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::RequiredParameterNode]
    def names_in(params)
      return [] unless params.is_a?(Prism::BlockParametersNode)

      below(params).filter_map { |node| node if node.is_a?(Prism::RequiredParameterNode) }
    end
  end
end
