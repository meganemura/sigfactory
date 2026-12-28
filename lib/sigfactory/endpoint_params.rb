# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "outline"
require_relative "trees"

module Sigfactory
  # Where a Ruby text writes the params of a Grape endpoint, or hands the
  # params object to code that may. Grape converts the params after the
  # before filters and right before the endpoint's block, so a type of
  # `params[:key]` stands where no code between that and the read writes
  # the key.
  #
  # It lists the reads that hand back a value or a new object and takes
  # every other use of `params` for a write, since the ways to write a Hash
  # have no end: `params.itself`, `params.tap`, and `other = params` give
  # the same object. A write that names its key in the text counts for that
  # key alone.
  #
  # Knows Prism and nothing of Grape's objects or files: a text and lines
  # in, keys out. Endpoints asks it inside the app about the code that an
  # endpoint runs, and Workspace about every other text of the app.
  class EndpointParams
    # The key of a write whose text names none: it may be any.
    ANY = "*" #: String

    # The calls on params that change nothing and give a value it holds, a
    # new object, or true or false. HashWithIndifferentAccess#to_hash and
    # #dup copy it. A value it holds may be a Hash of its own, whose keys
    # have no type here.
    READS = %i[
      [] fetch dig values_at slice except key? has_key? include? member? keys size length count
      empty? any? none? blank? present? to_h to_hash dup inspect to_s to_json as_json == !=
      select filter reject map flat_map filter_map to_a sort_by sum merge compact transform_values
    ].freeze #: Array[Symbol]

    # The calls that name in their first argument the one key they write.
    KEY_WRITES = %i[[]= store delete].freeze #: Array[Symbol]

    # The calls that change a Hash in place, Active Support's included. What
    # a computed send gives is a record more often than params, so there
    # only these count: `owner.public_send(name).create!` writes no Hash.
    CHANGES = (KEY_WRITES + %i[
      default= update replace clear shift tap compare_by_identity merge! deep_merge! reverse_merge! with_defaults! reverse_update
      select! filter! reject! keep_if delete_if compact! compact_blank! slice! except! extract!
      transform_keys! transform_values! deep_transform_keys! deep_transform_values! stringify_keys! symbolize_keys! deep_stringify_keys! deep_symbolize_keys!
    ]).freeze #: Array[Symbol]

    # The statements of a Grape API whose block is an endpoint's own.
    ROUTES = %i[get post put patch delete head options route].freeze #: Array[Symbol]

    # The names in a text that lead to the params object when a call is
    # handed one: `delegate :params`, `send(:params)`, `method("params")`,
    # and `instance_variable_get(:@params)`.
    NAMES = %w[params @params].freeze #: Array[String]

    # The calls that take such a name for a key, for the name of a param,
    # or for a reader or a column of the object's own, and call no method by
    # it on an endpoint.
    KEYED = %i[
      [] []= fetch dig key? has_key? slice except store delete require permit expect requires optional group
      attr_reader attr_writer attr_accessor serialize attribute store store_accessor validates
      string text json jsonb hstore column add_column change_column change_column_default change_column_null remove_column rename_column
    ].freeze #: Array[Symbol]

    # The calls of a test that name a method it stubs or a value of its own.
    STUBS = %i[let let! subject receive have_received].freeze #: Array[Symbol]

    # The calls that run a literal block with another object as self.
    AS_ANOTHER = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec].freeze #: Array[Symbol]

    # The calls that run a string as code, those that call a method by a
    # name, and those that reach a variable by one.
    EVALS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]
    SENDS = %i[send __send__ public_send method public_method].freeze #: Array[Symbol]
    BY_NAME = %i[instance_variable_get instance_variable_set].freeze #: Array[Symbol]

    # A string of code that may reach the params.
    CODE = /params|@request\b|@env\b|instance_variable_/ #: Regexp

    # A text with none of these words reaches no params, whoever holds them.
    WORDS = /params|eval|instance_variable_|send|method|extend/ #: Regexp

    # The variables Grape::Endpoint and Grape::Request keep params in.
    VARIABLES = %i[@params @request @env].freeze #: Array[Symbol]

    # @rbs @text: String
    # @rbs @root: Prism::Node?
    # @rbs @opening: Hash[Integer, Array[Prism::Node]]?
    # @rbs @routes: Set[Integer]?
    # @rbs @writes: Hash[Integer, Hash[String, Integer]]

    # @rbs text: String
    #: (String) -> void
    def initialize(text)
      @text = text
      @writes = {}
    end

    # The keys written in the def or the blocks that open on the line, with
    # the line of each write. A text that Ruby refuses, or a line with no
    # code that opens there, may write any key.
    # @rbs line: Integer
    #: (Integer) -> Hash[String, Integer]
    def writes(line)
      @writes[line] ||= begin
        opened = opening[line] || []
        found = opened.map do |node|
          keys = EndpointParams.found(node) { |receiver, _| receiver.nil? || receiver.is_a?(Prism::SelfNode) }
          EndpointParams.nodes(node).each { |inner| EndpointParams.any(keys, inner) if EndpointParams.changes_self?(inner, node) }
          keys
        end
        found.empty? ? { ANY => line } : found.reduce { |all, keys| all.merge(keys) { |_, one, other| [one, other].min } }
      end
    end

    # The keys the text writes on the params of another object, as
    # `endpoint.params[:id] = 1` does: a service, an entity, or a
    # subscriber that was handed the endpoint or its request. bare says
    # whether a `params` with no receiver may be an endpoint's too: in a
    # service that delegates it or wraps the endpoint, and in a module mixed
    # into Grape::Endpoint. It is not in a class whose own body defines
    # params. In a block that instance_eval runs, it always may.
    # @rbs bare: bool
    # readers holds the last names of the modules that define params, or
    # that the caller does not know: one that extends an object gives it
    # another params. In a test, a stub names the params of what it stubs.
    # @rbs test: bool
    # @rbs readers: ^(String) -> bool
    # @rbs fresh: bool
    #: (bare: bool, ?test: bool, ?fresh: bool, ?readers: ^(String) -> bool) -> Hash[String, Integer]
    def writes_on_others(bare:, test: false, fresh: false, readers: ->(_) { true })
      tree = @text.match?(WORDS) || Outline.hides_name?(@text) ? root : nil
      return {} unless tree

      all = EndpointParams.nodes(tree)
      own = all.select { |node| node.is_a?(Prism::ClassNode) && EndpointParams.reader?(node) }.flat_map { EndpointParams.nodes(_1) }.to_set.compare_by_identity
      evaluated = all.select { |node| node.is_a?(Prism::CallNode) && AS_ANOTHER.include?(node.name) }.flat_map { EndpointParams.nodes(_1) }.to_set.compare_by_identity
      stubbed = test && !@text.include?("any_instance") ? STUBS : [] #: Array[Symbol]
      found = EndpointParams.found(tree, apart: stubbed) do |receiver, node|
        next true if receiver && !receiver.is_a?(Prism::SelfNode)
        # `params do` declares them.
        next false if node.is_a?(Prism::CallNode) && node.block

        evaluated.include?(node) || (bare && !own.include?(node))
      end
      # A nested scope may inherit a different Module from a library.
      top = fresh && tree.is_a?(Prism::ProgramNode) ? tree.statements.body : [] #: Array[Prism::Node]
      all.each do |node|
        next unless EndpointParams.reaches?(node, readers)
        next if top.include?(node) && EndpointParams.empty_extension?(node)

        EndpointParams.any(found, node)
      end
      found
    end

    # Notes that a node may write any key, at the first such line.
    # @rbs keys: Hash[String, Integer]
    # @rbs node: Prism::Node
    #: (Hash[String, Integer], Prism::Node) -> void
    def self.any(keys, node)
      line = node.location.start_line
      keys[ANY] = [keys.fetch(ANY, line), line].min
    end

    # The modules of the text that define params, by their last names.
    #: () -> Array[String]
    def readers
      tree = @text.include?("params") || Outline.hides_name?(@text) ? root : nil
      return [] unless tree

      EndpointParams.nodes(tree).filter_map { _1.name.to_s if _1.is_a?(Prism::ModuleNode) && EndpointParams.reader?(_1) }
    end

    # The modules of the text, by their last names.
    #: () -> Array[String]
    def modules
      tree = @text.include?("module") ? root : nil
      tree ? EndpointParams.nodes(tree).filter_map { _1.name.to_s if _1.is_a?(Prism::ModuleNode) } : []
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.empty_extension?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :extend && !node.block

      given = node.arguments&.arguments || []
      argument = given.first
      return false unless given.size == 1 && argument.is_a?(Prism::CallNode) && argument.name == :new && !argument.arguments && !argument.block

      owner = argument.receiver
      owner.is_a?(Prism::ConstantReadNode) && owner.name == :Module
    end

    # Whether code outside an endpoint may reach the params of one in a way
    # that names no params: a string it runs, a variable or a method it
    # names with a value, or another params for one object. What a computed
    # send gives counts where it is written in place; most of them read a
    # record.
    # @rbs node: Prism::Node
    # @rbs readers: ^(String) -> bool
    #: (Prism::Node, ^(String) -> bool) -> bool
    def self.reaches?(node, readers)
      case node
      when Prism::DefNode then node.name == :params && !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode)
      when Prism::SingletonClassNode then !node.expression.is_a?(Prism::SelfNode) && nodes(node).any? { _1.is_a?(Prism::DefNode) && _1.name == :params }
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        computed?(node.receiver)
      when Prism::CallNode
        given = node.arguments&.arguments || []
        other = node.receiver && !node.receiver.is_a?(Prism::SelfNode)
        return coded?(given.first) if EVALS.include?(node.name) && given.any?
        return !spelled?(given.first) if BY_NAME.include?(node.name) && other
        return given.any? { !_1.is_a?(Prism::ConstantReadNode) && !_1.is_a?(Prism::ConstantPathNode) || readers.call(_1.name.to_s) } if node.name == :extend && other && !constant?(node.receiver)

        computed?(node.receiver) && CHANGES.include?(node.name)
      else false
      end
    end

    # Whether code that runs on an endpoint may write its params in a way
    # that names no params, or give it another params.
    # @rbs node: Prism::Node
    # @rbs opened: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def self.changes_self?(node, opened)
      case node
      when Prism::DefNode then node.name == :params && !node.equal?(opened)
      when Prism::SingletonClassNode then true
      when Prism::CallNode
        return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

        given = node.arguments&.arguments || []
        return given.any? if EVALS.include?(node.name)
        return !spelled?(given.first) if BY_NAME.include?(node.name)

        computed?(node) || node.name == :singleton_class || (node.name == :extend && given.any?) || (node.name == :binding && given.empty?)
      else false
      end
    end

    # Whether a string that code runs may reach the params: one that says
    # so, or one that the text does not give.
    # @rbs code: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.coded?(code)
      case code
      when Prism::StringNode, Prism::InterpolatedStringNode then code.slice.match?(CODE) || Outline.code(code).to_s.match?(CODE)
      else true
      end
    end

    # Whether a node calls a method by a name that the text does not give.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.computed?(node)
      return false unless node.is_a?(Prism::CallNode) && SENDS.include?(node.name)

      first = node.arguments&.arguments&.first
      !first.nil? && !spelled?(first)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.spelled?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # Whether the line opens the literal block of a route, and nothing else:
    # a block handed as `&block` can run on another object too.
    # @rbs line: Integer
    #: (Integer) -> bool
    def route?(line)
      routes.include?(line) && opening.fetch(line).one?
    end

    # A signature for declared covers every call in the route. Give it
    # only for direct reads of fresh copies. A copy kept in a variable
    # could be changed independently of params.
    # @rbs line: Integer
    #: (Integer) -> bool
    def declared_reads?(line)
      block = opening.fetch(line, []).first
      return false unless block && route?(line)

      nodes = EndpointParams.nodes(block).filter_map { _1 if _1.is_a?(Prism::CallNode) }
      calls = nodes.select { _1.name == :declared }
      return false if calls.empty?

      reads = nodes.filter_map { _1.receiver if _1.name == :[] }
      calls.all? do |call|
        given = call.arguments&.arguments || []
        input = given.first
        reads.include?(call) && !call.receiver && !call.block && given.size == 1 &&
          input.is_a?(Prism::CallNode) && !input.receiver && !input.block && EndpointParams.params?(input)
      end
    end

    # The writes in a node, of the reads of params that the block takes,
    # given the receiver and the read.
    # @rbs node: Prism::Node
    # apart are the calls whose name of the params counts for nothing.
    # @rbs apart: Array[Symbol]
    # @rbs &takes: (Prism::Node?, Prism::Node) -> boolish
    #: (Prism::Node, ?apart: Array[Symbol]) { (Prism::Node?, Prism::Node) -> boolish } -> Hash[String, Integer]
    def self.found(node, apart: [], &takes)
      keys = {} #: Hash[String, Integer]
      all = nodes(node)
      read = all.filter_map { _1.arguments if _1.is_a?(Prism::CallNode) && copies?(_1) }
      all.each do |parent|
        line = parent.location.start_line
        case parent
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
          keys[ANY] ||= line if VARIABLES.include?(parent.name) && takes.call(nil, parent)
        end
        keys[ANY] ||= line if names?(parent) && !(parent.is_a?(Prism::CallNode) && apart.include?(parent.name))
        parent.compact_child_nodes.each do |child|
          next unless params?(child) && takes.call(child.is_a?(Prism::CallNode) ? child.receiver : nil, child) && read.none? { _1.equal?(parent) }

          key = written(parent, child)
          keys[key] ||= line if key
        end
      end
      keys
    end

    # The key a use of params writes, ANY where it may write any, nil for a
    # read.
    # @rbs parent: Prism::Node
    # @rbs child: Prism::Node
    #: (Prism::Node, Prism::Node) -> String?
    def self.written(parent, child)
      case parent
      when Prism::CallNode
        return ANY unless child.equal?(parent.receiver)
        return nil if READS.include?(parent.name)

        KEY_WRITES.include?(parent.name) ? key(parent.arguments) : ANY
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        child.equal?(parent.receiver) ? key(parent.arguments) : ANY
      else ANY
      end
    end

    # Whether a call only reads the params it takes as an argument: Grape's
    # `declared(params)`, and the two classes whose new copies a Hash.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.copies?(call)
      return call.name == :declared if call.receiver.nil?

      call.name == :new && call.receiver.slice.match?(/\A(?:::)?(?:ActionController::Parameters|ActiveSupport::HashWithIndifferentAccess)\z/)
    end

    # @rbs arguments: Prism::ArgumentsNode?
    #: (Prism::ArgumentsNode?) -> String
    def self.key(arguments)
      first = arguments&.arguments&.first
      first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : ANY
    end

    # Whether a node reads the params object: a call of params, or the
    # variable an endpoint of Grape 2 keeps it in.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.params?(node)
      case node
      when Prism::CallNode then node.name == :params && node.arguments.nil?
      when Prism::InstanceVariableReadNode then node.name == :@params
      else false
      end
    end

    # Whether a node hands on the name of the params: as an argument, in a
    # list, as `&:params`, or as a value.
    # @rbs parent: Prism::Node
    #: (Prism::Node) -> bool
    def self.names?(parent)
      # `"params".to_sym` gives the name on.
      on = parent.receiver if parent.is_a?(Prism::CallNode)
      return true if (on.is_a?(Prism::SymbolNode) || on.is_a?(Prism::StringNode)) && NAMES.include?(on.unescaped)
      return false if parent.is_a?(Prism::CallNode) && KEYED.include?(parent.name)

      held = parent.is_a?(Prism::CallNode) ? parent.arguments&.arguments : (parent.compact_child_nodes unless parent.is_a?(Prism::ArgumentsNode))
      held = [parent.value] if parent.is_a?(Prism::AssocNode)
      (held || []).any? { |node| (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && NAMES.include?(node.unescaped) }
    end

    # Whether the body of the class or module defines params itself.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    #: (Prism::ClassNode | Prism::ModuleNode) -> bool
    def self.reader?(node)
      (node.body&.compact_child_nodes || []).any? do |statement|
        case statement
        when Prism::DefNode then statement.name == :params && statement.receiver.nil?
        when Prism::CallNode then %i[attr_reader attr_accessor].include?(statement.name) && (statement.arguments&.arguments || []).any? { _1.is_a?(Prism::SymbolNode) && _1.unescaped == "params" }
        end
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.nodes(node)
      found = [node] #: Array[Prism::Node]
      found.each { |inner| found.concat(inner.compact_child_nodes) }
      found
    end

    private

    # The lines that open the literal block of a statement of a route.
    #: () -> Set[Integer]
    def routes
      @routes ||= begin
        tree = root
        found = Set[] #: Set[Integer]
        none = [] #: Array[Prism::Node]
        (tree ? EndpointParams.nodes(tree) : none).each do |node|
          next unless node.is_a?(Prism::CallNode) && node.receiver.nil? && ROUTES.include?(node.name)

          block = node.block
          found << block.location.start_line if block.is_a?(Prism::BlockNode)
        end
        found
      end
    end

    #: () -> Prism::Node?
    def root
      return @root if defined?(@root)

      parsed = Trees.parse(@text)
      @root = parsed.success? ? parsed.value : nil
    end

    # The outermost defs and blocks that open on each line.
    #: () -> Hash[Integer, Array[Prism::Node]]
    def opening
      @opening ||= begin
        found = Hash.new { |held, line| held[line] = [] } #: Hash[Integer, Array[Prism::Node]]
        within = [] #: Array[[Prism::Node?, Array[Integer]]]
        none = [] #: Array[Integer]
        within << [root, none]
        within.each do |node, above|
          next unless node

          if node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
            line = node.location.start_line
            found[line] << node unless above.include?(line)
            above += [line]
          end
          node.compact_child_nodes.each { within << [_1, above] }
        end
        found.to_h
      end
    end
  end
end
