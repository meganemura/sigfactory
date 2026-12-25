# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../facts"
require_relative "../trees"

module Sigfactory
  # The columns a migration finds in the database although the models have
  # them no more. A migration runs in its own place in the sequence:
  # `Domain.where(tracker: true)` works in one that runs before `tracker`
  # is removed, and the facts hold the columns of the last schema. So in a
  # migration, a refusal that stands only on such a column is no finding.
  #
  # The columns are followed through the migrations in the order of their
  # versions, and inside one by its lines: a column is there after a
  # statement that adds, changes, or renames to it, and gone after one that
  # removes it, renames it away, or drops or renames its table. Where the
  # texts do not settle that it was there, the refusal stays: a name no
  # migration adds, a table the text does not give, a use in another method
  # than the statement of the same file that adds or removes the column.
  # What a migration calls of the app's code is not followed, so a method
  # that is gone stays refused: a migration runs with the code of today.
  # SQL is read for its words alone: a column whose name stands in SQL that
  # drops or renames counts as gone.
  #
  # An addition shows the column only where every run of the method reaches
  # it, and a removal shows that the column was there before it only then:
  # not under a condition, in a block that may not run, after a `return`, or
  # with `if_exists: true`. A removal takes the column away wherever it is.
  #
  # The database has the column then, and a model may not know it: a model
  # keeps the columns it read first, and one migration after the other runs in
  # one process. A query only names the column in its SQL. A reader, a writer,
  # or an attribute needs the model to know it, so there the refusal goes only
  # where the column was in the table from its first day to the line, whenever
  # the model read it, and nothing in the texts hides a column from a model.
  #
  # It is pure: the app's Ruby texts, the facts, and a diagnostic with its
  # call in. It knows Prism and nothing of Steep or files.
  class PastColumns
    # A text that defines a migration, whatever folder it is in. A seeds
    # file and a schema file run on the last schema, so they are none.
    MIGRATION = /<\s*(?:::)?ActiveRecord::Migration\b/ #: Regexp

    # The schema statements that name a table and then its columns, by what
    # they leave: a reference is the columns `_id` and `_type`.
    ADDS = %i[add_column add_columns change_column change_column_default change_column_null change_column_comment
              add_reference add_belongs_to add_timestamps].freeze #: Array[Symbol]
    REMOVES = %i[remove_column remove_columns remove_reference remove_belongs_to remove_timestamps].freeze #: Array[Symbol]
    REFERENCES = %i[add_reference add_belongs_to remove_reference remove_belongs_to references belongs_to remove_references].freeze #: Array[Symbol]
    TIMESTAMPS = %i[add_timestamps remove_timestamps timestamps].freeze #: Array[Symbol]

    # The statements whose block takes the table, and the calls on it that
    # remove, and that name no column.
    TABLES = %i[create_table change_table create_join_table].freeze #: Array[Symbol]
    TABLE_REMOVES = %i[remove remove_references remove_belongs_to remove_timestamps].freeze #: Array[Symbol]
    NO_COLUMNS = %i[index remove_index rename_index foreign_key remove_foreign_key check_constraint remove_check_constraint].freeze #: Array[Symbol]

    # The statements on one column, whose further arguments are its type,
    # its default, or a comment.
    ONE_COLUMN = %i[add_column change_column change_column_default change_column_null change_column_comment add_reference add_belongs_to
                    remove_column remove_reference remove_belongs_to column change change_default change_null].freeze #: Array[Symbol]

    # The methods of a migration that Rails runs.
    RUN = %i[up down change].freeze #: Array[Symbol]

    # The statements that make a table, and the option that lets one make it
    # again.
    MAKES = %i[create_table create_join_table].freeze #: Array[Symbol]
    FORCED = %w[force].freeze #: Array[String]

    # The calls whose block runs once, and a block of the way up or down.
    ONCE = %i[reversible up_only say_with_time suppress_messages create_table change_table create_join_table].freeze #: Array[Symbol]
    WAYS = %i[up down].freeze #: Array[Symbol]

    # Every statement whose name says here what it does.
    STATEMENTS = (ADDS + REMOVES + TABLES + ONCE + %i[rename_column drop_table rename_table revert execute]).freeze #: Array[Symbol]

    # What stands around a statement that every run reaches.
    PLAIN = [Prism::ProgramNode, Prism::StatementsNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # What leaves a method or a block before its end.
    LEAVES = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]

    # The options that make a statement do nothing where the schema differs.
    GUARDED = %w[if_exists if_not_exists].freeze #: Array[String]

    # SQL that can take a column away, or give its name to another.
    SQL_REMOVES = /\b(?:drop|rename|change)\b/i #: Regexp

    # The calls that take a column's name into SQL and ask no model for it.
    QUERIES = %w[where rewhere not find_by find_by! exists? update_all order reorder pluck pick select reselect group sum minimum maximum average count].freeze #: Array[String]

    # What takes a column of the table away from its model.
    HIDES = %w[ignored_columns only_columns].freeze #: Array[String]

    # The statements that fail where the column is not there before them.
    NEEDS = %i[change_column change_column_default change_column_null change_column_comment change change_default change_null].freeze #: Array[Symbol]

    # What the checker says of a reader or a writer that is not there.
    REFUSED = /\AType `(.+)` does not have method `(\w+)=?`/ #: Regexp

    # The refusals that a column's name in the arguments alone can explain,
    # as a wrong number of arguments cannot.
    ARGUMENTS = %w[Ruby::UnresolvedOverloading Ruby::ArgumentTypeMismatch Ruby::UnexpectedKeywordArgument].freeze #: Array[String]

    ROLES = %i[record class relation proxy where_chain].freeze #: Array[Symbol]

    # One statement's effect. tables and names are nil where the text does
    # not give them: it may be any of them. scope is the line of the def
    # around it, and down whether it runs only when the migration is undone.
    # sure is whether every run of the migration does it, to these names.
    # from is :table where a statement makes the table, :made for a column in
    # the block of that statement, :column for a statement that fails where
    # the column is not there yet, and nil for any other.
    Effect = Data.define(
      :there, #: bool
      :tables, #: Array[String]?
      :names, #: Array[String]?
      :line, #: Integer
      :scope, #: Integer
      :down, #: bool
      :sure, #: bool
      :from #: Symbol?
    )

    # A migration: its effects in the order of their lines, and its methods
    # and blocks by their lines, each with whether it is of the way down.
    Migration = Data.define(
      :version, #: Integer
      :effects, #: Array[Effect]
      :scopes #: Array[[Range[Integer], Integer, bool]]
    )

    # What stands around a statement: the def, the way, and what each block
    # parameter holds, a table's own object (:table), a table's name or
    # model (:name), or what a reversible gives its block (:ways). sure is whether every run of the def reaches it, and
    # leaves where the def's first `return` or its like stands. made is
    # whether a statement that makes a table is around it.
    Around = Data.define(
      :scope, #: Integer
      :down, #: bool
      :held, #: Hash[Symbol, [Symbol, Array[String]?]]
      :sure, #: bool
      :leaves, #: Integer?
      :made #: bool
    )

    # @rbs @facts: Facts
    # @rbs @migrations: Hash[String, Migration]
    # @rbs @code: ^() -> Hash[String, String]
    # @rbs @hides: bool?

    # texts are the checked files, and the block gives every text of the app.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs &code: () -> Hash[String, String]
    #: (Hash[String, String], Facts) { () -> Hash[String, String] } -> void
    def initialize(texts, facts, &code)
      @facts = facts
      @code = code
      @hides = nil
      found = texts.filter_map do |path, text|
        version = File.basename(path)[/\A\d+/] if MIGRATION.match?(text)
        [path, read(version.to_i, text)] if version
      end
      @migrations = found.to_h
    end

    # The diagnostic with the call that Diagnosis reads, the call without the
    # arguments that name a past column where another argument is wrong too,
    # or nil where the refusal stands on past columns alone.
    # @rbs diagnostic: Diagnostic
    # @rbs call: (Call | Read)?
    #: (Diagnostic, (Call | Read)?) -> [Diagnostic, (Call | Read)?]?
    def settle(diagnostic, call)
      kept = [diagnostic, call] #: [Diagnostic, (Call | Read)?]
      migration = @migrations[diagnostic.path] or return kept

      if (refused = REFUSED.match(diagnostic.message))
        models = models_of(refused[1].to_s, %i[record])
        return past?(migration, diagnostic.line, models, refused[2].to_s, known: true) ? nil : kept
      end
      return kept unless call.is_a?(Call) && ARGUMENTS.include?(diagnostic.id)

      models = models_of(call.receiver, ROLES)
      known = !QUERIES.include?(call.method)
      past, rest = call.arguments.partition { |argument| past?(migration, diagnostic.line, models, (argument.keyword || argument.symbol).to_s, known: known) }
      return kept unless arms(call.receiver).any? { |arm| past.any? { missing?(call.with(receiver: arm), _1) } }

      left = call.with(arguments: rest)
      # Each keyword alone too, since Diagnosis names no wrong value where
      # several are wrong.
      alone = rest.select(&:keyword).map { left.with(arguments: [_1]) }
      wrong = [left, *alone].find { |one| arms(one.receiver).any? { Diagnosis.explain(one.with(receiver: _1), @facts) } }
      [diagnostic, wrong] if wrong
    end

    private

    # Whether the name of this argument is what Diagnosis says is missing.
    # @rbs call: Call
    # @rbs argument: Argument
    #: (Call, Argument) -> bool
    def missing?(call, argument) = Diagnosis.explain(call.with(arguments: [argument]), @facts)&.name == (argument.keyword || argument.symbol)

    # Whether each of the models that has the column no more had it where
    # the line runs, and there is one. known is whether the model must know
    # the column too.
    # @rbs migration: Migration
    # @rbs line: Integer
    # @rbs models: Array[Facts::Model]
    # @rbs name: String
    # @rbs known: bool
    #: (Migration, Integer, Array[Facts::Model], String, known: bool) -> bool
    def past?(migration, line, models, name, known:)
      gone = models.reject { |model| model.attributes.any? { _1.name == name } }
      return false if gone.empty? || (known && hidden?)

      gone.all? { |model| there?(migration, line, model.table, name) && (!known || always?(migration, line, model.table, name)) }
    end

    # Whether some text names what hides a column from a model. Neither the
    # class nor the column is read there: a list may be made anywhere.
    #: () -> bool
    def hidden?
      hides = @hides
      hides = @hides = @code.call.each_value.any? { |text| HIDES.any? { text.include?(_1) } } if hides.nil?
      hides
    end

    # Whether the table had the column from its first day to the line, so that
    # a model that read its columns before the line knows this one: the first
    # statement on either says so, and none takes the column away. A
    # table made twice, or renamed, had a first day that a model may remember.
    # @rbs migration: Migration
    # @rbs line: Integer
    # @rbs table: String
    # @rbs name: String
    #: (Migration, Integer, String, String) -> bool
    def always?(migration, line, table, name)
      own, others = effects_on(migration, table, name).partition { _1.down == migration.scopes.select { |lines,| lines.cover?(line) }.last&.last }
      earlier = @migrations.values.select { _1.version < migration.version }.sort_by(&:version)
      before = earlier.flat_map { |one| effects_on(one, table, name).reject(&:down) }
      before += others.reject(&:down) + own.select { _1.line < line }
      first, *rest = before
      # there? has seen that a later statement needs the column.
      return true if first.nil?
      return first.from == :column && first.sure && rest.all?(&:there) unless first.from == :table

      made = rest.first
      !made.nil? && made.from == :made && made.sure && rest.all?(&:there)
    end

    # Whether the table had the column where the line of the migration runs.
    # On the way up, that is after the migrations before it, and on the way
    # down after its own way up; and after what its own method did above.
    # @rbs migration: Migration
    # @rbs line: Integer
    # @rbs table: String
    # @rbs name: String
    #: (Migration, Integer, String, String) -> bool
    def there?(migration, line, table, name)
      innermost = migration.scopes.select { |lines,| lines.cover?(line) }.last or return false
      scope = innermost[1]
      down = innermost[2]
      own, others = effects_on(migration, table, name).partition { _1.down == down }
      # Another method of the file may run before the line or after it,
      # and so may another statement of the line itself.
      return false if own.any? { _1.scope != scope || _1.line == line }

      above = own.select { _1.line < line && settled?(_1) }.last
      return above.there if above

      earlier = @migrations.values.select { _1.version < migration.version }.sort_by(&:version)
      before = earlier.flat_map { |one| effects_on(one, table, name).reject(&:down) }
      before += others if down
      last = before.select { settled?(_1) }.last
      return last.there if last

      # No migration that is left adds it, as where old ones were folded into
      # the schema: the first statement that names it says whether it was.
      later = @migrations.values.select { _1.version > migration.version }.sort_by(&:version)
      after = later.flat_map { |one| effects_on(one, table, name).reject(&:down) }
      after = own.select { _1.line > line } + after unless down
      first = after.first
      !first.nil? && !first.there && first.sure
    end

    # Whether the statement says what is there after it: an addition that
    # may not run leaves that open, and any removal counts as done.
    # @rbs effect: Effect
    #: (Effect) -> bool
    def settled?(effect) = effect.sure || !effect.there

    # @rbs migration: Migration
    # @rbs table: String
    # @rbs name: String
    #: (Migration, String, String) -> Array[Effect]
    def effects_on(migration, table, name)
      migration.effects.select { |effect| (effect.tables || [table]).include?(table) && (effect.names || [name]).include?(name) }
    end

    # The types a receiver may be, each on its own.
    # @rbs type: String
    #: (String) -> Array[String]
    def arms(type)
      type = type[1...-1].to_s if type.start_with?("(") && type.end_with?(")")
      type.split(" | ")
    end

    # The models a receiver type names, none where a part of it is no model
    # in one of the roles.
    # @rbs type: String
    # @rbs roles: Array[Symbol]
    #: (String, Array[Symbol]) -> Array[Facts::Model]
    def models_of(type, roles)
      found = arms(type).map do |arm|
        model, role = Diagnosis.receiver_of(arm, @facts)
        model if role && roles.include?(role)
      end
      found.all? ? found.compact : []
    end

    # @rbs version: Integer
    # @rbs text: String
    #: (Integer, String) -> Migration
    def read(version, text)
      migration = Migration.new(version: version, effects: [], scopes: [])
      program = Trees.parse(text).value
      # A statement that the file defines itself does what that def does.
      visit(program, Around.new(scope: 0, down: false, held: {}, sure: !redefined?(program), leaves: nil, made: false), migration)
      migration.with(effects: migration.effects.sort_by.with_index { |effect, index| [effect.line, index] })
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def redefined?(node)
      return true if node.is_a?(Prism::DefNode) && STATEMENTS.include?(node.name)

      node.compact_child_nodes.any? { redefined?(_1) }
    end

    # @rbs node: Prism::Node
    # @rbs around: Around
    # @rbs migration: Migration
    #: (Prism::Node, Around, Migration) -> void
    def visit(node, around, migration)
      case node
      when Prism::DefNode
        around = Around.new(scope: node.location.start_line, down: node.name == :down, held: {},
                            sure: around.sure && around.scope.zero? && RUN.include?(node.name), leaves: leaves_in(node), made: false)
        migration.scopes << [node.location.start_line..node.location.end_line, around.scope, around.down]
      when Prism::CallNode
        called(node, around, migration)
        # What a revert's block does is undone, which called takes as a
        # removal of anything.
        return if node.name == :revert

        block = node.block
        if block.is_a?(Prism::BlockNode)
          beside = around.with(sure: false)
          node.compact_child_nodes.each { visit(_1, beside, migration) unless _1.equal?(block) }
          around = inside(node, block, around, migration)
          node = block
        else
          around = around.with(sure: false)
        end
      else
        around = around.with(sure: false) unless PLAIN.include?(node.class)
      end
      node.compact_child_nodes.each { visit(_1, around, migration) }
    end

    # What stands around the statements of a call's block: `down` of a
    # reversible runs on the way down, a table's statement gives the table,
    # and `each` on a list whose text gives the tables gives each of them.
    # @rbs node: Prism::CallNode
    # @rbs block: Prism::BlockNode
    # @rbs around: Around
    # @rbs migration: Migration
    #: (Prism::CallNode, Prism::BlockNode, Around, Migration) -> Around
    def inside(node, block, around, migration)
      way = way?(node, around)
      if way && node.name == :down
        around = around.with(down: true)
        migration.scopes << [block.location.start_line..block.location.end_line, around.scope, true]
      end
      around = around.with(sure: around.sure && (way || runs?(node)), made: MAKES.include?(node.name))
      # A name of the block's own hides one outside, and a name that the
      # block writes holds no longer what the call gave.
      around = around.with(held: around.held.except(*block.locals))
      parameter = parameter_of(block)
      return around if parameter.nil? || written?(block, parameter)

      list = node.receiver
      if TABLES.include?(node.name)
        held = [:table, tables_in(node.arguments&.arguments&.first, around)] #: [Symbol, Array[String]?]
      elsif node.name == :reversible && list.nil?
        return around if handed?(block, parameter)

        held = [:ways, nil] #: [Symbol, Array[String]?]
      elsif node.name == :each && list.is_a?(Prism::ArrayNode)
        tables = list.elements.map { tables_in(_1, around) }
        held = [:name, (tables.compact.flatten if tables.all?)] #: [Symbol, Array[String]?]
      else
        return around
      end
      around.with(held: around.held.merge(parameter => held))
    end

    # Whether the call is `up` or `down` on what a reversible gave: another
    # object answers the same names in its own way.
    # @rbs node: Prism::CallNode
    # @rbs around: Around
    #: (Prism::CallNode, Around) -> bool
    def way?(node, around)
      receiver = node.receiver
      receiver.is_a?(Prism::LocalVariableReadNode) && WAYS.include?(node.name) && around.held[receiver.name]&.first == :ways
    end

    # Whether the block does more with what the reversible gave than call
    # `up` and `down` on it with a block: handed on, or asked for anything
    # else, it may answer them in another way.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def handed?(node, name)
      return node.name == name if node.is_a?(Prism::LocalVariableReadNode)
      # `binding` gives every local to what it is handed to.
      return true if node.is_a?(Prism::CallNode) && node.name == :binding

      receiver = node.receiver if node.is_a?(Prism::CallNode) && WAYS.include?(node.name) && node.block.is_a?(Prism::BlockNode) && node.arguments.nil?
      node.compact_child_nodes.any? { |child| !(child.equal?(receiver) && child.is_a?(Prism::LocalVariableReadNode)) && handed?(child, name) }
    end

    # Whether something in the block writes the local.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def written?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        return true if node.name == name
      end
      node.compact_child_nodes.any? { written?(_1, name) }
    end

    # Whether a call runs its block to the end each time: a statement of the
    # migration's own that runs its block once, or `each` on a list that is
    # not empty.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def runs?(node)
      receiver = node.receiver
      return node.name == :each && receiver.elements.any? && receiver.elements.none?(Prism::SplatNode) if receiver.is_a?(Prism::ArrayNode)
      receiver.nil? && ONCE.include?(node.name) && !guarded?(node)
    end

    # Whether an option of the statement lets it do nothing, or may: its
    # name is not in the text.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def guarded?(node) = option?(node, GUARDED)

    # @rbs node: Prism::CallNode
    # @rbs names: Array[String]
    #: (Prism::CallNode, Array[String]) -> bool
    def option?(node, names)
      options = node.arguments&.arguments&.last
      return false unless options.is_a?(Prism::KeywordHashNode) || options.is_a?(Prism::HashNode)

      options.elements.any? do |option|
        key = literal(option.key) if option.is_a?(Prism::AssocNode)
        key.nil? || names.include?(key)
      end
    end

    # Where the first statement that can leave a def early stands.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Integer?
    def leaves_in(node)
      return node.location.start_offset if LEAVES.include?(node.class) || (node.is_a?(Prism::CallNode) && node.name == :throw)

      node.compact_child_nodes.filter_map { leaves_in(_1) }.min
    end

    # @rbs node: Prism::CallNode
    # @rbs around: Around
    # @rbs migration: Migration
    #: (Prism::CallNode, Around, Migration) -> void
    def called(node, around, migration)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      receiver = node.receiver
      kind, tables = around.held[receiver.name] if receiver.is_a?(Prism::LocalVariableReadNode)
      put = lambda do |there, on, names|
        sure = around.sure && !around.scope.zero? && !on.nil? && !names.nil?
        # An addition with if_not_exists leaves the column there all the same.
        sure &&= there || !guarded?(node)
        sure &&= node.location.start_offset < around.leaves if around.leaves
        # A statement of another object, such as of another database.
        sure &&= kind == :table || receiver.nil? || receiver.is_a?(Prism::SelfNode)
        from = NEEDS.include?(node.name) ? :column : (:made if around.made) #: Symbol?
        migration.effects << Effect.new(there: there, tables: on, names: names, line: node.location.start_line, scope: around.scope, down: around.down, sure: sure, from: from)
      end #: ^(bool, Array[String]?, Array[String]?) -> void


      if kind == :table
        return if NO_COLUMNS.include?(node.name)
        return renamed(given, tables, put) if node.name == :rename

        return put.(!TABLE_REMOVES.include?(node.name), tables, names_in(node.name, given))
      end

      on = tables_in(given.first, around)
      return put.(true, on, names_in(node.name, given.drop(1))) if ADDS.include?(node.name)
      return put.(false, on, names_in(node.name, given.drop(1))) if REMOVES.include?(node.name)
      # What a table of the name had before this one is gone.
      if MAKES.include?(node.name)
        migration.effects << Effect.new(there: false, tables: on, names: nil, line: node.location.start_line, scope: around.scope, down: around.down, sure: false,
                                        from: (:table unless option?(node, FORCED)))
      end

      case node.name
      when :rename_column then renamed(given.drop(1), on, put)
      when :drop_table then put.(false, dropped(given, around), nil)
      when :rename_table
        put.(false, on, nil)
        put.(false, tables_in(given[1], around), nil)
      when :revert then put.(false, nil, nil)
      when :execute then sql(given.first, put)
      end
    end

    # The tables a drop names, or nil where one of them is not in the text.
    # @rbs given: Array[Prism::Node]
    # @rbs around: Around
    #: (Array[Prism::Node], Around) -> Array[String]?
    def dropped(given, around)
      tables = given.reject { _1.is_a?(Prism::KeywordHashNode) }.map { tables_in(_1, around) }
      tables.compact.flatten if tables.all?
    end

    # @rbs given: Array[Prism::Node]
    # @rbs tables: Array[String]?
    # @rbs put: ^(bool, Array[String]?, Array[String]?) -> void
    #: (Array[Prism::Node], Array[String]?, ^(bool, Array[String]?, Array[String]?) -> void) -> void
    def renamed(given, tables, put)
      old = literal(given[0])
      new = literal(given[1])
      put.(false, tables, old && [old])
      put.(true, tables, new && [new])
    end

    # @rbs node: Prism::Node?
    # @rbs put: ^(bool, Array[String]?, Array[String]?) -> void
    #: (Prism::Node?, ^(bool, Array[String]?, Array[String]?) -> void) -> void
    def sql(node, put)
      return unless node

      # SQL that takes nothing away may add, so it shows nothing.
      words = node.unescaped.tr("^A-Za-z0-9_", " ").split if node.is_a?(Prism::StringNode)
      put.(!SQL_REMOVES.match?(node.slice), nil, words)
    end

    # The columns that a statement's arguments after the table name, or nil
    # where one of them is not in the text. The type of a column is among
    # them in a statement on one column, `add_column :orders, :note, :string`,
    # so of those only the first counts.
    # @rbs statement: Symbol
    # @rbs given: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Array[String]?
    def names_in(statement, given)
      return %w[created_at updated_at] if TIMESTAMPS.include?(statement)

      given = given.reject { _1.is_a?(Prism::KeywordHashNode) }
      given = given.first(1) if ONE_COLUMN.include?(statement)
      names = given.map { literal(_1) }
      return if names.empty? || !names.all?

      names = names.compact
      REFERENCES.include?(statement) ? names.flat_map { ["#{_1}_id", "#{_1}_type"] } : names
    end

    # The tables a node names: a literal, a model or its `table_name`, or a
    # block parameter that holds one of them; nil where the text gives none.
    # @rbs node: Prism::Node?
    # @rbs around: Around
    #: (Prism::Node?, Around) -> Array[String]?
    def tables_in(node, around)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :table_name
      case node
      when Prism::SymbolNode, Prism::StringNode then [node.unescaped]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        @facts.model(node.slice.delete_prefix("::"))&.then { [_1.table] }
      when Prism::LocalVariableReadNode
        kind, tables = around.held[node.name]
        tables if kind == :name
      end
    end

    #: (Prism::Node?) -> String?
    def literal(node)
      node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    end

    #: (Prism::BlockNode) -> Symbol?
    def parameter_of(block)
      parameters = block.parameters
      return unless parameters.is_a?(Prism::BlockParametersNode)

      first = parameters.parameters&.requireds&.first
      first.name if first.is_a?(Prism::RequiredParameterNode)
    end
  end
end
