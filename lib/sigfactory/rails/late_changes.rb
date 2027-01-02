# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "form_writes"
require_relative "grouped_scopes"
require_relative "../literal"
require_relative "../outline"
require_relative "../redefined"
require_relative "../registry"
require_relative "../trees"

module Sigfactory
  # The calls that may give a column or an association of a model another
  # type while the app runs, as `Order.enum(:placed_at, { a: 0 })` in a
  # method does. Rails' own macros are only a part of them, since a gem adds
  # its own. So a call on a model counts where it spells the name, unless it
  # is one that is known to read, to write, or to query. On a value whose
  # class the text does not show, the macros of Rails count, and the app's
  # own methods that hand a name on to one, since any object takes a name.
  # Pure: texts and the names in, places out. It does not say which of the
  # calls the boot ran, whose work the facts hold: the caller leaves those
  # out.
  class LateChanges
    # Active Record's macros, and Active Model's, that give a name another
    # type or another reader.
    MACROS = %i[
      attribute decorate_attributes define_attribute define_default_attribute define_attribute_method define_attribute_methods alias_attribute
      enum serialize store store_accessor composed_of normalizes encrypts delegated_type
      belongs_to has_one has_many has_and_belongs_to_many has_one_attached has_many_attached has_rich_text has_secure_password has_secure_token
      accepts_nested_attributes_for
    ].to_set.freeze #: Set[Symbol]

    # What a class of Active Record answers with no effect on what a reader
    # gives, beside the query methods of the registry.
    HARMLESS = %i[
      all async_average async_count async_count_by_sql async_find_by_sql async_ids async_maximum async_minimum async_pick async_pluck async_sum
      annotate arel_table attribute_method? attribute_names column_for_attribute column_names connected_to connection connection_pool count_by_sql
      create_after_unfurling! create_and_upload! create_before_direct_upload! build_after_unfurling
      create_or_find_by create_or_find_by! decrement_counter delete delete_all destroy destroy_all distinct excluding extending fifth
      find_by_sql find_each find_in_batches find_signed! find_sole_by forty_two fourth from has_attribute? having human_attribute_name ids in_batches in_order_of
      increment_counter insert insert! insert_all insert_all! instance_method instance_methods instantiate is_a? kind_of? lock logger method_defined? model_name
      name optimizer_hints primary_key public_instance_method public_method_defined? readonly references reflect_on_all_associations reflect_on_association
      reflections regroup reorder reselect reset_counters respond_to? sanitize_sql sanitize_sql_array sanitize_sql_for_assignment
      sanitize_sql_for_conditions sanitize_sql_for_order sanitize_sql_like scoping second strict_loading suppress table_name third
      touch_all transaction type_for_attribute unscope unscoped update update! update_all update_counters upsert upsert_all validators_on
      with with_recursive without
    ].to_set.merge(Registry::BY_NAME.keys.map(&:to_sym)).freeze #: Set[Symbol]

    # The calls that Redefined and ClosedWorld read, which give a method
    # another body and leave the column as it is.
    READ_ELSEWHERE = (Redefined::NAMED_DEFINERS + ClosedWorld::MIXERS - MACROS.to_a).to_set.freeze #: Set[Symbol]

    # The hashes that say how a class reads each of its columns, and the
    # reads that leave one as it is. The writers read the columns of
    # another table, or leave some out.
    STATE = %i[attribute_types columns_hash attribute_aliases defined_enums _default_attributes _reflections].to_set.freeze #: Set[Symbol]
    READS = %i[[] key? has_key? include? member? fetch keys values values_at slice except to_h to_a size length count empty? any? all? none? each each_pair each_key each_value map
               flat_map filter_map select filter reject find detect sort_by group_by to_json dig nil? == != inspect freeze frozen? is_a? hash].to_set.freeze #: Set[Symbol]
    STATE_WRITERS = %i[table_name= ignored_columns= only_columns= attribute_types= columns_hash= attribute_aliases= defined_enums= _default_attributes= _reflections=].to_set.freeze #: Set[Symbol]

    # What gives a model another default scope, which may group its relation
    # or extend it with a module, and the name such a change is noted by.
    SCOPE_WRITERS = %i[default_scope default_scopes default_scopes= default_scope_override=].to_set.freeze #: Set[Symbol]
    DEFAULT_SCOPE = "a default scope" #: String

    # What gives a relation other columns in place. The relation keeps its
    # type, so each record that it gives after that is one of the model to a
    # signature, and holds nil or another value under the name of a column.
    # No text shows which objects are the same relation, so the name counts
    # wherever a text spells it. `merge!` is a name of a Hash too, so it
    # counts where it takes a relation of other columns, or a hash of them.
    PROJECTS = %i[reselect! _select! select_values= from! from_clause=].to_set.freeze #: Set[Symbol]

    # The keys that merge! takes in place of a relation, and refuses others.
    MERGED_KEYS = %w[
      annotate create_with distinct eager_load extending from group having includes joins left_outer_joins limit lock offset optimizer_hints order preload
      readonly references reordering reverse_order select skip_query_cache strict_loading unscope where with
    ].to_set.freeze #: Set[String]

    # What a record keeps the values of its readers in: its columns and its
    # associations. A write there passes the casts of the one and the checks
    # of the other by, so the reader gives whatever was put in.
    COLUMN_STATE = "@attributes" #: String
    ASSOCIATION_STATE = %w[@association_cache @target].freeze #: Array[String]
    # The calls that put a value there with no check. `target=` is a name an
    # app gives a method too, so it counts on an association alone.
    COLUMN_WRITERS = %i[write_cast_value init_with init_with_attributes].to_set.freeze #: Set[Symbol]
    ASSOCIATION_WRITERS = %i[association_instance_set inversed_from inversed_from_queries add_to_target].to_set.freeze #: Set[Symbol]
    # What gives the list itself that a has_many keeps its records in.
    KEPT_LISTS = %i[target load_target records].to_set.freeze #: Set[Symbol]
    LIST_WRITERS = %i[<< push append prepend unshift insert concat replace []= fill map! collect!].to_set.freeze #: Set[Symbol]
    # The calls that run a block or a text with an object as self.
    ON_OBJECTS = %i[instance_eval instance_exec].to_set.freeze #: Set[Symbol]
    # The calls of Ruby's own whose block keeps the self around it.
    SAME_SELF = %i[tap then each map each_with_index].to_set.freeze #: Set[Symbol]

    # Calls that give a constant another value or take it away.
    CONSTANT_CALLS = %i[const_set remove_const].freeze #: Array[Symbol]
    # Calls whose block has rows of a table to name, not a class.
    TABLES = %i[create_table change_table create_join_table].freeze #: Array[Symbol]
    # The blocks of a concern that run on each class that includes it.
    CONCERN = %i[included prepended extended inherited class_methods].freeze #: Array[Symbol]
    METHOD_DEFINERS = %i[define_method define_singleton_method].freeze #: Array[Symbol]


    # What self is at a place. on holds the models that a change made on
    # self reaches, nil where self may be any class, and NO_CLASS where it is
    # none. of holds the same for self's class. nesting names the namespaces
    # around, and kind says what a def there makes a method of. tables are
    # the locals that hold a table's definition, and given the parameters of
    # the method around that hold what its caller gave. shifted says that a
    # block around may run with another self.
    # @rbs on: Array[String]?
    # @rbs of: Array[String]?
    # @rbs concern: bool
    # @rbs nesting: Array[String]
    # @rbs kind: Symbol
    # @rbs tables: Array[Symbol]
    # @rbs given: Array[Symbol]
    # @rbs shifted: bool
    Frame = Data.define(:on, :of, :concern, :nesting, :kind, :tables, :given, :shifted)
    NO_CLASS = [] #: Array[String]
    private_constant :NO_CLASS

    # @rbs @texts: Hash[String, String]
    # @rbs @names: Set[String]
    # @rbs @columns: Array[String]
    # @rbs @models: Hash[String, Array[String]]
    # @rbs @holding: Hash[String, Array[String]]
    # @rbs @trees: Hash[String, Prism::Node]
    # @rbs @written: Set[String]
    # @rbs @local_targets: Set[Prism::Node]
    # @rbs @given_classes: Set[String]
    # @rbs @passing: Set[Symbol]
    # @rbs @own: Set[Symbol]
    # @rbs @found: Array[Redefined::Definition]
    # @rbs @merging: bool
    # @rbs @associations: Array[String]
    # @rbs @reached_target: bool
    # @rbs @path: String
    # @rbs @at: Prism::Node? -- the call whose string is read as code
    # @rbs @spelled: Hash[String, Array[String]]
    # @rbs @made: Hash[Symbol, Array[String]] -- the names that a method makes from the ones it is given

    # names are the ones that the models have a column, an association, or a
    # scope of, and columns those of columns. models gives, for each class or
    # module that a model inherits from or is, the models that a change made
    # there reaches. holding gives, for the name of an association to one
    # record, the models whose records each association of that name takes.
    # @rbs texts: Hash[String, String]
    # @rbs names: Set[String]
    # @rbs columns: Array[String]
    # @rbs models: Hash[String, Array[String]]
    # @rbs holding: Hash[String, Array[String]]
    #: (Hash[String, String], names: Set[String], columns: Array[String], models: Hash[String, Array[String]], ?holding: Hash[String, Array[String]]) -> void
    def initialize(texts, names:, columns:, models:, holding: {})
      @local_targets = Set.new #: Set[Prism::Node]
      @holding = holding
      @names = names
      @columns = columns
      @models = models
      @trees = texts.filter_map { |path, text| (result = Trees.of(text)).success? ? [path, result.value] : nil }.to_h
      @associations = names.to_a - columns
      @reached_target = @trees.any? { |path, tree| every([tree]).any? { association?(_1, factory: texts.fetch(path).include?("FactoryBot")) } }
      @merging = texts.each_value.any? { _1.include?("merge!") }
      @found = [] #: Array[Redefined::Definition]
      @path = ""
      @spelled = {} #: Hash[String, Array[String]]
      @written = Set.new #: Set[String]
      @passing = MACROS #: Set[Symbol]
      @own = Set.new #: Set[Symbol]
      @made = {} #: Hash[Symbol, Array[String]]
      read_methods
      # A constant assigned a model may reopen it under a different name.
      @given_classes = ClosedWorld.constants_given(texts.values, @written.to_a).to_set #: Set[String]
    end

    # Each such call, as a definition of the columns, associations, and
    # scopes it may change, or of any name of the class where it gives a
    # model's name another class: on the models it reaches, or on any where
    # the text does not show one.
    #: () -> Array[Redefined::Definition]
    def definitions
      @trees.each do |path, tree|
        @path = path
        visit(tree, Frame.new(on: NO_CLASS, of: NO_CLASS, concern: false, nesting: [], kind: :main, tables: [], given: [], shifted: false))
      end
      # The walk reads every text, and most apps merge nothing in place.
      merged = @merging ? GroupedScopes.merged(@trees) : [] #: Array[[String, Prism::CallNode]]
      merged.each do |path, node|
        @path = path
        projected(node)
      end
      @found
    end

    private

    # The classes and the methods that the texts write. A method of the
    # app's is read where it is written, so a call of it changes nothing of
    # its own, unless it hands the name it is given to a macro (passing) or
    # to a method above it.
    #: () -> void
    def read_methods
      handed = {} #: Hash[Symbol, Set[Symbol]]
      values = {} #: Hash[Symbol, Set[Symbol]]
      above = Set.new #: Set[Symbol]
      supers = {} #: Hash[String, Array[[String, Array[String]]]]
      @trees.each_value do |tree|
        pending = [[tree, nil, [""]]] #: Array[[Prism::Node, Symbol?, Array[String]]]
        while (entry = pending.pop)
          node, inside, nesting = entry
          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = [nesting.last, node.constant_path.slice.delete_prefix("::")].reject { _1.to_s.empty? }.join("::")
            @written << name
            (parent = node.is_a?(Prism::ClassNode) && node.superclass && Outline.written(node.superclass)) && (supers[name] ||= []) << [parent, nesting.drop(1)]
            nesting = [*nesting, name]
          when Prism::DefNode
            inside = node.name
            @own << inside
          when Prism::SuperNode, Prism::ForwardingSuperNode then above << inside if inside
          when Prism::CallNode
            name, arguments = called(node)
            defined = Redefined.literal_name(arguments.first)
            @own << defined if name == :scope && defined
            if METHOD_DEFINERS.include?(name) && defined
              inside = defined
              @own << defined
            elsif inside && name && computed?(arguments)
              shown = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) || !Outline.written(node.receiver).nil?
              ((shown ? handed : values)[inside] ||= Set.new) << name
              (@made[inside] ||= []).concat(patterns(arguments)) if MACROS.include?(name)
            end
          end
          node.compact_child_nodes.each { pending << [_1, inside, nesting] }
        end
      end
      # On an object whose class the text does not show, a name that the app
      # gives a method of its own may be that one.
      values.each { |name, calls| (handed[name] ||= Set.new).merge(calls - (MACROS & @own)) }
      seeds = MACROS | Redefined::NAMED_DEFINERS
      passing = Set.new #: Set[Symbol]
      loop do
        more = handed.filter_map { |name, calls| name if !passing.include?(name) && calls.any? { seeds.include?(_1) || passing.include?(_1) } }
        break if more.empty?

        passing.merge(more)
      end
      @own -= above
      @passing = passing
      @models = below(supers)
    end

    # The models that a change made on each class reaches, with the classes
    # that the texts write below a model and the booted app does not hold, as
    # one of a file that is loaded later: a variable of the model holds their
    # objects too. A class below one that is no model itself, as a class of a
    # migration below ActiveRecord::Base is, reaches none. supers has each
    # written superclass, with the namespaces around it.
    #: (Hash[String, Array[[String, Array[String]]]]) -> Hash[String, Array[String]]
    def below(supers)
      models = @models.dup
      loop do
        more = supers.reject { |name, _| models.key?(name) }.filter_map do |name, parents|
          reached = parents.flat_map do |written, nesting|
            parent = resolved(written, nesting) { |each| models.key?(each) || @written.include?(each) }
            parent.nil? || @models[parent]&.include?(parent) == false ? NO_CLASS : models[parent] || NO_CLASS
          end.uniq
          [name, reached] unless reached.empty?
        end
        return models if more.empty?

        models.merge!(more.to_h)
      end
    end

    # The first of the names that a constant written there may have which the
    # block takes, the innermost first, or nil.
    #: (String, Array[String]) { (String) -> boolish } -> String?
    def resolved(written, nesting, &)
      (written.start_with?("::") ? [written.delete_prefix("::")] : [*nesting.reverse.map { "#{_1}::#{written}" }, written]).find(&)
    end

    # The name that a call runs a method by, and what it hands it: a send
    # of a literal name is the call of that name. nil where the text does
    # not give the name.
    #: (Prism::CallNode) -> [Symbol?, Array[Prism::Node]]
    def called(node)
      arguments = node.arguments&.arguments || []
      return [Redefined.literal_name(arguments.first), arguments.drop(1)] if ClosedWorld::SENDS.include?(node.name) && !arguments.empty?

      [node.name, arguments]
    end

    # Whether the text does not give the name that a call is handed: its
    # first argument, or a key.
    #: (Array[Prism::Node]) -> bool
    def computed?(arguments)
      first = arguments.first or return false
      arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) } || !literal?(first)
    end

    #: (Prism::Node) -> bool
    def literal?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::LambdaNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then true
      when Prism::ArrayNode then node.elements.all? { literal?(_1) }
      when Prism::HashNode, Prism::KeywordHashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && literal?(_1.key) }
      else false
      end
    end

    # The names of @names that the text of the nodes spells, as a symbol, a
    # string, or a key.
    #: (Array[Prism::Node]) -> Array[String]
    def spelled(nodes)
      names = every(nodes, code: false).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      known(names)
    end

    # Those that a model has. A name with a sign after it, as `"placed_at="`,
    # is a method of the one without.
    #: (Array[String]) -> Array[String]
    def known(names) = names.map { _1.delete_suffix("=") }.uniq.select { @names.include?(_1) }

    # Those that a name with a computed part may be, as :"markdown_#{name}".
    # One with no other part says nothing.
    #: (Array[Prism::Node]) -> Array[String]
    def patterns(nodes)
      every(nodes, code: false).flat_map do |node|
        shape = shape(node)
        shape ? @names.grep(shape) : []
      end.uniq
    end

    #: (Prism::Node) -> Regexp?
    def shape(node)
      return unless node.is_a?(Prism::InterpolatedSymbolNode) || node.is_a?(Prism::InterpolatedStringNode)

      parts = node.parts.map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : ".*" }
      /\A#{parts.join}\z/ unless parts.all?(".*")
    end

    # The nodes and all below them, but the code of a block or a lambda
    # where code is false: what it does is read where it stands.
    # @rbs nodes: Array[Prism::Node]
    # @rbs code: bool
    #: (Array[Prism::Node], ?code: bool) -> Array[Prism::Node]
    def every(nodes, code: true)
      found = nodes.dup
      found.each { |node| found.concat(node.compact_child_nodes) if code || !(node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) }
    end

    # @rbs node: Prism::Node
    # @rbs frame: Frame
    #: (Prism::Node, Frame) -> void
    def visit(node, frame)
      case node
      when Prism::ClassNode, Prism::ModuleNode then return enter(node, frame)
      when Prism::SingletonClassNode
        visit(node.expression, frame)
        on = node.expression.is_a?(Prism::SelfNode) ? frame.on : reached(node.expression, frame)
        return node.body&.then { visit(_1, frame.with(on: NO_CLASS, of: on, kind: :singleton)) }
      when Prism::DefNode then return visit_def(node, frame)
      when Prism::LambdaNode then return visit_all(node, frame.with(on: loosened(frame), shifted: true))
      when Prism::CallNode then return visit_call(node, frame)
      when Prism::SymbolNode, Prism::StringNode
        name = Redefined.literal_name(node)
        projected(node) if name && PROJECTS.include?(name) && !@own.include?(name)
        kept(node, name.to_s, nil) unless @local_targets.include?(node)
        put(node, name, nil, nil, frame) if name
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode,
           Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        kept(node, node.name.to_s, frame.of) unless node.name == :@target
      when Prism::CallTargetNode then put(node, node.name, node.receiver, nil, frame)
      when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode
        projected(node) if PROJECTS.include?(node.write_name)
        put(node, node.write_name, node.receiver, node.value, frame)
        note(node, reached(node.receiver, frame), @columns) if STATE_WRITERS.include?(node.write_name)
        note(node, reached(node.receiver, frame), [DEFAULT_SCOPE]) if SCOPE_WRITERS.include?(node.write_name)
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
        replaced(node, [*frame.nesting.last, node.name.to_s].join("::"))
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        Outline.written(node.target)&.then { replaced(node, _1.delete_prefix("::")) }
      end
      visit_all(node, frame)
    end

    #: (Prism::Node, Frame) -> void
    def visit_all(node, frame) = node.compact_child_nodes.each { visit(_1, frame) }

    # What self may be in a block that some call runs: what it is around it,
    # or any class where that is none.
    #: (Frame) -> Array[String]?
    def loosened(frame) = frame.on&.empty? ? nil : frame.on

    #: (Prism::ClassNode | Prism::ModuleNode, Frame) -> void
    def enter(node, frame)
      name = [*frame.nesting.last, node.constant_path.slice.delete_prefix("::")].join("::")
      on = node.is_a?(Prism::ClassNode) ? @models[name] || NO_CLASS : NO_CLASS
      if node.is_a?(Prism::ClassNode) && frame.nesting.empty? && node.constant_path.is_a?(Prism::ConstantReadNode) && on.empty? &&
          node.superclass.nil? && !%w[Object BasicObject].include?(name) && !@given_classes.include?(name) && !@own.include?(:delegate)
        node.body.body.each { local_delegate(_1) } if node.body.is_a?(Prism::StatementsNode)
      end
      concern = node.is_a?(Prism::ModuleNode) && node.name == :ClassMethods
      node.body&.then { visit(_1, Frame.new(on:, of: NO_CLASS, concern:, nesting: [*frame.nesting, name], kind: node.is_a?(Prism::ClassNode) ? :class : :module, tables: [], given: [], shifted: false)) }
    end

    # Active Support reads the target on an instance of the declaring class.
    # Only a direct declaration has that receiver. A block may run on a model,
    # and a module may subsequently be included in one.
    #: (Prism::Node) -> void
    def local_delegate(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :delegate && node.receiver.nil? && node.block.nil?

      args = node.arguments&.arguments or return
      options = args.last
      return unless options.is_a?(Prism::KeywordHashNode) && options.elements.one?
      return unless args.size > 1 && args.take(args.size - 1).all? { _1.is_a?(Prism::SymbolNode) }

      pair = options.elements.first
      return unless pair.is_a?(Prism::AssocNode) && Redefined.literal_name(pair.key) == :to

      target = pair.value
      @local_targets << target if target.is_a?(Prism::SymbolNode) && target.unescaped == COLUMN_STATE
    end

    # Self in a method is an object of the class around it, the class itself
    # where the def names it or stands in its singleton class, and any
    # object in a module's.
    #: (Prism::DefNode, Frame) -> void
    def visit_def(node, frame)
      receiver = node.receiver
      inner = if receiver then frame.with(on: receiver.is_a?(Prism::SelfNode) ? frame.on : reached(receiver, frame), of: NO_CLASS)
              elsif frame.kind == :singleton then frame.with(on: frame.of, of: NO_CLASS)
              elsif frame.kind == :module || frame.concern then frame.with(on: nil, of: nil)
              else frame.with(on: NO_CLASS, of: frame.on)
              end
      # Active Record asks a default_scope of the app's own in place of the
      # scopes it keeps. inner has what self is in the method.
      note(node, inner.on, [DEFAULT_SCOPE]) if node.name == :default_scope
      visit_all(node, inner.with(kind: :def, given: given(node)))
    end

    # The parameters that hold what the caller gave wherever the method
    # reads them: ones with no default, which it never writes.
    #: (Prism::DefNode) -> Array[Symbol]
    def given(node)
      names = node.parameters&.requireds.to_a.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) }
      rest = node.parameters&.rest
      names << rest.name if rest.is_a?(Prism::RestParameterNode) && rest.name
      return names if names.empty?

      written = every([node.body].compact).filter_map do |each|
        case each
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode then each.name
        end
      end
      names - written
    end

    # Whether the names that a call is handed are the caller's of the method
    # around it, whose calls are read one by one.
    #: (Array[Prism::Node], Frame) -> bool
    def from_caller?(arguments, frame)
      return false if frame.given.empty? || !computed?(arguments)

      first = arguments.first
      keys = arguments.last.then { |last| last.is_a?(Prism::KeywordHashNode) ? last.elements.map { |each| each.is_a?(Prism::AssocNode) ? each.key : each } : [] }
      every([first.is_a?(Prism::KeywordHashNode) ? nil : first, *keys].compact).all? do |node|
        case node
        when Prism::LocalVariableReadNode then frame.given.include?(node.name)
        when Prism::CallNode then KEEPS.include?(node.name) && !node.receiver.nil? && node.arguments.nil? && node.block.nil?
        else NAME_PARTS.include?(node.class)
        end
      end
    end

    # What gives the name back as it was: `name.to_s.pluralize` is another one.
    KEEPS = %i[to_s to_sym itself freeze dup first last].freeze #: Array[Symbol]
    NAME_PARTS = [Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::StatementsNode,
                  Prism::SplatNode, Prism::ArrayNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs node: Prism::CallNode
    # @rbs frame: Frame
    #: (Prism::CallNode, Frame) -> void
    def visit_call(node, frame)
      projected(node) if projects?(node)
      on = reached(node.receiver, frame)
      name, arguments = called(node)
      put(node, name, node.receiver, arguments.first, frame) if name
      computed(node, name, arguments.first, frame) if name
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      frame = frame.with(of: nil) if !own && name && ON_OBJECTS.include?(name)
      table = node.receiver.is_a?(Prism::LocalVariableReadNode) && frame.tables.include?(node.receiver.name)
      change(node, on, name, arguments, frame, certain: !on.nil? || (own && frame.concern)) unless table
      run(node, arguments.first, frame.with(on: own ? frame.on : on, kind: :class)) if name && ClosedWorld::STRING_EVALS.include?(name)
      node.compact_child_nodes.each do |child|
        # A read of the hash changes nothing in it.
        if child.equal?(node.receiver) && child.is_a?(Prism::CallNode) && (STATE.include?(child.name) || child.name == :default_scopes) && READS.include?(node.name)
          visit_all(child, frame)
        elsif child.equal?(node.block) then visit_block(node, child, on, frame)
        else visit(child, frame)
        end
      end
    end

    # Whether the call gives its receiver other columns in place. A class is
    # no relation, and neither is what a method of the app's by the name is
    # called on with no receiver.
    #: (Prism::CallNode) -> bool
    def projects?(node)
      return PROJECTS.include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? !@own.include?(node.name) : Outline.written(node.receiver).nil?) unless node.name == :merge! || node.name == :merge

      hash = node.arguments&.arguments&.first
      return false unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)

      keys = hash.elements.map { Redefined.literal_name(_1.key)&.to_s if _1.is_a?(Prism::AssocNode) }
      keys.all? { _1 && MERGED_KEYS.include?(_1) } && keys.intersect?(GroupedScopes::SELECTS)
    end

    # A literal string that a call runs as code is read as code there.
    #: (Prism::CallNode, Prism::Node?, Frame) -> void
    def run(node, text, frame)
      return unless text.is_a?(Prism::StringNode) && (result = Trees.parse(text.unescaped)).success?

      around = @at
      @at = around || node
      visit(result.value, frame)
      @at = around
    end

    # @rbs node: Prism::CallNode
    # @rbs on: Array[String]?
    # @rbs name: Symbol?
    # @rbs arguments: Array[Prism::Node]
    # @rbs frame: Frame
    # @rbs certain: bool -- the text shows that the receiver is a class of a model, or no class
    #: (Prism::CallNode, Array[String]?, Symbol?, Array[Prism::Node], Frame, certain: bool) -> void
    def change(node, on, name, arguments, frame, certain:)
      if name && @passing.include?(name)
        return if from_caller?(arguments, frame)

        # The method may be on any object, and may take any class.
        note(node, nil, handed(arguments) | (@made[name] || []))
        note(node, on, handed(arguments, on)) if on && computed?(arguments)
      elsif on&.empty? then constant(node, name, arguments)
      elsif name && MACROS.include?(name)
        # An object whose class the text does not show may have a method of
        # the app's own by that name, which takes no name of a column.
        other = on.nil? && @own.include?(name) && computed?(arguments)
        note(node, on, handed(arguments, on)) unless other || from_caller?(arguments, frame)
      elsif name && (STATE.include?(name) || STATE_WRITERS.include?(name)) then note(node, on, @columns)
      elsif name && SCOPE_WRITERS.include?(name) then note(node, on, [DEFAULT_SCOPE])
      elsif name && CONSTANT_CALLS.include?(name) then constant(node, name, arguments)
      elsif on && name && Redefined::NAMED_DEFINERS.include?(name) && computed?(arguments)
        # Redefined counts a def of a name that the text does not give on no
        # object, since on most it says nothing of theirs. Here it is a model's.
        note(node, on, handed(arguments, on)) unless from_caller?(arguments, frame)
      elsif on && name && ClosedWorld::STRING_EVALS.include?(name) && !arguments.empty? && !arguments.first.is_a?(Prism::StringNode)
        # Code that the text does not show may change any of them.
        note(node, on, @names.to_a)
        note(node, on, [DEFAULT_SCOPE])
      elsif ClosedWorld::METHOD_OBJECTS.include?(node.name) && SCOPE_WRITERS.include?(Redefined.literal_name(arguments.first)) then note(node, on, [DEFAULT_SCOPE])
      elsif ClosedWorld::METHOD_OBJECTS.include?(node.name) && macro?(arguments.first) then note(node, on, on ? @names.to_a : file_names)
      elsif certain && !(name && (HARMLESS.include?(name) || READ_ELSEWHERE.include?(name) || @own.include?(name)))
        # A send of a name that the text does not give may be of a macro.
        note(node, on, name ? spelled(arguments) : handed(arguments, on))
        note(node, on, [DEFAULT_SCOPE]) if name.nil? && (node.block || !arguments.empty?)
      end
    end

    #: (Prism::Node?) -> bool
    def macro?(node) = (name = Redefined.literal_name(node)) ? MACROS.include?(name) || @passing.include?(name) : false

    # The names that a macro is handed. One that the text computes may be any
    # where on holds the models it is called on, since a text can build a
    # name that it spells nowhere. On any other value it is one that the file
    # spells: `serializer.serialize(order)` would else take every column.
    # @rbs arguments: Array[Prism::Node]
    # @rbs on: Array[String]?
    #: (Array[Prism::Node], ?Array[String]?) -> Array[String]
    def handed(arguments, on = nil)
      return spelled(arguments) unless computed?(arguments)

      found = patterns(arguments)
      return found | spelled(arguments) if !found.empty? || arguments.all? { literal?(_1) || shape(_1) }

      on ? @names.to_a : file_names
    end

    #: () -> Array[String]
    def file_names = @spelled[@path] ||= known(every([@trees.fetch(@path)]).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) })

    #: (Prism::CallNode, Symbol?, Array[Prism::Node]) -> void
    def constant(node, name, arguments)
      return unless name && CONSTANT_CALLS.include?(name) && (given = Redefined.literal_name(arguments.first))

      above = Outline.written(node.receiver)&.delete_prefix("::")
      replaced(node, above.nil? || above == "Object" ? given.to_s : "#{above}::#{given}")
    end

    # A constant that gets another value: the class behind the name of a
    # model is then another one.
    #: (Prism::Node, String) -> void
    def replaced(node, name)
      models = @models[name]
      note(node, models, nil) if models
    end

    # @rbs node: Prism::CallNode
    # @rbs block: Prism::Node
    # @rbs on: Array[String]?
    # @rbs frame: Frame
    #: (Prism::CallNode, Prism::Node, Array[String]?, Frame) -> void
    def visit_block(node, block, on, frame)
      inner = frame.with(on: loosened(frame), shifted: frame.shifted || !SAME_SELF.include?(node.name))
      if ClosedWorld::BODIES.include?(node.name) then inner = frame.with(on:, kind: :class)
      elsif node.receiver.nil? && frame.kind == :module && CONCERN.include?(node.name) then inner = frame.with(on: nil, concern: true)
      elsif TABLES.include?(node.name) && block.is_a?(Prism::BlockNode) && (parameters = block.parameters).is_a?(Prism::BlockParametersNode)
        names = parameters.parameters&.requireds.to_a.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) }
        inner = inner.with(tables: [*frame.tables, *names])
      end
      visit_all(block, inner)
    end

    # The models that a change made on the value reaches, nil where it may
    # be any class, and NO_CLASS where it is no class of a model.
    #: (Prism::Node?, Frame) -> Array[String]?
    def reached(node, frame)
      case node
      when nil, Prism::SelfNode then frame.on
      when Prism::ConstantReadNode, Prism::ConstantPathNode then constant_reached(node, frame)
      when Prism::CallNode then frame.of if node.name == :class && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::ArrayNode, Prism::HashNode, Prism::IntegerNode then NO_CLASS
      end
    end

    # The constant is the innermost class of the name around the place. One
    # that no text writes and no model has may hold any class.
    #: (Prism::ConstantReadNode | Prism::ConstantPathNode, Frame) -> Array[String]?
    def constant_reached(node, frame)
      written = Outline.written(node) or return nil
      name = resolved(written, frame.nesting) { |each| @models.key?(each) || @written.include?(each) } or return nil
      @models[name] || NO_CLASS
    end

    # A variable that holds what a record's readers give, spelled by name or
    # used on self, where self is an object of one of the models, or of any.
    # A read counts as a write does, as the value it gives can be changed in
    # place.
    # @rbs node: Prism::Node
    # @rbs variable: String
    # @rbs on: Array[String]?
    #: (Prism::Node, String, Array[String]?) -> void
    def kept(node, variable, on)
      note(node, on, @columns, settled: false) if variable == COLUMN_STATE
      note(node, on, @associations, settled: false) if ASSOCIATION_STATE.include?(variable)
    end

    # A call that puts a value into a record with no check. The association
    # is the one that the text names, else any.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs receiver: Prism::Node?
    # @rbs value: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node, Symbol, Prism::Node?, Prism::Node?, Frame) -> void
    def put(node, name, receiver, value, frame)
      note(node, nil, @columns, settled: false) if COLUMN_WRITERS.include?(name)
      if receiver.is_a?(Prism::CallNode) && KEPT_LISTS.include?(receiver.name) && LIST_WRITERS.include?(name) then receiver = receiver.receiver
      elsif !ASSOCIATION_WRITERS.include?(name) && !(name == :target= && @reached_target) then return
      end
      named = Redefined.literal_name(receiver.arguments&.arguments&.first) if receiver.is_a?(Prism::CallNode) && receiver.name == :association
      return if name == :target= && named && value.is_a?(Prism::SelfNode) && fits?(named.to_s, frame)

      note(node, nil, named ? known([named.to_s]) : @associations, settled: false)
    end

    # Whether self is a record that every association of the name may hold, as
    # in `story.association(:topic).target = self` in a method of Topic.
    # @rbs association: String
    # @rbs frame: Frame
    #: (String, Frame) -> bool
    def fits?(association, frame)
      own = frame.nesting.last
      !own.nil? && !frame.shifted && !!frame.of&.include?(own) && @holding.fetch(association, []).include?(own)
    end

    # The calls that reach a record's state with no name of it in the text: a
    # variable whose name the text computes, and `becomes`, which gives a
    # record of another class the values of the receiver. A class that shares
    # its table with others is what `becomes` is for, and its columns are
    # theirs, so it counts for one that stands alone.
    # @rbs node: Prism::CallNode
    # @rbs name: Symbol
    # @rbs first: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::CallNode, Symbol, Prism::Node?, Frame) -> void
    def computed(node, name, first, frame)
      return if first.nil?

      if FormWrites::BY_NAME.include?(name)
        return if literal?(first)

        own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        # Self in a module is an object of a class that holds it.
        on = own ? frame.of || @models[frame.nesting.last.to_s] || NO_CLASS : nil
        pattern = shape(first) || //
        [COLUMN_STATE, *ASSOCIATION_STATE].each { kept(node, _1, on) if pattern.match?(_1) }
      elsif %i[becomes becomes!].include?(name)
        models = reached(first, frame)
        note(node, models, @columns, settled: false) if models && models.size == 1
      end
    end

    # Whether a node gives an object that holds the target of a record's
    # association. FactoryBot has an `association` of its own, which it calls
    # with no receiver.
    # @rbs node: Prism::Node
    # @rbs factory: bool
    #: (Prism::Node, factory: bool) -> bool
    def association?(node, factory:)
      case node
      when Prism::CallNode then node.name == :association && (!node.receiver.nil? || !factory)
      when Prism::SymbolNode, Prism::StringNode then %w[association association_instance_get].include?(node.unescaped)
      else false
      end
    end

    # A relation outlives the boot, so the change counts where the boot ran
    # it too: it is not settled.
    #: (Prism::Node) -> void
    def projected(node) = note(node, nil, @columns, settled: false)

    # @rbs node: Prism::Node
    # @rbs owners: Array[String]?
    # @rbs names: Array[String]?
    # @rbs settled: bool
    #: (Prism::Node, Array[String]?, Array[String]?, ?settled: bool) -> void
    def note(node, owners, names, settled: true)
      return if names&.empty? || owners&.empty?

      node = @at || node
      @found << Redefined::Definition.new(path: @path, offset: node.location.start_offset, line: node.location.start_line, owners:, singleton: nil, names:,
                                          label: "a change of the model", settled:, def: false)
    end
  end
end
