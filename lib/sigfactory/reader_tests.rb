# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "changed_reads"
require_relative "diagnosis"
require_relative "parameters"
require_relative "safe_navigation"
require_relative "trees"

module Sigfactory
  # Finds the tests that speak of a reader without naming it alone: `hat&.worn`
  # holds only where `hat` is not nil, and so does `rotated?` where its body
  # is `rotated_at.present?`. The checkers follow neither to a later read of
  # the reader, and refuse `hat.name` there. The same goes for a local, and
  # for a test that asks more of what `&.` gave, as `hat&.name.present?` or
  # `hat&.kind == "top"` (SafeNavigation).
  #
  # `placed_at?`, which Rails gives each column, is a test of that kind too:
  # it reads the column and gives true for no nil.
  #
  # It decides nothing about the flow. For such a test C it gives an
  # expression R, `hat` or the body of `rotated?`, that is true wherever C
  # is, so `R && C` says what C says. Where C is true on a nil, as
  # `hat&.name.blank?` is, `hat.nil? || C` does. The caller has the checker read the
  # file with R written in front of C, and a refusal of a nil that is gone
  # there was wrong (`gone`). Every way around the test, an ensure, a loop,
  # another branch, is then the checker's to follow, as for `hat && ...`
  # that the app writes itself.
  #
  # What the checker does not follow keeps the refusal: a change of the
  # record between the test and the read, by ChangedReads on the same text,
  # and a read in a block or a lambda that does not hold the test, which may
  # run later or on another object.
  #
  # It is pure: the app's Ruby texts, the calls the checker found in them,
  # and the diagnostics in; the places out. It knows Prism, and nothing of
  # Steep or files.
  module ReaderTests
    # An expression to write in front of a test: the line, the column in
    # characters, the text with its `&&` or `||`, the byte offset of the test, the
    # first one of the code that runs after it, which a modifier writes ahead
    # of the test, the def it is in, and the innermost block around it, each
    # by byte offsets.
    Place = Data.define(
      :line, #: Integer
      :column, #: Integer
      :text, #: String
      :offset, #: Integer
      :from, #: Integer
      :first, #: Integer
      :last, #: Integer
      :block #: Range[Integer]?
    )

    # The classes in RBS alone that Signatures writes for the params of a
    # controller, whose `[]` gives a String for a segment of the path.
    SEGMENTS = "::Sigfactory::RouteParameters::" #: String

    # The nodes whose body runs later or on another object.
    BLOCKS = [Prism::BlockNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # The questions that a value answers, which holds no record.
    ASKS = /\A::(?:Date|DateTime|Time|DateAndTime::Calculations|ActiveSupport::TimeWithZone|ActiveSupport::Duration|Integer|Float|BigDecimal|Rational|Numeric|String|Symbol|Comparable|Kernel|Object|NilClass|TrueClass|FalseClass)#\w+\?\z/ #: Regexp

    # The places of each file that has any, only in the defs that hold a
    # refusal of a nil after the test. changes_nothing says whether a call
    # of the methods with these names changes nothing the test could speak
    # of, and body gives the def the checker reached by its name, where no
    # other def can answer. queries are the declarations of the `placed_at?`
    # that Rails gives the columns, where no code of the app may stand in.
    # @rbs files: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs pure: Set[String]
    # @rbs found: Array[Diagnostic]
    # @rbs changes_nothing: ^(Array[String]) -> bool
    # @rbs body: ^(String) -> Prism::DefNode?
    # @rbs queries: Set[String]
    #: (Hash[String, String], Array[Parameters::Call], Set[String], Array[Diagnostic], ^(Array[String]) -> bool, ^(String) -> Prism::DefNode?, ?Set[String]) -> Hash[String, Array[Place]]
    def self.of(files, calls, pure, found, changes_nothing, body, queries = Set.new)
      nils = found.select { nil?(_1) }.group_by(&:path)
      by_place = ChangedReads.places(calls.select { nils.key?(_1.path) })
      return {} if nils.empty?

      safe = SafeNavigation.new(files.values)
      nils.filter_map do |path, rows|
        text = files[path] or next
        places = Code.new(path, text, by_place, pure, rows.map(&:line), changes_nothing, body, safe, queries).places
        # `a && b c` is no Ruby, and a text the checker cannot read refuses nothing.
        places = places.select { Trees.parse(written(text, [_1])).success? } unless Trees.parse(written(text, places)).success?
        [path, places] unless places.empty?
      end.to_h
    end

    # The places in turns, in each of which a def has places in one block
    # alone, or outside of all. A read in a block that is kept runs later,
    # so the checker must show it from a test in that block, with no word of
    # the ones around it, which it would take to hold there too.
    # @rbs places: Hash[String, Array[Place]]
    #: (Hash[String, Array[Place]]) -> Array[Hash[String, Array[Place]]]
    def self.turns(places)
      turns = [] #: Array[Hash[String, Array[Place]]]
      places.each do |path, rows|
        rows.group_by(&:first).each_value do |inside|
          inside.group_by(&:block).each_value.with_index { |same, index| ((turns[index] ||= {})[path] ||= []).concat(same) }
        end
      end
      turns
    end

    # The app's instance methods that one def alone gives, by declaration as
    # the checker names it. A name that two defs of the app have is not
    # here: the object may be of a class that holds the other.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, [String, Prism::DefNode]]
    def self.single_defs(texts)
      found = {} #: Hash[Symbol, Array[[String, String, Prism::DefNode]]]
      texts.each { |path, text| gather_defs(Trees.parse(text).value, [], path, found) }
      found.values.select { _1.size == 1 }.flatten(1).to_h { |owner, path, node| ["::#{owner}##{node.name}", [path, node]] }
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs path: String
    # @rbs found: Hash[Symbol, Array[[String, String, Prism::DefNode]]]
    #: (Prism::Node, Array[String], String, Hash[Symbol, Array[[String, String, Prism::DefNode]]]) -> void
    def self.gather_defs(node, nesting, path, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode then nesting += [node.constant_path.slice.delete_prefix("::")]
      when Prism::DefNode then (found[node.name] ||= []) << [nesting.join("::"), path, node] unless node.receiver
      end
      node.compact_child_nodes.each { gather_defs(_1, nesting, path, found) }
    end

    # Whether the checker refused the code for a nil.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.nil?(diagnostic) = diagnostic.id.start_with?("Ruby::") && diagnostic.message.match?(/\bnil\b/)

    # The text with each place's expression in front of its test. No line
    # moves.
    # @rbs text: String
    # @rbs places: Array[Place]
    #: (String, Array[Place]) -> String
    def self.written(text, places)
      bytes = text.b
      # What a branch of a case begins with goes in front of a test there.
      places.sort_by { [-_1.offset, _1.text.end_with?("; ") ? 1 : 0] }.each { bytes.insert(_1.offset, _1.text.b) }
      bytes.force_encoding(text.encoding)
    end

    # The refusals of a nil that the checker takes back once it reads the
    # expressions: after holds what it said of the written texts, and
    # changed the reads whose record can change in between there, both by
    # path. A def with such a read that the file as it is does not have
    # keeps all of its refusals.
    # @rbs text: String
    # @rbs places: Array[Place]
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    # @rbs changed: Array[Integer]
    #: (String, Array[Place], Array[Diagnostic], Array[Diagnostic], Array[Integer]) -> Array[Diagnostic]
    def self.gone(text, places, before, after, changed)
      root = Trees.parse(text).value
      starts = [0] #: Array[Integer]
      text.each_line { starts << (starts.last || 0) + _1.bytesize }
      lines = text.lines
      left = after.to_set { [_1.line, _1.column, _1.id] }
      before.select do |row|
        next false unless nil?(row)

        shift = places.select { _1.line == row.line && _1.column <= row.column }.sum { _1.text.length }
        next false if left.include?([row.line, row.column + shift, row.id])

        at = starts.fetch(row.line - 1, 0) + (lines[row.line - 1] || "")[0, row.column].to_s.bytesize
        around = places.select { at.between?(_1.first, _1.last) && _1.from <= at }
        next false if around.empty?

        block = blocks_around(root, at).last
        next false unless around.any? { _1.block == block }

        around.none? do |place|
          first = text.byteslice(0, place.first).to_s.count("\n") + 1
          last = text.byteslice(0, place.last).to_s.count("\n") + 1
          changed.any? { _1.between?(first, last) }
        end
      end
    end

    # What the checker says of a def only once a refusal there is gone, each
    # with its column in the text as it is. It gives a refused call no type, so in `hat.maker.nmae` the
    # nil of `hat` is all it speaks of, and what comes behind would be lost.
    # @rbs text: String
    # @rbs places: Array[Place]
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    # @rbs gone: Array[Diagnostic]
    #: (String, Array[Place], Array[Diagnostic], Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def self.behind(text, places, before, after, gone)
      known = before.to_set { [_1.line, _1.column, _1.id] }
      spans = places.map { |place| [place.first, place.last].map { text.byteslice(0, _1).to_s.count("\n") + 1 } }.uniq #: Array[Array[Integer]]
      after.filter_map do |row|
        column = column_in(places, row) or next
        next if known.include?([row.line, column, row.id])
        next if gone.none? { |left| ([left.line, left.column] <=> [row.line, column]) == -1 && spans.any? { |first, last| [left, row].all? { _1.line.between?(first, last) } } }

        row.with(column:)
      end
    end

    # The calls, where one that had no type for a nil is known by another
    # that says the same: one of the name on its line, on the type without
    # the nil, or the one the checker found in the written text.
    # @rbs calls: Array[Parameters::Call]
    # @rbs seen: Array[Parameters::Call]
    #: (Array[Parameters::Call], ?Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.filled(calls, seen = [])
      told = seen.group_by { [_1.path, _1.line, _1.name] }.transform_values { without_nils(_1) }
      calls.group_by { [_1.path, _1.line, _1.name] }.flat_map do |key, rows|
        rows = without_nils(rows)
        rows.any? { _1.reached.empty? } ? told.fetch(key, rows) : rows
      end
    end

    # @rbs rows: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.without_nils(rows)
      typed = rows.reject { _1.reached.empty? }.to_set { _1.receiver_type.to_s }
      rows.reject { |row| row.reached.empty? && (type = row.receiver_type.to_s[/\A\((.+) \| nil\)\z/, 1]) && typed.include?(type) }
    end
    private_class_method :without_nils

    # The column of the diagnostic without the expressions written on its
    # line, nil for one in such an expression.
    # @rbs places: Array[Place]
    # @rbs row: Diagnostic
    #: (Array[Place], Diagnostic) -> Integer?
    def self.column_in(places, row)
      places.select { _1.line == row.line }.sort_by(&:column).reduce(row.column) do |column, place|
        next column if column < place.column
        return if column < place.column + place.text.length

        column - place.text.length
      end
    end

    # The blocks and lambdas around a byte offset, the outermost first.
    # @rbs root: Prism::Node
    # @rbs offset: Integer
    #: (Prism::Node, Integer) -> Array[Range[Integer]]
    def self.blocks_around(root, offset)
      found = [] #: Array[Range[Integer]]
      queue = [root] #: Array[Prism::Node]
      while (node = queue.pop)
        range = node.location.start_offset...node.location.end_offset
        found << range if BLOCKS.any? { _1 === node }
        inside = node.compact_child_nodes.find { offset.between?(_1.location.start_offset, _1.location.end_offset - 1) } #: Prism::Node?
        inside ||= heredoc_around(node, offset)
        queue << inside if inside
      end
      found
    end

    # A heredoc's text lies outside its node, on the lines after it.
    # @rbs node: Prism::Node
    # @rbs offset: Integer
    #: (Prism::Node, Integer) -> Prism::Node?
    def self.heredoc_around(node, offset)
      queue = node.compact_child_nodes
      while (inner = queue.shift)
        if inner.is_a?(Prism::InterpolatedStringNode) && (part = inner.parts.find { offset.between?(_1.location.start_offset, _1.location.end_offset - 1) })
          return part
        end

        queue.concat(inner.compact_child_nodes)
      end
    end

    # One file's tests.
    class Code
      # @rbs @path: String
      # @rbs @root: Prism::Node
      # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs @pure: Set[String]
      # @rbs @lines: Array[Integer]
      # @rbs @changes_nothing: ^(Array[String]) -> bool
      # @rbs @body: ^(String) -> Prism::DefNode?
      # @rbs @safe: SafeNavigation
      # @rbs @queries: Set[String]
      # @rbs @queried: Set[String]

      # @rbs path: String
      # @rbs text: String
      # @rbs calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs pure: Set[String]
      # @rbs lines: Array[Integer]
      # @rbs changes_nothing: ^(Array[String]) -> bool
      # @rbs body: ^(String) -> Prism::DefNode?
      # @rbs safe: SafeNavigation
      # @rbs queries: Set[String]
      #: (String, String, Hash[[String, Integer, String], Array[Parameters::Call]], Set[String], Array[Integer], ^(Array[String]) -> bool, ^(String) -> Prism::DefNode?, SafeNavigation, Set[String]) -> void
      def initialize(path, text, calls, pure, lines, changes_nothing, body, safe, queries)
        @path = path
        @root = Trees.parse(text).value
        @calls = calls
        @pure = pure
        @lines = lines
        @changes_nothing = changes_nothing
        @body = body
        @safe = safe
        @queries = queries
        @queried = queries.to_set { _1.split("#").last.to_s }
      end

      #: () -> Array[Place]
      def places
        found = [] #: Array[Place]
        each_def(@root) do |definition|
          location = definition.location
          next if @lines.none? { _1.between?(location.start_line, location.end_line) }

          locals = locals_in(definition)
          tests_in(definition.body, nil, nil) do |test, block, from, joined|
            from ||= test.location
            next if @lines.none? { _1.between?(from.start_line, location.end_line) }

            behind = filled(test, locals, joined)
            if behind
              place = test.location
              found << Place.new(line: place.end_line, column: place.end_character_column, text: behind, offset: place.end_offset, from: from.start_offset, first: location.start_offset, last: location.end_offset, block: block)
            end
            said = (said_by(test, locals, joined) unless behind) || readers_of(test, locals, joined) or next
            found << Place.new(line: test.location.start_line, column: test.location.start_character_column, text: said,
                               offset: test.location.start_offset, from: from.start_offset, first: location.start_offset, last: location.end_offset, block: block)
          end
          branches_in(definition.body, nil) do |value, branch, body, block|
            next if @lines.none? { _1.between?(body.start_line, body.end_line) }

            read = not_nil(value, @safe.chosen(value, branch), locals)
            next if read.empty?

            found << Place.new(line: body.start_line, column: body.start_character_column, text: read.map { "raise if #{_1}.nil?; " }.join,
                               offset: body.start_offset, from: body.start_offset, first: location.start_offset, last: location.end_offset, block: block)
          end
        end
        found
      end

      private

      # The outermost defs; a def in a def reads its own self.
      # @rbs node: Prism::Node
      # @rbs &block: (Prism::DefNode) -> void
      #: (Prism::Node) { (Prism::DefNode) -> void } -> void
      def each_def(node, &block)
        return yield(node) if node.is_a?(Prism::DefNode)

        node.compact_child_nodes.each { each_def(_1, &block) }
      end

      # The calls that are the condition of an if, unless, while, or until,
      # or a side of `&&` or `||` in one or on its own, each with the innermost
      # block around it, where the test is a modifier's, the location of
      # the code it guards, and what it is a side of. There `R && C` can stand
      # for C with no parentheses, but for `||` in a side of `&&`, and nothing
      # asks which false value C gave.
      # @rbs node: Prism::Node?
      # @rbs block: Range[Integer]?
      # @rbs from: Prism::Location?
      # @rbs &found: (Prism::CallNode, Range[Integer]?, Prism::Location?, Symbol?) -> void
      #: (Prism::Node?, Range[Integer]?, Prism::Location?) { (Prism::CallNode, Range[Integer]?, Prism::Location?, Symbol?) -> void } -> void
      def tests_in(node, block, from, &found)
        return if node.nil? || node.is_a?(Prism::DefNode)

        block = node.location.start_offset...node.location.end_offset if BLOCKS.any? { _1 === node }
        sides =
          case node
          when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode then [node.predicate]
          when Prism::AndNode, Prism::OrNode then [node.left, node.right]
          else [] #: Array[Prism::Node]
          end
        test = node.predicate if node.is_a?(Prism::IfNode) || node.is_a?(Prism::UnlessNode)
        guarded = node.statements&.location if node.is_a?(Prism::IfNode) || node.is_a?(Prism::UnlessNode)
        guarded = nil if guarded && test && guarded.start_offset > test.location.start_offset
        side_of = node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode)
        joined = node.is_a?(Prism::AndNode) ? :and : :or if side_of
        sides.each { |side| yield(side, block, guarded || (from if side_of), joined) if side.is_a?(Prism::CallNode) }
        node.compact_child_nodes.each do |child|
          # The sides of a modifier's test guard what the modifier does.
          inner = guarded && child.equal?(test) ? guarded : (from if side_of)
          tests_in(child, block, inner, &found)
        end
      end

      # Each branch of a `case` that does something, with the value of the
      # case, the place of what it does, and the innermost block around it.
      # @rbs node: Prism::Node?
      # @rbs block: Range[Integer]?
      # @rbs &found: (Prism::Node, Prism::WhenNode, Prism::Location, Range[Integer]?) -> void
      #: (Prism::Node?, Range[Integer]?) { (Prism::Node, Prism::WhenNode, Prism::Location, Range[Integer]?) -> void } -> void
      def branches_in(node, block, &found)
        return if node.nil? || node.is_a?(Prism::DefNode)

        block = node.location.start_offset...node.location.end_offset if BLOCKS.any? { _1 === node }
        if node.is_a?(Prism::CaseNode) && (value = node.predicate)
          node.conditions.each do |branch|
            body = branch.statements&.location
            yield(value, branch, body, block) if body
          end
        end
        node.compact_child_nodes.each { branches_in(_1, block, &found) }
      end

      # What to write in front of a test that calls a method of a model whose
      # name alone says what it holds for, or in front of one that asks for
      # its no.
      # @rbs test: Prism::CallNode
      # @rbs locals: Set[Symbol]
      # @rbs joined: Symbol?
      #: (Prism::CallNode, Set[Symbol], Symbol?) -> String?
      def said_by(test, locals, joined)
        return (column_of(test, locals) || body_of(test, locals))&.then { "#{_1} && " } unless test.name == :!

        inner = test.receiver
        return unless inner.is_a?(Prism::CallNode) && joined != :and && test.message != "not" && !test.safe_navigation?

        (column_of(inner, locals) || body_of(inner, locals))&.then { "!(#{_1}) || " }
      end

      # What to write behind `order&.placed_at?`. The checker forgets the
      # column with the call, so in front of it the column would say nothing.
      # @rbs test: Prism::CallNode
      # @rbs locals: Set[Symbol]
      # @rbs joined: Symbol?
      #: (Prism::CallNode, Set[Symbol], Symbol?) -> String?
      def filled(test, locals, joined)
        return column_of(test, locals)&.then { " && #{_1}" } if test.safe_navigation?

        inner = test.receiver
        return unless test.name == :! && test.message != "not" && !test.safe_navigation? && inner.is_a?(Prism::CallNode) && inner.safe_navigation? && joined != :and

        column_of(inner, locals)&.then { " || !#{_1}" }
      end

      # The column that `placed_at?` or `order&.placed_at?` finds filled, as
      # a test that says so.
      # @rbs test: Prism::CallNode
      # @rbs locals: Set[Symbol]
      #: (Prism::CallNode, Set[Symbol]) -> String?
      def column_of(test, locals)
        return unless test.arguments.nil? && test.block.nil? && test.opening_loc.nil?

        names = reached(test)
        return if names.empty? || !names.all? { @queries.include?(_1) }

        column = test.name.to_s.delete_suffix("?")
        receiver = test.receiver
        return (column unless locals.include?(column.to_sym)) if receiver.nil? || receiver.is_a?(Prism::SelfNode)

        above = reader_in(receiver, locals)
        "#{above}.#{column}" if above
      end

      # What to write in front of a test that a nil under a `&.` in it
      # settles: the readers R that are not nil where the test is true, or
      # `R.nil?` for each where it is true on a nil. Nothing the test calls
      # may change what a reader gives; a local is what it was.
      # @rbs test: Prism::CallNode
      # @rbs locals: Set[Symbol]
      # @rbs joined: Symbol?
      #: (Prism::CallNode, Set[Symbol], Symbol?) -> String?
      def readers_of(test, locals, joined)
        return if test.message == "not"

        segments = segments(test)
        on_nil, receivers = @safe.settled(test, segments) || return
        return if on_nil && joined == :and

        read = not_nil(test, receivers, locals, segments)
        return if read.empty?

        on_nil ? read.map { "#{_1}.nil? || " }.join : read.map { "#{_1} && " }.join
      end

      # The reads of params, on a side of a compare in a test, that give a
      # segment of the request's path, which no route matches empty
      # (Reflect::RouteSegments). The checker says so by the String that the
      # compare is handed: any other key is untyped.
      # @rbs node: Prism::Node
      # @rbs found: Set[Prism::Node]
      #: (Prism::Node, ?Set[Prism::Node]) -> Set[Prism::Node]
      def segments(node, found = Set.new.compare_by_identity)
        if node.is_a?(Prism::CallNode) && %i[== !=].include?(node.name)
          rows = @calls.fetch([@path, node.location.start_line, node.name.to_s], [])
          given = node.arguments&.arguments&.first
          found << given if given && segment?(given) && !rows.empty? && rows.all? { _1.arguments.map(&:last) == ["::String"] }
          receiver = node.receiver
          found << receiver if receiver && segment?(receiver) && !rows.empty? && rows.all? { _1.receiver_type == "::String" }
        end
        node.compact_child_nodes.each { segments(_1, found) }
        found
      end

      # Whether the node reads the params of a controller whose routes give
      # it a key.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def segment?(node)
        return false unless node.is_a?(Prism::CallNode) && node.name == :[] && (params = node.receiver).is_a?(Prism::CallNode)

        reached = reached(node)
        params.name == :params && params.receiver.nil? && !reached.empty? && reached.all? { _1.start_with?(SEGMENTS) }
      end

      # The receivers as readers that say the same after the test.
      # @rbs test: Prism::Node
      # @rbs receivers: Array[Prism::Node]
      # @rbs locals: Set[Symbol]
      # @rbs segments: Set[Prism::Node] -- reads of params, which change nothing
      #: (Prism::Node, Array[Prism::Node], Set[Symbol], ?Set[Prism::Node]) -> Array[String]
      def not_nil(test, receivers, locals, segments = Set.new)
        quiet = nil #: bool?
        receivers.filter_map do |receiver|
          next receiver.slice if receiver.is_a?(Prism::LocalVariableReadNode)

          reader = reader_in(receiver, locals) or next
          quiet = quiet?(test, segments) if quiet.nil?
          reader if quiet
        end.uniq
      end

      # A local, a reader of self, or a chain of readers on one of them, with
      # `.` for each `&.`, since a reader before it in the text rules its nil
      # out.
      # @rbs node: Prism::Node?
      # @rbs locals: Set[Symbol]
      #: (Prism::Node?, Set[Symbol]) -> String?
      def reader_in(node, locals)
        return node.slice if node.is_a?(Prism::LocalVariableReadNode)
        return unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && node.opening_loc.nil?
        return unless reached(node).any? { @pure.include?(_1) }
        return (node.name.to_s unless locals.include?(node.name)) if node.receiver.nil?

        above = reader_in(node.receiver, locals)
        "#{above}.#{node.name}" if above
      end

      # Whether no call of the test changes what a reader gives. What nil and
      # plain values answer, as `present?`, changes nothing, and neither does
      # what Ruby's and Active Support's own values ask of themselves, as
      # `past?`.
      # @rbs node: Prism::Node
      # @rbs segments: Set[Prism::Node] -- as not_nil takes it
      #: (Prism::Node, ?Set[Prism::Node]) -> bool
      def quiet?(node, segments = Set.new)
        return true if segments.include?(node)

        plain = node.is_a?(Prism::CallNode) && !node.safe_navigation? && SafeNavigation::ANSWERS.fetch(NilClass).include?(node.name)
        if node.is_a?(Prism::CallNode) && !plain && !SafeNavigation::COMPARES.include?(node.name)
          names = reached(node)
          return false if names.empty? || !(names.all? { ASKS.match?(_1) } || @changes_nothing.(names))
        end
        node.compact_child_nodes.all? { quiet?(_1, segments) }
      end

      # The body of a test that calls a method of self with no argument,
      # where that body is one expression on one line that means the same
      # here: it writes nothing, names no constant, whose value follows from
      # where the text stands, and calls nothing on self by a name that is a
      # local here.
      # @rbs test: Prism::CallNode
      # @rbs locals: Set[Symbol]
      #: (Prism::CallNode, Set[Symbol]) -> String?
      def body_of(test, locals)
        return unless bare?(test)

        names = reached(test).uniq
        return unless names.size == 1 && @changes_nothing.(names)

        definition = @body.(names.first.to_s) or return
        statements = definition.body
        return unless definition.parameters.nil? && statements.is_a?(Prism::StatementsNode) && statements.body.size == 1

        expression = statements.body.first or return
        return unless plain?(expression, locals) && !expression.slice.include?("\n")

        "(#{told(expression, locals)})"
      end

      # The text of a body with the column in front of each `placed_at?` that
      # stands where only yes or no counts.
      # @rbs node: Prism::Node
      # @rbs locals: Set[Symbol]
      #: (Prism::Node, Set[Symbol]) -> String
      def told(node, locals)
        case node
        when Prism::AndNode, Prism::OrNode then "#{told(node.left, locals)} #{node.is_a?(Prism::AndNode) ? "&&" : "||"} #{told(node.right, locals)}"
        when Prism::ParenthesesNode
          body = node.body
          only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
          only ? "(#{told(only, locals)})" : node.slice
        when Prism::CallNode
          # The body may stand in another file, whose calls are not at hand.
          # Self is the same there and here.
          column = node.name.to_s.delete_suffix("?")
          bare?(node) && @queried.include?(node.name.to_s) && !locals.include?(column.to_sym) ? "(#{column} && #{node.slice})" : node.slice
        else node.slice
        end
      end

      # A call on self with nothing passed.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def bare?(node) = node.receiver.nil? && node.arguments.nil? && node.block.nil? && node.opening_loc.nil?

      # @rbs node: Prism::Node
      # @rbs locals: Set[Symbol]
      #: (Prism::Node, Set[Symbol]) -> bool
      def plain?(node, locals)
        case node
        when Prism::CallNode then return false if node.block || (node.receiver.nil? && locals.include?(node.name))
        when Prism::AndNode, Prism::OrNode, Prism::ParenthesesNode, Prism::StatementsNode, Prism::ArgumentsNode, Prism::SelfNode,
             Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::SymbolNode
        else return false
        end
        node.compact_child_nodes.all? { plain?(_1, locals) }
      end

      # The methods the checker reached with a call, none where a call of
      # the name on the line has no type.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> Array[String]
      def reached(node)
        rows = @calls.fetch([@path, node.location.start_line, node.name.to_s], [])
        rows.any? { _1.reached.empty? } ? [] : rows.flat_map(&:reached)
      end

      # Every local a def can name, its blocks' among them.
      # @rbs node: Prism::Node
      # @rbs found: Set[Symbol]
      #: (Prism::Node, ?Set[Symbol]) -> Set[Symbol]
      def locals_in(node, found = Set.new)
        found.merge(node.locals) if node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
        node.compact_child_nodes.each { locals_in(_1, found) }
        found
      end
    end
  end
end
