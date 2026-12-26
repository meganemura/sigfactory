# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../literal"
require_relative "../scope_bodies"
require_relative "../trees"

module Sigfactory
  # Where code loads records of a model with some of its columns through a
  # relation that the signatures type as one of whole records. `select`
  # with columns gives an untyped value, but that value goes on: a class
  # method of the model runs inside it, so in `Order.select(:status).latest`
  # the `first!` of `def self.latest = first!.id` loads a record whose id
  # is nil, and code that a create or a scoping block runs reads the model
  # in it. A relation given other columns in place is LateChanges'.
  #
  # A value is followed from a constant that names a model, an association
  # by its name, or self on the class, through query methods, scopes, class
  # methods, variables, collections, the parameters and the block of each
  # def that a call may run, and what such a def gives. It is not followed
  # through code that the texts do not hold, such as the members of a Struct
  # or a cache, nor through a lambda's parameters.
  #
  # Pure: the texts and the models in, each model with the first path that
  # does so out. Knows Prism and nothing of Rails' code, files, or Steep.
  class ProjectedScopes
    SELECTS = %i[select reselect from].freeze #: Array[Symbol]

    # The query methods that give the relation on, with its columns.
    KEEPS = (ScopeBodies::RELATION + ScopeBodies::CHAIN + %w[merge extending having group regroup rewhere spawn tap load reload load_async unscope unscoped with with_recursive]).to_set(&:to_sym).freeze #: Set[Symbol]

    # The last names of the classes whose methods a class or a relation has
    # beside those written for it.
    SELVES = %w[Relation AssociationRelation CollectionProxy Class Module Object BasicObject].freeze #: Array[String]

    # The calls that give a query as Arel holds it.
    ARELS = %i[arel arel_table].freeze #: Array[Symbol]

    # A text that may write a method of an object of Arel in place, or hands
    # one of its classes on.
    AREL_CHANGED = /\b(?:class|module)\s+(?:::)?Arel\b|\bArel\b[\w:]*\s*(?:&?\.\s*(?:class_eval|class_exec|module_eval|module_exec|define_method|send|public_send|__send__|instance_eval|instance_exec|tap|then)\b|[,)\]\n])/ #: Regexp

    # What a class or a relation answers without a record of its own query:
    # SQL, names, a value the database counts, or a row it writes.
    WITHOUT_RECORDS = %i[
      arel arel_table to_sql table_name quoted_table_name primary_key quoted_primary_key column_names columns columns_hash klass model name to_s model_name
      connection lease_connection with_connection transaction logger sanitize_sql sanitize_sql_array sanitize_sql_like sanitize_sql_for_conditions sanitize_sql_for_order
      exists? any? none? empty? many? one? count size length sum average minimum maximum calculate pluck pick ids delete_all update_all delete_by insert insert! insert_all insert_all!
      upsert upsert_all human_attribute_name
    ].to_set.freeze #: Set[Symbol]

    # The calls that run code of the model inside the relation: a block, or
    # the callbacks of the record that Active Record makes in its scope.
    MAKES = %i[scoping new build create create! find_or_create_by find_or_create_by! create_or_find_by create_or_find_by! find_or_initialize_by first_or_create first_or_create! first_or_initialize].to_set.freeze #: Set[Symbol]

    # What only a class or a relation of records answers. On a receiver that
    # the texts do not show, one of them may load a record of any model.
    FINDERS = %i[all where first! last! take! find_by find_by! find_or_create_by find_or_create_by! find_or_initialize_by find_each find_in_batches in_batches find_sole_by sole].to_set.freeze #: Set[Symbol]

    SENDS = %i[send public_send __send__ try try!].freeze #: Array[Symbol]

    # The calls that hand a relation to their block, whose receiver's
    # columns it has.
    YIELDS = %i[tap then yield_self in_batches].freeze #: Array[Symbol]

    # What a constant keeps, which every read of it gives.
    ALL_KINDS = [:whole, :chosen, :many].freeze #: Array[kind]

    # What a parameter or a block gets followed: a class or a relation of
    # whole records is not, since another call may give another one.
    KINDS = [:chosen, :many].freeze #: Array[:chosen | :many]

    # The calls that run their block with their receiver as self.
    EVALS = %i[class_eval class_exec module_eval module_exec instance_eval instance_exec].freeze #: Array[Symbol]

    # A stretch of text with locals of its own: a def, a scope, or a body
    # with the rest of its blocks. The models are those self is a class or a
    # relation of there.
    Part = Data.define(
      :path, #: String
      :nodes, #: Array[Prism::Node]
      :body, #: Prism::Node?
      :models #: Set[String]
    )

    # A def, with the class or the module it is written in.
    Written = Data.define(
      :part, #: Part
      :parameters, #: Prism::ParametersNode?
      :owner, #: String?
      :in_module, #: bool
      :on_class #: bool
    )

    # Where a body is written: the classes and modules around it, and the
    # models that a def on self there answers for.
    Place = Data.define(
      :path, #: String
      :nesting, #: Array[String]
      :models, #: Set[String]
      :in_module, #: bool
      :on_class #: bool
    )

    # What a value may be of a model: the class or a relation of whole
    # records, a relation with chosen columns, or a collection that holds
    # one of those.
    # @rbs!
    #   type kind = :whole | :chosen | :many

    # Where one is held: a variable of a part, one that any object may
    # hold, or what a def gives or yields.
    # @rbs!
    #   type key = [kind, Integer | Symbol, Symbol]

    # @rbs @models: Hash[String, Array[String]]
    # @rbs @every: Set[String]
    # @rbs @associations: Hash[String, Set[String]]
    # @rbs @made: Hash[String, Set[Symbol]]
    # @rbs @arel_changed: bool
    # @rbs @tables: Hash[String, String?]
    # @rbs @columns: Set[String]
    # @rbs @above: Hash[String, Set[String]]
    # @rbs @higher: Set[String]
    # @rbs @extended: Set[String]
    # @rbs @attributes: Set[Symbol]
    # @rbs @methods: Hash[Symbol, Array[Part]]
    # @rbs @defs: Hash[Symbol, Array[Written]]
    # @rbs @parts: Array[Part]
    # @rbs @held: Hash[key, Set[String]]
    # @rbs @seen: Hash[kind, Hash[Prism::Node, Set[String]]]
    # @rbs @before: Hash[kind, Hash[Prism::Node, Set[String]]]
    # @rbs @exits: Hash[Integer, Array[Prism::Node]]
    # @rbs @placed: Hash[Prism::ParametersNode, Hash[Prism::Node, Array[[Symbol, Prism::Node]]]]
    # @rbs @reads: Hash[[String, Symbol], bool]
    # @rbs @unread: Set[Symbol]
    # @rbs @direct: Hash[Integer, Set[Prism::Node]]

    # The models with some of whose columns a record may be loaded so, each
    # with the first path that does it.
    # @rbs texts: Hash[String, String]
    # @rbs models: Array[Facts::Model]
    # @rbs scopes: Hash[String, Array[String]] -- the names of each model's scopes
    #: (Hash[String, String], Array[Facts::Model], Hash[String, Array[String]]) -> Hash[String, String]
    def self.found(texts, models, scopes)
      return {} unless texts.each_value.any? { |text| SELECTS.any? { text.include?(_1.name) } }

      new(texts, models, scopes).found
    end

    # @rbs texts: Hash[String, String]
    # @rbs models: Array[Facts::Model]
    # @rbs scopes: Hash[String, Array[String]]
    def initialize(texts, models, scopes) #: void
      above = models.to_h { [_1.name, _1.superclass] }
      # Each model with the classes above it that are models too.
      @models = models.to_h do |model|
        line = [model.name]
        line.each { |name| (up = above[name]) && !line.include?(up) && line << up }
        [model.name, line]
      end
      @every = @models.keys.to_set
      @associations = Hash.new { |all, name| all[name] = Set.new }
      models.each { |model| model.associations.each { |one| (held = one.model) && one.collection && @associations[one.name] << held } }
      @made = scopes.transform_values { |names| names.to_set(&:to_sym) }
      @arel_changed = texts.each_value.any? { _1.scrub.match?(AREL_CHANGED) }
      @tables = models.to_h { [_1.name, _1.table] }
      @columns = models.flat_map { |model| [model.primary_key, *(model.attributes + model.virtual_attributes).map(&:name)].flatten.compact }.to_set
      @above = Hash.new { |all, name| all[name] = Set.new }
      @extended = Set.new
      @attributes = Set.new
      @methods = Hash.new { |all, name| all[name] = [] }
      @defs = Hash.new { |all, name| all[name] = [] }
      @parts = []
      @held = Hash.new { |all, key| all[key] = Set.new }
      @seen = unseen
      @before = unseen
      # What a part and a call say by themselves, asked again in each round.
      @exits = {}
      (@placed = {}).compare_by_identity
      @reads = {}
      @unread = Set.new
      @direct = {}
      trees = texts.transform_values { Trees.parse(_1).value }
      trees.each_value { survey(_1) }
      @higher = above.each_value.map { line(last(_1)) }.reduce(Set.new) { |all, names| all | names }
      trees.each { |path, tree| read(Place.new(path:, nesting: [], models: Set.new, in_module: false, on_class: false), tree) }
    end

    #: () -> Hash[String, String]
    def found
      loop do
        before = @held.each_value.sum(&:size)
        @before = @seen
        @seen = unseen
        @parts.each { hold(_1) }
        break if @held.each_value.sum(&:size) == before && @seen == @before
      end
      rows = {} #: Hash[String, String]
      @parts.each do |part|
        part.nodes.each { |node| projected_by(node, part).each { rows[_1] ||= part.path } if node.is_a?(Prism::CallNode) }
      end
      rows
    end

    private

    # A round reads each node of the app, so a node is found by its identity.
    #: () -> Hash[kind, Hash[Prism::Node, Set[String]]]
    def unseen
      ALL_KINDS.to_h do |kind|
        seen = {} #: Hash[Prism::Node, Set[String]]
        [kind, seen.compare_by_identity]
      end
    end

    # The models whose records the call may load with some of their columns.
    # @rbs node: Prism::CallNode
    # @rbs part: Part
    #: (Prism::CallNode, Part) -> Set[String]
    def projected_by(node, part)
      return Set.new unless node.receiver

      held = projected(node.receiver, part)
      return held if held.empty? || MAKES.include?(node.name)

      names = [node.name]
      if SENDS.include?(node.name)
        return held unless (name = word(given(node).first))

        names << name
      end
      if YIELDS.include?(node.name) && (block = node.block).is_a?(Prism::BlockArgumentNode)
        return held unless (name = word(block.expression))

        names << name
      end
      held.select { |model| names.any? { reads?(model, _1) || (node.block && runs_block?(model, _1)) } }.to_set
    end

    # Whether the model's class method of the name may run the block it is
    # given, in the scope it runs in itself. What the block reaches is not
    # read: it may call anything of the app.
    # @rbs model: String
    # @rbs name: Symbol
    #: (String, Symbol) -> bool
    def runs_block?(model, name)
      answers(model, name).any? { |part| part.nodes.any? { _1.is_a?(Prism::YieldNode) || _1.is_a?(Prism::BlockParameterNode) } }
    end

    # Whether the model's class method or scope of the name may load a
    # record in the scope it runs in, or hand that scope on.
    # @rbs model: String
    # @rbs name: Symbol
    #: (String, Symbol) -> bool
    def reads?(model, name)
      key = [model, name] #: [String, Symbol]
      return @reads.fetch(key) if @reads.key?(key)

      @reads[key] = loads?(model, answers(model, name))
    end

    # Whether one of the parts, or a def of the app that they may run, may
    # load a record of the model. The scope is the thread's, so an object's
    # method that spells the model reads it there as the class method does.
    # @rbs model: String
    # @rbs parts: Array[Part]
    #: (String, Array[Part]) -> bool
    def loads?(model, parts)
      queue = parts.dup
      seen = Set.new.compare_by_identity #: Set[Part]
      queue.each do |part|
        next unless seen.add?(part)

        own = of?(part, model)
        part.nodes.each do |node|
          next unless node.is_a?(Prism::CallNode)
          return true if record?(node, part, model, own)

          queue.concat(answers(model, node.name)) if on?(node.receiver, part, model, own)
          queue.concat(reached(node, part).map(&:part))
        end
      end
      false
    end

    # @rbs node: Prism::CallNode
    # @rbs part: Part
    # @rbs model: String
    # @rbs own: bool -- whether self is the model in the part
    #: (Prism::CallNode, Part, String, bool) -> bool
    def record?(node, part, model, own)
      receiver = node.receiver
      if on?(receiver, part, model, own)
        return false if KEEPS.include?(node.name) || SELECTS.include?(node.name) || WITHOUT_RECORDS.include?(node.name)

        return !made?(model, node.name) && answers(model, node.name).empty?
      end
      return true if receiver && FINDERS.include?(node.name) && !constant?(receiver) && relation(receiver, part).empty?

      given(node).any? { relation(_1, part).include?(model) }
    end

    # Whether the call's receiver may be the model's class or a relation of
    # it.
    # @rbs receiver: Prism::Node?
    # @rbs part: Part
    # @rbs model: String
    # @rbs own: bool
    #: (Prism::Node?, Part, String, bool) -> bool
    def on?(receiver, part, model, own) = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? own : relation(receiver, part).include?(model)

    # Whether self may be the model's class in the part.
    # @rbs part: Part
    # @rbs model: String
    #: (Part, String) -> bool
    def of?(part, model) = @models.fetch(model).any? { part.models.include?(_1) }

    # The class methods and scopes of the name that the model may answer.
    # @rbs model: String
    # @rbs name: Symbol
    #: (String, Symbol) -> Array[Part]
    def answers(model, name)
      written = @methods.fetch(name, [])
      return written if written.empty?

      written.select { of?(_1, model) }
    end

    # Whether the name is a scope of the model that no text writes out, as
    # an enum makes one for each of its values: a where, which reads nothing.
    # @rbs model: String
    # @rbs name: Symbol
    #: (String, Symbol) -> bool
    def made?(model, name) = @models.fetch(model).any? { @made[_1]&.include?(name) } && answers(model, name).empty?

    # The models that the value may be the class, a relation, or a
    # collection of.
    # @rbs node: Prism::Node?
    # @rbs part: Part
    #: (Prism::Node?, Part) -> Set[String]
    def relation(node, part) = value(node, part, :whole)

    # The models that the value may be a relation of with chosen columns.
    # @rbs node: Prism::Node?
    # @rbs part: Part
    #: (Prism::Node?, Part) -> Set[String]
    def projected(node, part) = value(node, part, :chosen)

    # The models of such relations that the value may hold as a collection.
    # @rbs node: Prism::Node?
    # @rbs part: Part
    #: (Prism::Node?, Part) -> Set[String]
    def gathered(node, part) = value(node, part, :many)

    # A round reads each value once: what a variable gains later in the
    # round is read in the next one.
    # @rbs node: Prism::Node?
    # @rbs part: Part
    # @rbs kind: kind
    #: (Prism::Node?, Part, kind) -> Set[String]
    def value(node, part, kind)
      return kind == :whole ? part.models : Set.new if node.nil? || node.is_a?(Prism::SelfNode)

      seen = @seen.fetch(kind)
      known = seen[node]
      return known if known

      # A method that calls itself gives what the rounds before found.
      seen[node] = @before.fetch(kind)[node] || Set.new
      seen[node] = ends(node, part, kind)
    end

    # A branch may give any of its ends, and a body its last statement.
    # @rbs node: Prism::Node
    # @rbs part: Part
    # @rbs kind: kind
    #: (Prism::Node, Part, kind) -> Set[String]
    def ends(node, part, kind)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        (kind == :whole ? named(node) : Set.new) | @held[[kind, :any, last(node.slice).to_sym]]
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode then @held[variable(kind, part, node.name)]
      when Prism::ItLocalVariableReadNode then @held[variable(kind, part, :it)]
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode,
           Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode, Prism::ImplicitNode
        value(node.value, part, kind)
      when Prism::StatementsNode then value(node.body.last || node, part, kind)
      when Prism::ParenthesesNode, Prism::LambdaNode, Prism::BlockNode then node.body ? value(node.body, part, kind) : Set.new
      when Prism::CallNode then called(node, part, kind)
      when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode
        return Set.new unless kind == :many

        union(node.elements.flat_map { |each| (one = each.is_a?(Prism::AssocNode) ? each.value : each) && [projected(one, part), gathered(one, part)] })
      when Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::CaseNode, Prism::WhenNode, Prism::BeginNode, Prism::RescueNode, Prism::OrNode, Prism::AndNode, Prism::ArgumentsNode
        union(node.compact_child_nodes.map { value(_1, part, kind) })
      else Set.new
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs part: Part
    # @rbs kind: kind
    #: (Prism::CallNode, Part, kind) -> Set[String]
    def called(node, part, kind)
      receiver = node.receiver
      # Any call on a collection may give one of its values, or some of them.
      held = kind == :whole ? Set.new : gathered(receiver, part)
      return held unless held.empty?

      if SELECTS.include?(node.name) && !given(node).empty? && !node.block.is_a?(Prism::BlockNode)
        return value(receiver, part, kind) if beside_all?(node, part)

        from = kind == :many ? Set.new : relation(receiver, part) | projected(receiver, part)
        # No other object takes columns so but a form's builder, which
        # answers no class method of a model.
        return from.empty? && receiver && kind != :many ? @every : from
      end
      if KEEPS.include?(node.name)
        held = value(receiver, part, kind)
        return node.name == :merge && kind == :chosen ? union([held, *given(node).map { projected(_1, part) }]) : held
      end
      return value(node.block, part, kind) if YIELDS.include?(node.name) && node.block.is_a?(Prism::BlockNode)
      return value(receiver, part, kind) if node.name == :call && receiver

      from = relation(receiver, part)
      ends = from.select { |model| (kind == :whole && made?(model, node.name)) || answers(model, node.name).any? { !handed_out(_1, kind).empty? } }.to_set
      if kind == :whole
        return ends if receiver.nil?

        return ends | @associations.fetch(node.name.name, Set.new)
      end
      ends |= projected(receiver, part).select { |model| made?(model, node.name) || answers(model, node.name).any? { !handed_out(_1, :whole).empty? } } if kind == :chosen
      ends |= relation(receiver, part) | projected(receiver, part) if kind == :chosen && @unread.include?(node.name)
      ends |= @held[[kind, :any, :"@#{node.name}"]] if @attributes.include?(node.name)
      union([ends, *reached(node, part).map { @held[[kind, _1.part.object_id, :gives]] }])
    end

    # Whether the call gives columns beside every one of the model's own, as
    # `select(arel_table[Arel.star], votes.as("vote"))` does. An `as` that
    # takes the name of a column of some model may hide it, and a `*` with no
    # table may give a joined table's. The name goes into the SQL as it is,
    # and so does SQL in a string, which may name more columns; only a query
    # of its own stands in brackets.
    # @rbs node: Prism::CallNode
    # @rbs part: Part
    #: (Prism::CallNode, Part) -> bool
    def beside_all?(node, part)
      return false if node.name == :from || @methods.key?(:arel_table)

      all, others = given(node).partition { every_column?(_1, node.receiver, part) }
      !all.empty? && others.all? do |one|
        one.is_a?(Prism::CallNode) && one.name == :as && query?(one.receiver) && (name = word(given(one).first)) && name.name.match?(/\A\w+\z/) && !@columns.include?(name.name)
      end
    end

    # Whether the node is a relation's query, or whether one finds a row.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def query?(node)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :exists
      node.is_a?(Prism::CallNode) && node.name == :arel
    end

    # @rbs argument: Prism::Node
    # @rbs receiver: Prism::Node?
    # @rbs part: Part
    #: (Prism::Node, Prism::Node?, Part) -> bool
    def every_column?(argument, receiver, part)
      own = receiver.nil? || receiver.is_a?(Prism::SelfNode)
      if argument.is_a?(Prism::StringNode)
        models = own ? part.models : relation(receiver, part)
        return !models.empty? && models.all? { argument.unescaped == "#{@tables[_1]}.*" }
      end
      return false unless own && argument.is_a?(Prism::CallNode) && argument.name == :[] && given(argument).map(&:slice) == ["Arel.star"]

      table = argument.receiver
      table.is_a?(Prism::CallNode) && table.name == :arel_table && (table.receiver.nil? || table.receiver.is_a?(Prism::SelfNode))
    end

    # What the def or the scope gives: its last statement, or what a next or
    # a return hands out.
    # @rbs part: Part
    # @rbs kind: kind
    #: (Part, kind) -> Set[String]
    def handed_out(part, kind)
      exits = @exits[part.object_id] ||= [part.body, *part.nodes.filter_map { _1.arguments if _1.is_a?(Prism::NextNode) || _1.is_a?(Prism::ReturnNode) }].compact
      union(exits.map { value(_1, part, kind) })
    end

    # @rbs sets: Array[Set[String]]
    #: (Array[Set[String]]) -> Set[String]
    def union(sets) = sets.reduce(Set.new) { |all, each| each.empty? ? all : all | each }

    # A variable that is no local is one by its name, whichever object holds
    # it: a controller's is read in its concerns and its views.
    # @rbs kind: kind
    # @rbs part: Part
    # @rbs name: Symbol
    #: (kind, Part, Symbol) -> key
    def variable(kind, part, name) = [kind, name.start_with?("@", "$") ? :any : part.object_id, name]

    # Adds what the part gives, what its variables hold, and what its calls
    # hand to a parameter or a block. A parameter holds only relations with
    # chosen columns: what else a call gives it stays unknown, which stands
    # for every model.
    # @rbs part: Part
    #: (Part) -> void
    def hold(part)
      KINDS.each { add([_1, part.object_id, :gives], handed_out(part, _1)) } if part.body
      part.nodes.each do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode
          add(variable(:whole, part, node.name), relation(node.value, part))
          KINDS.each { add(variable(_1, part, node.name), value(node.value, part, _1)) }
        when Prism::ConstantWriteNode then ALL_KINDS.each { add([_1, :any, node.name], value(node.value, part, _1)) }
        when Prism::MultiWriteNode
          node.lefts.each { |one| add(variable(:chosen, part, one.name), gathered(node.value, part)) if one.is_a?(Prism::LocalVariableTargetNode) || one.is_a?(Prism::InstanceVariableTargetNode) }
        when Prism::YieldNode
          (node.arguments&.arguments || []).each { |one| KINDS.each { add([_1, part.object_id, :yields], value(one, part, _1)) } }
        when Prism::CallNode
          hand(node, part)
          KINDS.each { |kind| given(node).first(1).each { add([kind, :any, :"@#{node.name.name.chomp("=")}"], value(_1, part, kind)) } } if node.attribute_write?
          names = yielded(node)
          next if names.empty?

          defs = reached(node, part)
          names.each do |name|
            add(variable(:chosen, part, name), projected(node.receiver, part)) if YIELDS.include?(node.name)
            KINDS.each do |kind|
              add(variable(kind, part, name), gathered(node.receiver, part))
              defs.each { add(variable(kind, part, name), @held[[kind, _1.part.object_id, :yields]]) }
            end
          end
        end
      end
    end

    # @rbs key: key
    # @rbs models: Set[String]
    #: (key, Set[String]) -> void
    def add(key, models)
      @held[key].merge(models) unless models.empty?
    end

    # The parameters of the block written at the call.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Symbol]
    def yielded(node)
      return [] unless (block = node.block).is_a?(Prism::BlockNode)

      case (written = block.parameters)
      when Prism::NumberedParametersNode then (1..written.maximum).map { :"_#{_1}" }
      when Prism::ItParametersNode then [:it]
      when Prism::BlockParametersNode then written.parameters&.requireds.to_a.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) }
      else []
      end
    end

    # Gives each argument to the parameter it reaches in every def the call
    # may run.
    # @rbs node: Prism::CallNode
    # @rbs part: Part
    #: (Prism::CallNode, Part) -> void
    def hand(node, part)
      return if given(node).empty?

      reached(node, part).each do |one|
        next unless (written = one.parameters)

        calls = {} #: Hash[Prism::Node, Array[[Symbol, Prism::Node]]]
        placed = @placed[written] ||= calls.compare_by_identity
        (placed[node] ||= taken(written, given(node))).each do |name, argument|
          KINDS.each { add(variable(_1, one.part, name), value(argument, part, _1)) }
        end
        # What no parameter names is in the collection of the rest.
        [written.rest, written.keyword_rest].each do |rest|
          next unless (rest.is_a?(Prism::RestParameterNode) || rest.is_a?(Prism::KeywordRestParameterNode)) && (name = rest.name)

          given(node).each { |argument| [projected(argument, part), gathered(argument, part)].each { add(variable(:many, one.part, name), _1) } }
        end
      end
    end

    # Each parameter with an argument it may take. A splat, or an optional
    # parameter before a required one, ends what the place of an argument
    # tells, so each argument goes to each parameter there.
    # @rbs written: Prism::ParametersNode
    # @rbs arguments: Array[Prism::Node]
    #: (Prism::ParametersNode, Array[Prism::Node]) -> Array[[Symbol, Prism::Node]]
    def taken(written, arguments)
      placed = [*written.requireds, *written.optionals, *written.posts].map { _1.name if _1.is_a?(Prism::RequiredParameterNode) || _1.is_a?(Prism::OptionalParameterNode) }
      anywhere = arguments.any?(Prism::SplatNode) || (!written.optionals.empty? && !written.posts.empty?)
      keywords = written.keywords.map(&:name)
      arguments.each_with_index.flat_map do |argument, index|
        if argument.is_a?(Prism::KeywordHashNode) && !(keywords.empty? && written.keyword_rest.nil?)
          argument.elements.filter_map { |each| (name = word(each.key)) && keywords.include?(name) ? [name, each.value] : nil if each.is_a?(Prism::AssocNode) }
        else (anywhere ? placed : [placed[index]]).compact.map { [_1, argument] }
        end
      end
    end

    # The defs that the call may run: on a class, its own and those above
    # it, and anywhere else each one of the name.
    # @rbs node: Prism::CallNode
    # @rbs part: Part
    #: (Prism::CallNode, Part) -> Array[Written]
    def reached(node, part)
      defs = @defs.fetch(node.name == :new ? :initialize : node.name, [])
      receiver = node.receiver
      return defs if defs.empty?
      if receiver.nil? || receiver.is_a?(Prism::SelfNode)
        return by_class?(node, part) ? defs.select { _1.on_class || _1.in_module || SELVES.include?(_1.owner || "Object") } : defs
      end

      # A module may be mixed into an object of Arel, but what it keeps for itself is not.
      return defs.select { _1.in_module && !_1.on_class } if !@arel_changed && arel?(receiver)

      if constant?(receiver)
        above = line(last(receiver.slice))
        return defs.select { |one| one.in_module || (one.on_class != (node.name == :new) && above.include?(one.owner || "")) }
      end
      relation(receiver, part).empty? && projected(receiver, part).empty? ? defs : defs.select { _1.on_class || _1.in_module }
    end

    # Whether self at the call is the model's class or a relation of it: in
    # a scope or a class method, outside each block, which may run on
    # another object.
    # @rbs node: Prism::CallNode
    # @rbs part: Part
    #: (Prism::CallNode, Part) -> bool
    def by_class?(node, part)
      return false if part.models.empty? || !(body = part.body)

      nodes = (@direct[part.object_id] ||= begin
        found = [body] #: Array[Prism::Node]
        found.each { found.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) || _1.is_a?(Prism::DefNode) }
        Set.new.compare_by_identity.merge(found)
      end)
      nodes.include?(node)
    end

    # Whether the value is a part of a query as Arel holds it:
    # `arel_table[:id]`, `votes.arel.as("vote")`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def arel?(node)
      return false unless node.is_a?(Prism::CallNode)

      (ARELS.include?(node.name) && node.arguments.nil?) || (!YIELDS.include?(node.name) && !SENDS.include?(node.name) && arel?(node.receiver))
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def given(node) = node.arguments&.arguments || []

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # What a literal symbol or string says.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def word(node) = (Literal.symbol(node.unescaped) if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode))

    # The models that the constant may name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Set[String]
    def named(node)
      path = node.slice.delete_prefix("::")
      @every.select { _1 == path || _1.end_with?("::#{path}") }.to_set
    end

    # @rbs path: String
    #: (String) -> String
    def last(path) = path.split("::").last || path

    # The class of the name with the ones above it that the texts write, by
    # the last part of each name.
    # @rbs name: String
    #: (String) -> Set[String]
    def line(name)
      found = [name]
      found.each { |each| found.concat(@above.fetch(each, Set.new).to_a - found) }
      found.to_set
    end

    # Notes the class each class text names above it, the modules that code
    # extends something with, and the names of the attributes.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> void
    def survey(tree)
      nodes = [tree]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode
          @above[last(node.constant_path.slice)] << last(node.superclass.slice) if node.superclass
        when Prism::CallNode
          if node.name == :extend then given(node).each { @extended << last(_1.slice) }
          elsif node.name.name.include?("attr") then @attributes.merge(given(node).filter_map { word(_1) })
          end
        end
      end
    end

    # Reads a body into parts: its defs and scopes, and the rest of it.
    # @rbs place: Place
    # @rbs node: Prism::Node?
    #: (Place, Prism::Node?) -> void
    def read(place, node)
      return unless node

      nodes = [] #: Array[Prism::Node]
      @parts << Part.new(path: place.path, nodes:, body: nil, models: place.models)
      node.compact_child_nodes.each { walk(place, _1, nodes) }
    end

    # @rbs place: Place
    # @rbs node: Prism::Node
    # @rbs nodes: Array[Prism::Node]
    #: (Place, Prism::Node, Array[Prism::Node]) -> void
    def walk(place, node, nodes)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        nesting = [*place.nesting, node.constant_path.slice.delete_prefix("::")]
        name = nesting.join("::")
        in_module = node.is_a?(Prism::ModuleNode)
        # A module and a class above the models, such as ApplicationRecord,
        # may give their methods to any model.
        models = if @every.include?(name) then Set[name]
                 else in_module || @higher.include?(last(name)) ? @every : Set.new
                 end
        return read(Place.new(path: place.path, nesting:, models:, in_module:, on_class: in_module && last(name) == "ClassMethods"), node.body)
      when Prism::SingletonClassNode then return read(place.with(on_class: true), node.body)
      when Prism::DefNode then return define(place, node)
      when Prism::CallNode
        first, last = given(node)
        block = node.block if node.block.is_a?(Prism::BlockNode)
        if node.name == :scope && (name = word(first))
          body = last if last.is_a?(Prism::LambdaNode)
          # lambda { }, proc { }, and Proc.new { }.
          body = last.block if last.is_a?(Prism::CallNode) && last.block.is_a?(Prism::BlockNode)
          if body.is_a?(Prism::LambdaNode) || body.is_a?(Prism::BlockNode)
            @parts << (part = Part.new(path: place.path, nodes: inside(body), body: body.body, models: place.models))
            @methods[name] << part
            return
          end
          # What a scope of another form gives is not read, so it may choose.
          @unread << name
        end
        return read(place.with(on_class: true), block.body) if node.name == :class_methods && block
        if EVALS.include?(node.name) && block
          on = node.receiver
          return read(place.with(models: on && constant?(on) ? named(on) : @every), block.body)
        end
      end
      nodes << node
      node.compact_child_nodes.each { walk(place, _1, nodes) }
    end

    # @rbs place: Place
    # @rbs node: Prism::DefNode
    #: (Place, Prism::DefNode) -> void
    def define(place, node)
      on = node.receiver
      # A module keeps a def on self for itself, and gives its other ones to
      # the class that extends itself with it.
      models = if on && !on.is_a?(Prism::SelfNode) then named(on)
               elsif place.on_class then place.models
               elsif place.in_module then on.nil? && @extended.include?(last(place.nesting.last || "")) ? place.models : Set.new
               else on ? place.models : Set.new
               end
      @parts << (part = Part.new(path: place.path, nodes: inside(node), body: node.body, models:))
      @methods[node.name] << part unless models.empty?
      @defs[node.name] << Written.new(part:, parameters: node.parameters, owner: place.nesting.last && last(place.nesting.last), in_module: place.in_module, on_class: place.on_class || !on.nil?)
    end

    # The nodes of a def or a scope, with those of its blocks.
    # @rbs part: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def inside(part)
      found = part.compact_child_nodes
      found.each { found.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::DefNode) }
      found
    end
  end
end
