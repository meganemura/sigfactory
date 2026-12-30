# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # What a reader gives for the elements that a list has kept for it:
  #
  #     orders.select(&:note).map { |order| order.note.upcase }
  #     orders.reject { |order| order.placed_at.nil? }.sort_by(&:placed_at)
  #     Order.where.not(note: nil).find_each { |order| puts order.note.upcase }
  #
  # The first block has asked each element, or the query has, and the checker
  # forgets it with the end of the block. `edits` writes the same question at
  # the head of the next block, as `raise unless(order.note);`, where the
  # checker follows it for a reader that gives one value.
  #
  # Only a question whose answer the text shows counts: a reader, or a chain
  # of them, alone or with `nil?`, `present?`, or `blank?`. Between the two
  # blocks only calls stand that hand on some of the same elements (KEEPS).
  # A query for a column that is no nil says nothing of an association of the
  # name, whose row may be gone. A range of times (`where(placed_at: 1.week.ago..)`)
  # leaves out the rows with no time (`ranged`), and one comparison in SQL with
  # a value (`Order.where("note like '%gift%'")`) the rows with no value
  # (`compared`). A `joins` or a `where.associated` of the
  # association says that the row is there. A scope that the project's texts
  # write once stands for the query it is written with (`scopes`), and so does
  # a method of the same text that is one such chain, called on self (`lists`).
  #
  # It is pure: a call, the names of the associations, and what the calls of
  # the text reach in, the places of its text and what to write there out
  # (LiteralShapes). It knows Prism and nothing of Steep or files.
  module FilteredReaders
    PICKS = %i[select filter find_all reject].freeze #: Array[Symbol]

    # Ruby's methods and those of a query that hand on some of the elements
    # in some order, each as it is.
    KEEPS = %i[
      select filter find_all reject sort sort_by reverse uniq compact to_a first last take drop shuffle
      where order reorder reverse_order limit offset includes preload eager_load joins left_joins distinct references strict_loading readonly lock load records
    ].freeze #: Array[Symbol]

    # The queries that leave the rows out whose association is not there. A
    # `left_joins` of the same one next to them changes nothing of it.
    JOINS = %i[joins associated].freeze #: Array[Symbol]

    # Active Support's methods that give a time or a date, and the ones that give a range from one time to another.
    TIMES = %i[
      ago from_now beginning_of_minute end_of_minute beginning_of_hour end_of_hour beginning_of_day end_of_day at_beginning_of_day at_end_of_day
      at_midnight beginning_of_week end_of_week at_beginning_of_week at_end_of_week beginning_of_month end_of_month at_beginning_of_month at_end_of_month
      beginning_of_quarter end_of_quarter beginning_of_year end_of_year at_beginning_of_year at_end_of_year
    ].freeze #: Array[Symbol]
    SPANS = %i[all_day all_week all_month all_quarter all_year].freeze #: Array[Symbol]

    # The lengths of time that a written number answers (`1.week.ago`).
    LENGTHS = %i[second seconds minute minutes hour hours day days week weeks fortnight fortnights month months year years].freeze #: Array[Symbol]

    # Who has the methods above. A column, or a member of a Struct, may have
    # one of the names too, and hold no value.
    TIMERS = /\A::(?:Date|Time|DateTime|DateAndTime::Calculations|ActiveSupport::(?:TimeWithZone|Duration))#/ #: Regexp

    # What the reader of a column of times or dates gives.
    TIMED = %w[::ActiveSupport::TimeWithZone ::Time ::Date].freeze #: Array[String]

    # What a class of Ruby's, or the time zone, gives for the time it is.
    NOW = %i[now current today].freeze #: Array[Symbol]
    CLOCK = /\A(?:::)?(?:Time|Date|DateTime)(?:\.zone)?\z/ #: Regexp

    # The methods whose block takes an element first.
    TAKES = %i[
      map collect flat_map filter_map each find_each sum sort_by min_by max_by group_by index_by index_with partition any? all? none? count each_with_index each_with_object to_h
      select filter find_all reject find detect uniq to_set
    ].freeze #: Array[Symbol]

    # Who answers these calls: Ruby's lists, and the queries of Active Record
    # and of a model.
    OWNERS = /\A::(?:Array|Enumerable|Set)\z|\A::ActiveRecord::|::(?:ActiveRecord_\w+|_WhereChain)\z/ #: Regexp

    # A scope's body runs on a query, where the project has no method of its
    # own under the names above (`scopes`).
    IN_A_SCOPE = ->(node) { ["::ActiveRecord::Relation##{node.name}"] } #: ^(Prism::CallNode) -> Array[String]

    # One comparison of a column with a value, and nothing else. SQL answers
    # NULL for a row with no value there, and `where` leaves that row out, also
    # where the value handed for the `?` is nil. Any other word of SQL may let
    # the row in (`or`, `is null`, `coalesce`), so it is on no list here.
    COMPARED = /\A\s*"?([a-z_]\w*)"?\s*(?:=|<>|!=|<=?|>=?|\s(?:not\s+)?i?like\s)\s*(?:'[^'\\]*'|\d+|\?)\s*\z/i #: Regexp

    ELEMENT = "_e" #: String

    # What the facts and the texts say of the models: the names of their
    # associations, the methods of each class that are Active Record's own
    # (`::Order.where`, where no class or module of the app has its own), and
    # the query of each scope (`scopes`), the names of the columns whose
    # `placed_at?` is Rails' own, the columns of times whose reader the project
    # does not write, the names of TIMES, SPANS, NOW, and LENGTHS that it does not
    # write, the columns that a comparison in SQL may stand on (`::Order.where note`),
    # and what the one method of a name in the text gives, with the name
    # that the checker has for it.
    Queries = Data.define(
      :associations, #: Set[String]
      :starts, #: Set[String]
      :scopes, #: Hash[Symbol, Prism::CallNode]
      :columns, #: Set[String]
      :readers, #: Set[String]
      :times, #: Set[Symbol]
      :compared, #: Set[String]
      :lists #: ^(Symbol) -> [String, Prism::CallNode]?
    )

    NO_LISTS = ->(_) {} #: ^(Symbol) -> [String, Prism::CallNode]?
    NO_QUERIES = Queries.new(associations: Set.new, starts: Set.new, scopes: {}, columns: Set.new, readers: Set.new, times: Set.new, compared: Set.new, lists: NO_LISTS) #: Queries

    # The class methods of the models that start a query, by the names of the
    # models and of the methods that some class or module of the app defines.
    # @rbs models: Array[String]
    # @rbs own: Set[String]
    #: (Array[String], Set[String]) -> Set[String]
    def self.starts(models, own) = models.flat_map { |model| [*KEEPS, *JOINS, :pluck].filter_map { "::#{model}.#{_1}" unless own.include?(_1.to_s) } }.to_set

    # The query of each scope that the texts write once, by its name:
    #
    #     scope :placed, -> { where.not(placed_at: nil) }
    #
    # defines says whether a method of the name is written somewhere, which
    # may answer in its place.
    # @rbs texts: Hash[String, String]
    # @rbs &defines: (String) -> bool
    #: (Hash[String, String]) { (String) -> bool } -> Hash[Symbol, Prism::CallNode]
    def self.scopes(texts, &defines)
      written = Hash.new { |all, name| all[name] = [] } #: Hash[String, Array[Prism::Node?]]
      texts.each_value do |text|
        next unless text.match?(/\bscope\b/)

        waiting = [Trees.parse(text).value] #: Array[Prism::Node]
        while (node = waiting.shift)
          waiting.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && node.name == :scope && node.receiver.nil?

          name, body = node.arguments&.arguments
          # One whose name the text does not give may be any of them.
          return {} unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

          asked = query(body)
          written[name.unescaped] << (asked unless asked.nil? || names(asked).any?(&defines))
        end
      end
      written.filter_map do |name, bodies|
        only = bodies.first
        [name.to_sym, only] if bodies.size == 1 && only.is_a?(Prism::CallNode) && !defines.call(name)
      end.to_h
    end

    # What a def gives that is a chain of calls and nothing else:
    #
    #     def sent = Order.placed.order(:placed_at)
    #
    # definitions are all that may answer the name in the project. classes says
    # of each class of the booted app whether it ends its line: no class stands
    # below it, and it is no model, whose macros write methods too (`scope`,
    # `has_many`). Only a def on such a class counts, and no def on another
    # class answers a call there.
    # @rbs text: String
    # @rbs path: String
    # @rbs name: Symbol
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs classes: Hash[String, bool]
    #: (String, String, Symbol, Array[Redefined::Definition], Hash[String, bool]) -> [String, Prism::CallNode]?
    def self.list(text, path, name, definitions, classes)
      here, others = definitions.partition { _1.path == path }
      only = here.first
      return unless only && here.one? && only.label == "def" && (owner = only.owners&.first) && only.owners&.one? && classes[owner]
      return unless others.all? { |one| one.label == "def" && one.owners&.all? { classes.key?(_1) && _1 != owner } }

      written = [] #: Array[Prism::Node?]
      waiting = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        written << node.body if node.is_a?(Prism::DefNode) && node.name == name
      end
      body = written.first if written.one?
      given = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
      ["::#{owner}#{only.singleton ? "." : "#"}#{name}", given] if given.is_a?(Prism::CallNode)
    end

    # The one call a lambda's body holds.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.query(node)
      body = node.is_a?(Prism::LambdaNode) ? node.body : nil
      body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
    end
    private_class_method :query

    # The names of a chain of calls.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[String]
    def self.names(node) = node.is_a?(Prism::CallNode) ? [node.name.to_s, *names(node.receiver)] : []
    private_class_method :names

    # Each place is as FilteredLists gives it.
    # @rbs call: Prism::CallNode
    # @rbs queries: Queries
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Queries) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(call, queries, &reached)
      return [] unless (TAKES.include?(call.name) || call.name == :pluck) && call.receiver.is_a?(Prism::CallNode)

      asked = questions(call.receiver, queries, reached)
      return [] if asked.empty?
      return plucked(call, asked, queries, reached) if call.name == :pluck

      case block = call.block
      when Prism::BlockNode
        body = block.body
        name = first_name(block)
        return [] unless name && body.is_a?(Prism::StatementsNode) && (first = body.body.first)

        [FilteredLists.front(first.location, "#{head(asked, name)};")]
      when Prism::BlockArgumentNode
        symbol = block.expression
        from = call.opening_loc
        to = call.closing_loc
        return [] unless symbol.is_a?(Prism::SymbolNode) && symbol.unescaped.match?(/\A[a-z_]\w*[?!]?\z/) && call.arguments.nil? && from && to && from.start_line == to.end_line

        [FilteredLists.over(from.join(to), "{|#{ELEMENT}|#{head(asked, ELEMENT)};#{ELEMENT}.#{symbol.unescaped}}")]
      else []
      end
    end

    # @rbs asked: Array[String]
    # @rbs name: String
    #: (Array[String], String) -> String
    def self.head(asked, name) = "raise unless(#{asked.uniq.map { |question| question.gsub("\0") { name } }.join("&&")})"
    private_class_method :head

    # `Order.where.not(note: nil).pluck(:note)` holds no nil, so `compact`
    # behind it changes nothing.
    # @rbs call: Prism::CallNode
    # @rbs asked: Array[String]
    # @rbs queries: Queries
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Array[String], Queries, ^(Prism::CallNode) -> Array[String]) -> Array[FilteredLists::place]
    def self.plucked(call, asked, queries, reached)
      only, *more = call.arguments&.arguments || []
      return [] unless only.is_a?(Prism::SymbolNode) && more.empty? && call.block.nil? && known?(call, queries, reached) && (asked & ["!\0.#{only.unescaped}.nil?", "\0.#{only.unescaped}"]).any?

      [FilteredLists.behind(call.location, "#{call.safe_navigation? ? "&." : "."}compact")]
    end
    private_class_method :plucked

    # What the calls in front have asked of each element, each question with
    # "\0" for the element.
    # @rbs node: Prism::Node?
    # @rbs queries: Queries
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::Node?, Queries, ^(Prism::CallNode) -> Array[String]) -> Array[String]
    def self.questions(node, queries, reached)
      found = [] #: Array[String]
      # @type var node: Prism::Node?
      while node.is_a?(Prism::CallNode)
        if (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && node.block.nil? && (list = queries.lists.call(node.name))
          name = node.name
          return found unless reached.call(node).uniq == [list.first]

          return found + questions(list.last, queries.with(lists: ->(other) { queries.lists.call(other) unless other == name }), reached)
        elsif queries.scopes.key?(node.name)
          break unless of_model?(node, reached)

          found.concat(questions(queries.scopes[node.name], queries.with(scopes: queries.scopes.except(node.name)), IN_A_SCOPE))
        else
          break unless [:not, *JOINS, *KEEPS].include?(node.name) && known?(node, queries, reached)

          found.concat(columns(node, queries.associations)) if node.name == :not
          found.concat(ranged(node, queries, reached)) if node.name == :where
          found.concat(compared(node, queries.compared, reached)) if node.name == :where
          found.concat(joined(node, queries.associations)) if JOINS.include?(node.name)
          found.concat(filled(picked(node), queries.columns)) if PICKS.include?(node.name)
        end
        node = node.receiver
      end
      found
    end
    private_class_method :questions

    # @rbs node: Prism::CallNode
    # @rbs queries: Queries
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Queries, ^(Prism::CallNode) -> Array[String]) -> bool
    def self.known?(node, queries, reached)
      names = reached.call(node)
      !names.empty? && names.all? { queries.starts.include?(_1) || OWNERS.match?(_1.split(/[#.](?=[^#.]*\z)/).first.to_s) }
    end
    private_class_method :known?

    # Whether a model or a query answers a call by a scope's name, and none of
    # Ruby's own classes.
    # @rbs node: Prism::CallNode
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, ^(Prism::CallNode) -> Array[String]) -> bool
    def self.of_model?(node, reached)
      names = reached.call(node)
      !names.empty? && names.none? { _1.match?(/\A::(?:Array|Enumerable|Hash|Set|Object|Kernel|BasicObject)[#.]/) }
    end
    private_class_method :of_model?

    # The associations that `joins(:customer)` or `where.associated(:customer)`
    # names, whose rows are there.
    # @rbs node: Prism::CallNode
    # @rbs associations: Set[String]
    #: (Prism::CallNode, Set[String]) -> Array[String]
    def self.joined(node, associations)
      (node.arguments&.arguments || []).filter_map { "!\0.#{_1.unescaped}.nil?" if _1.is_a?(Prism::SymbolNode) && associations.include?(_1.unescaped) }
    end
    private_class_method :joined

    # The column that `where.not(note: nil)` asks for. With two of them, a row
    # may still lack one.
    # @rbs node: Prism::CallNode
    # @rbs associations: Set[String]
    #: (Prism::CallNode, Set[String]) -> Array[String]
    def self.columns(node, associations)
      only, *more = node.arguments&.arguments || []
      return [] unless only.is_a?(Prism::KeywordHashNode) && more.empty? && only.elements.one?

      pair = only.elements.first
      return [] unless pair.is_a?(Prism::AssocNode) && pair.value.is_a?(Prism::NilNode) && (key = pair.key).is_a?(Prism::SymbolNode)

      name = key.unescaped
      name.match?(/\A[a-z_]\w*\z/) && !associations.include?(name) ? ["!\0.#{name}.nil?"] : []
    end
    private_class_method :columns

    # The columns that `where(placed_at: 1.week.ago..)` asks to lie in a range
    # of times. SQL finds no row for a column with no value there, while a range
    # with no end at all finds every row, so one end has to show a time. A
    # `**more` may give the column another value, and so may a second pair.
    # @rbs node: Prism::CallNode
    # @rbs queries: Queries
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Queries, ^(Prism::CallNode) -> Array[String]) -> Array[String]
    def self.ranged(node, queries, reached)
      only, *more = node.arguments&.arguments || []
      return [] unless only.is_a?(Prism::KeywordHashNode) && more.empty?

      pairs = only.elements.filter_map { |pair| [pair.key, pair.value] if pair.is_a?(Prism::AssocNode) }
      names = pairs.filter_map { |key, _| key.unescaped if key.is_a?(Prism::SymbolNode) }
      return [] unless names.uniq.size == only.elements.size

      names.zip(pairs).filter_map { |name, pair| "!\0.#{name}.nil?" if pair && queries.readers.include?(name) && span?(pair.last, queries.times, reached) }
    end
    private_class_method :ranged

    # The column that `Order.where("note like '%gift%'")` compares. The call
    # stands on the model itself, whose column the name is then: behind a
    # `joins` it may be one of another table.
    # @rbs node: Prism::CallNode
    # @rbs columns: Set[String]
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Set[String], ^(Prism::CallNode) -> Array[String]) -> Array[String]
    def self.compared(node, columns, reached)
      text, value, *more = node.arguments&.arguments || []
      return [] unless text.is_a?(Prism::StringNode) && more.empty? && node.block.nil? && [Prism::ConstantReadNode, Prism::ConstantPathNode].include?(node.receiver.class)
      return [] if value.is_a?(Prism::SplatNode) || value.is_a?(Prism::KeywordHashNode) || text.unescaped.count("?") != (value ? 1 : 0)

      name = text.unescaped[COMPARED, 1] or return []
      names = reached.call(node)
      names.any? && names.all? { columns.include?("#{_1} #{name}") } ? ["!\0.#{name}.nil?"] : []
    end
    private_class_method :compared

    # @rbs node: Prism::Node
    # @rbs times: Set[Symbol]
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::Node, Set[Symbol], ^(Prism::CallNode) -> Array[String]) -> bool
    def self.span?(node, times, reached)
      case node
      when Prism::RangeNode then [node.left, node.right].any? { time?(_1, times, reached) }
      when Prism::ParenthesesNode
        inner = node.body
        inner.is_a?(Prism::StatementsNode) && inner.body.one? && (only = inner.body.first) ? span?(only, times, reached) : false
      when Prism::CallNode then SPANS.include?(node.name) && timed?(node, times, reached)
      else false
      end
    end
    private_class_method :span?

    # Whether the text shows a time or a date, and no nil.
    # @rbs node: Prism::Node?
    # @rbs times: Set[Symbol]
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::Node?, Set[Symbol], ^(Prism::CallNode) -> Array[String]) -> bool
    def self.time?(node, times, reached)
      return false unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && (from = node.receiver)
      return time?(from, times, reached) if %i[+ -].include?(node.name)
      return times.include?(node.name) && CLOCK.match?(from.slice) if NOW.include?(node.name)

      TIMES.include?(node.name) && timed?(node, times, reached)
    end
    private_class_method :time?

    # Whether a time, a date, or a length of time answers the call: the text
    # writes one in front of it, or the checker knows it for one.
    # @rbs node: Prism::CallNode
    # @rbs times: Set[Symbol]
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Set[Symbol], ^(Prism::CallNode) -> Array[String]) -> bool
    def self.timed?(node, times, reached)
      return false unless times.include?(node.name) && !node.safe_navigation? && (from = node.receiver)
      return true if time?(from, times, reached)
      return true if from.is_a?(Prism::CallNode) && from.receiver.is_a?(Prism::IntegerNode) && LENGTHS.include?(from.name) && times.include?(from.name)

      names = reached.call(node)
      !names.empty? && names.all? { TIMERS.match?(_1) }
    end
    private_class_method :timed?

    # The questions with the column in place of `order.placed_at?`, which
    # finds it filled.
    # @rbs asked: Array[String]
    # @rbs columns: Set[String]
    #: (Array[String], Set[String]) -> Array[String]
    def self.filled(asked, columns) = asked.map { |question| (column = question[/\A\0[&.\w]*\.(\w+)\?\z/, 1]) && columns.include?(column) ? question.delete_suffix("?") : question }
    private_class_method :filled

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def self.picked(node)
      return [] if node.arguments

      kept = node.name != :reject
      case block = node.block
      when Prism::BlockArgumentNode
        symbol = block.expression
        return [] unless symbol.is_a?(Prism::SymbolNode) && symbol.unescaped.match?(/\A[a-z_]\w*\??\z/)

        [kept ? "\0.#{symbol.unescaped}" : "!\0.#{symbol.unescaped}"]
      when Prism::BlockNode
        body = block.body
        name = first_name(block)
        return [] unless name && body.is_a?(Prism::StatementsNode) && body.body.one? && (test = body.body.first)

        asked(test, name, kept)
      else []
      end
    end
    private_class_method :picked

    # The questions that a test has answered with yes, or with no.
    # @rbs test: Prism::Node
    # @rbs name: String
    # @rbs yes: bool
    #: (Prism::Node, String, bool) -> Array[String]
    def self.asked(test, name, yes)
      case test
      when Prism::AndNode then return yes ? asked(test.left, name, yes) + asked(test.right, name, yes) : []
      when Prism::OrNode then return yes ? [] : asked(test.left, name, yes) + asked(test.right, name, yes)
      when Prism::ParenthesesNode
        inner = test.body
        return inner.is_a?(Prism::StatementsNode) && inner.body.one? && (only = inner.body.first) ? asked(only, name, yes) : []
      when Prism::CallNode
        inner = test.receiver
        # `note&.!` is nil for nil and false for a value, so it says nothing.
        return test.safe_navigation? ? [] : asked(inner, name, !yes) if test.name == :! && inner

        # `note&.blank?` is nil for nil, so its no says nothing.
        return [] if test.safe_navigation? && !yes && reader(inner, name)
        if test.arguments.nil? && test.block.nil? && (read = reader(inner, name))
          return [read] if test.name == (yes ? :present? : :blank?)
          return ["!#{read}.nil?"] if test.name == :nil? && !yes
        end
      end
      read = reader(test, name) or return []
      [yes ? read : "!#{read}"]
    end
    private_class_method :asked

    # The text of a chain of readers on the element.
    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> String?
    def self.reader(node, name)
      return unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && node.opening_loc.nil? && node.name.match?(/\A[a-z_]\w*\??\z/)

      inner = node.receiver or return
      on = element?(inner, name) ? "\0" : reader(inner, name)
      "#{on}#{node.safe_navigation? ? "&." : "."}#{node.name}" if on
    end
    private_class_method :reader

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.element?(node, name) = (node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::ItLocalVariableReadNode)) && node.slice == name
    private_class_method :element?

    # The name of a block's first parameter, where it is a plain one.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> String?
    def self.first_name(block)
      case parameters = block.parameters
      when Prism::ItParametersNode then "it"
      when Prism::NumberedParametersNode then "_1" if parameters.maximum == 1
      when Prism::BlockParametersNode
        first = parameters.parameters&.requireds&.first
        first.name.to_s if first.is_a?(Prism::RequiredParameterNode)
      end
    end
    private_class_method :first_name
  end
end
