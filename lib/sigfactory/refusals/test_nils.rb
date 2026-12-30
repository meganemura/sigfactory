# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../message_shape"
require_relative "../trees"

module Sigfactory
  # The refusals of a call in a test that stand on nil alone:
  #
  #     order = customer.orders.first
  #     assert_equal 3, order.line_items.size
  #
  # `first` may give nil, and the checker says so. The test made the order two
  # lines above, and where it did not, the call raises and the test fails: a
  # test tells of its own nil each time it runs. So the line asks for nothing
  # that the test does not already say. Code outside the tests keeps the
  # finding, since a nil there waits for a request, and so do the previews of
  # mails, which a person runs by hand on what the database holds.
  #
  # The call must be right for the value that is no nil. `written` gives the
  # text with `||raise` behind each such receiver, and the checker says of that
  # text what is left: a misspelled method stays refused.
  #
  # Only a call on the value counts, because it raises on the spot, and so does
  # `orders.each(&:touch)` on the first nil among them. A nil given
  # as an argument may be taken without a word, so that finding stays, but for
  # a number's arithmetic: `3.5 - started` raises for a nil as `nil - 3.5` does.
  # The checker names no type there, and `started||raise` of a value that is nil
  # alone would pass for every type. So the caller first has the checker read
  # `asking`, where a call on the argument makes it say the type, and hands
  # over the ones that `counted` gives.
  #
  # The caller hands other refusals of a nil over in the same way where the
  # lines above the call rule it out (SettledLocals, LibraryGaps,
  # TestedValues).
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class TestNils
    REFUSED = /\AType `(?=[^`]*(?:\| nil\b|\(nil \|))\([^`]*\)` does not have method `([^`]+)`/ #: Regexp

    # What `URI.parse` and `URI.join` give: a class for each scheme, of which
    # only the web's answers `request_uri` or `origin`. A test that parses
    # another address raises there too. A name no web address answers stays
    # refused.
    ADDRESS = /\AType `(?:\([^`]*::URI::HTTP\b[^`]*\)|::URI::Generic)` does not have method `([^`]+)`/ #: Regexp

    # A `&:touch` for elements that may be nil.
    EACH = /\ACannot pass a value of type `::Proc` as a block-pass-argument of type `\^\(\((?:[^`(),]* \| nil|nil \| [^`(),]*)\)\) -> / #: Regexp

    BLOCK = "&" #: String

    # An operator of a number that takes no nil, and says so by raising.
    COUNTS = %r{\ACannot find compatible overloading of method `([-+*/%]|\*\*|[<>]=?)` of type `::(?:Integer|Float|Rational|BigDecimal)`} #: Regexp

    # @rbs @text: String
    # @rbs @calls: Array[[Diagnostic, Prism::Node, Prism::Node]]

    # Whether the diagnostic refuses a call on a value of some class or nil.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.nil?(diagnostic) = REFUSED.match?(diagnostic.message)

    # Where the checker reports a call: at its name, and at the `=` of
    # `prices[id] = 1`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Location?
    def self.place(call) = call.name == :[]= ? call.equal_loc || call.message_loc : call.message_loc

    # Whether a test may answer for the nil of the diagnostic.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = answers?(diagnostic.path) && [REFUSED, ADDRESS, EACH].any? { _1.match?(diagnostic.message) }

    # Whether it is of a call in a test on a value that the checker takes for
    # nil and nothing else.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.alone?(diagnostic) = answers?(diagnostic.path) && diagnostic.message.start_with?("Type `nil` does not have method `")

    # The files whose calls raise in a test.
    # @rbs path: String
    #: (String) -> bool
    def self.answers?(path) = path.match?(%r{\A(?:test|spec)/}) && !path.include?("/previews/")

    # Whether it is of a number's operator in a test, whose refusal does not
    # say if a nil is what the number was given.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.counts?(diagnostic) = answers?(diagnostic.path) && COUNTS.match?(diagnostic.message)

    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    #: (String, Array[Diagnostic]) -> void
    def initialize(text, refused)
      @text = text
      rows = refused.to_h { |row| [[row.line, row.column, name(row)], row] } #: Hash[[Integer, Integer, String], Diagnostic]
      @calls = []
      find(Trees.parse(text).value, nil, nil) do |call, receiver, scope|
        if (row = elements(call, rows))
          @calls << [row, call, scope]
        elsif (row = rows[[call.location.start_line, call.location.start_character_column, call.name.to_s]]) && COUNTS.match?(row.message) && (given = call.arguments&.arguments) && given.one?
          @calls << [row, given.fetch(0), scope]
        end
        place = TestNils.place(call) or next
        row = rows.fetch([place.start_line, place.start_character_column, call.name.to_s], nil)
        # A checker can point at the assignment sign instead of the
        # writer's name. Keep the alternative local to test diagnostics.
        if !row && (equal = call.equal_loc)
          row = rows.fetch([equal.start_line, equal.start_character_column, call.name.to_s], nil)
          next unless row && TestNils.may?(row)
        end
        next unless row
        @calls << [row, receiver, scope]
      end
    end

    # The text in which the checker says what each number was given.
    #: () -> String?
    def asking
      write(@calls.filter_map { |row, given, _| [given, "(", ").#{asked(row)}"] if TestNils.counts?(row) })
    end

    # The refusals whose number was given a nil or another value: after is what
    # the checker said of `asking`.
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic]) -> Array[Diagnostic]
    def counted(after)
      said = after.filter_map { _1.message[REFUSED, 1] }.to_set
      @calls.filter_map { |row,| row if TestNils.counts?(row) && said.include?(asked(row)) }
    end

    # The text the checker is to read, or nil where it holds no such call.
    #: () -> String?
    def written
      edits = @calls.map do |row, receiver, _|
        case row.message
        when ADDRESS then [receiver, "((address__=", ").is_a?(::URI::HTTP)?address__:raise)"]
        when EACH then [receiver, nil, nil]
        else [receiver, "(", "||raise)"]
        end
      end #: Array[[Prism::Node, String?, String?]]
      write(edits)
    end

    # The refusals that the checker takes back once it reads that text. One
    # stays where the text brings another refusal into what its value reaches,
    # the block or def around it at the most: the checker gives a refused call no type, so in
    # `orders.first.customer.nmae` the nil is all it speaks of. The caller
    # writes the text again for each nil it brings, and gives what is left in
    # the end.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { told(_1) }
      left = after.to_set { [_1.line, _1.id, name(_1)] }
      came = after.reject { known.include?(told(_1)) }.map(&:line)
      @calls.filter_map do |row, _, scope|
        next if left.include?([row.line, row.id, name(row)])

        row if came.none? { _1.between?(scope.location.start_line, scope.location.end_line) }
      end
    end

    private

    # The text with each node between two pieces of text, or nil for none. A
    # call with none of its own gets its `&:touch` written as a block, whose
    # element is no nil.
    # @rbs edits: Array[[Prism::Node, String?, String?]]
    #: (Array[[Prism::Node, String?, String?]]) -> String?
    def write(edits)
      return if edits.empty?

      bytes = @text.b
      places = edits.flat_map do |node, front, behind|
        next [[node.location.end_offset, 0, 0, behind], [node.location.start_offset, 1, 0, front]] if front && behind

        [spelled_out(node)].compact
      end #: Array[[Integer, Integer, Integer, String]]
      # From the end of the text on. Where one receiver ends at the place
      # another starts, the end is written in front.
      places.sort_by { |offset, opens,| [-offset, -opens] }.each { |offset, _, size, piece| bytes[offset, size] = piece.b }
      bytes.force_encoding(@text.encoding)
    end

    # Where the call's `&:touch` stands, with its parentheses, and the block
    # that does the same: the place, how much to take out, and what to write.
    # @rbs call: Prism::Node
    #: (Prism::Node) -> [Integer, Integer, Integer, String]?
    def spelled_out(call)
      return unless call.is_a?(Prism::CallNode) && (block = call.block).is_a?(Prism::BlockArgumentNode) && (name = block.expression).is_a?(Prism::SymbolNode)

      opening = call.opening_loc || block.location
      from = opening.start_offset
      [from, 1, (call.closing_loc || block.location).end_offset - from, "{|given__|(given__||raise).#{name.unescaped}}"]
    end

    # The name of a method that no object has, one for each place.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> String
    def asked(row) = "given_at_#{row.line}_#{row.column}__"

    # A refusal by its words. The checker numbers a type it has not solved
    # anew in each reading, which makes no new refusal.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> [Integer, String?, String]
    def told(diagnostic) = [diagnostic.line, diagnostic.id, MessageShape.of(diagnostic.message)]

    # The method that a refusal names, whatever type it names with it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String
    def name(diagnostic)
      message = diagnostic.message
      message[/does not have method `([^`]+)`/, 1] || message[COUNTS, 1] || (EACH.match?(message) ? BLOCK : message)
    end

    # The refusal of the call's `&:touch` for the nil among the elements. A nil
    # that the list writes out is one for sure.
    # @rbs call: Prism::CallNode
    # @rbs rows: Hash[[Integer, Integer, String], Diagnostic]
    #: (Prism::CallNode, Hash[[Integer, Integer, String], Diagnostic]) -> Diagnostic?
    def elements(call, rows)
      block = call.block
      return unless block.is_a?(Prism::BlockArgumentNode) && (name = block.expression).is_a?(Prism::SymbolNode) && name.unescaped.match?(/\A[a-z_]\w*[?!]?\z/) && call.arguments.nil?
      return if (list = call.receiver).is_a?(Prism::ArrayNode) && list.elements.any?(Prism::NilNode)

      rows[[block.location.start_line, block.location.start_character_column, BLOCK]]
    end

    # Each call on a value, with the code that its value reaches: the
    # statement or the condition it is in where that keeps it (`kept?`), else
    # the innermost block or def, or else the file, around it.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node?
    # @rbs held: Prism::Node?
    # @rbs &block: (Prism::CallNode, Prism::Node, Prism::Node) -> void
    #: (Prism::Node, Prism::Node?, Prism::Node?) { (Prism::CallNode, Prism::Node, Prism::Node) -> void } -> void
    def find(node, scope, held, &block)
      scope, held = node, nil if scope.nil? || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::DefNode)
      if node.is_a?(Prism::CallNode) && (receiver = node.receiver) && !node.safe_navigation?
        yield node, receiver, held || scope
      end
      condition = node.predicate if node.is_a?(Prism::IfNode) || node.is_a?(Prism::UnlessNode)
      node.compact_child_nodes.each do |child|
        alone = condition.equal?(child) || (node.is_a?(Prism::StatementsNode) && !node.body.last.equal?(child))
        find(child, scope, alone && kept?(child) ? child : held, &block)
      end
    end

    # Whether the code writes nothing that other code reads, so a value in it
    # goes nowhere else. The last statement of a body gives its value on, and
    # is not asked about.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def kept?(node)
      node.compact_child_nodes.all? { kept?(_1) } && !node.class.name.to_s.match?(/(?:Write|Target|Return|Break|Next|Yield)Node\z/)
    end
  end
end
