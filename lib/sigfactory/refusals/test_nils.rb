# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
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
  # Only a call on the value counts, because it raises on the spot. A nil given
  # as an argument may be taken without a word, so that finding stays, but for
  # one to a parameter whose type says what the method calls on it on every way
  # (Interfaces): the method raises on that nil.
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
    # refused. A value with no type that `is_a?(URI)` asked is `::URI` for the
    # checker, the module that each of these classes mixes in.
    ADDRESS = /\AType `(?:\([^`]*::URI::HTTP\b[^`]*\)|::URI::Generic|::URI)` does not have method `([^`]+)`/ #: Regexp

    NEEDED = /\ACannot pass a value of type `(?=[^`]*(?:\| nil\)|\(nil \|))\([^`]*\)` as an argument of type `(::Sigfactory::_Needs_\w+)`/ #: Regexp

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
    def self.may?(diagnostic) = diagnostic.path.match?(%r{\A(?:test|spec)/}) && !diagnostic.path.include?("/previews/") && [REFUSED, ADDRESS, NEEDED].any? { _1.match?(diagnostic.message) }

    # Whether the refusal is of a newer kind, which the caller has the checker
    # read in a second reading alone: what the text brings for one keeps every
    # other refusal of the test, and that must not cost what the first settles.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.newer?(diagnostic) = diagnostic.message.start_with?("Type `::URI` ")

    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    #: (String, Array[Diagnostic]) -> void
    def initialize(text, refused)
      @text = text
      rows = refused.to_h { |row| [[row.line, row.column, name(row)], row] }
      passed = refused.select { NEEDED.match?(_1.message) }.to_h { [[_1.line, _1.column], _1] }
      @calls = []
      find(Trees.parse(text).value, nil, nil) do |call, receiver, scope|
        (call.arguments&.arguments || []).flat_map { _1.is_a?(Prism::KeywordHashNode) ? _1.elements.grep(Prism::AssocNode).map(&:value) : [_1] }.each do |given|
          # `{ order: }` has no place for a raise.
          next if given.nil? || given.is_a?(Prism::ImplicitNode)

          row = passed[[given.location.start_line, given.location.start_character_column]]
          @calls << [row, given, scope] if row
        end
        next unless receiver && !call.safe_navigation?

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

    # The text the checker is to read, or nil where it holds no such call.
    #: () -> String?
    def written
      return if @calls.empty?

      bytes = @text.b
      places = [] #: Array[[Integer, Integer, String]]
      @calls.each do |row, receiver, _|
        front, behind = ADDRESS.match?(row.message) ? ["((address__=", ").is_a?(::URI::HTTP)?address__:raise)"] : ["(", "||raise)"]
        places.push([receiver.location.end_offset, 0, behind], [receiver.location.start_offset, 1, front])
      end
      # From the end of the text on. Where one receiver ends at the place
      # another starts, the end is written in front.
      places.sort_by { |offset, opens, _| [-offset, -opens] }.each { |offset, _, piece| bytes.insert(offset, piece) }
      bytes.force_encoding(@text.encoding)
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
      known = before.to_set { [_1.line, _1.id, _1.message] }
      left = after.to_set { [_1.line, _1.id, name(_1)] }
      came = after.reject { known.include?([_1.line, _1.id, _1.message]) }.map(&:line)
      @calls.filter_map do |row, _, scope|
        next if left.include?([row.line, row.id, name(row)])

        row if came.none? { _1.between?(scope.location.start_line, scope.location.end_line) }
      end
    end

    private

    # The method that a refusal names, or the interface that a value does not
    # answer, whatever type it names with it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String
    def name(diagnostic) = diagnostic.message[/does not have method `([^`]+)`/, 1] || diagnostic.message[/as an argument of type `(::Sigfactory::_Needs_\w+)`/, 1] || diagnostic.message

    # Each call, with the value it is on and the code that its value reaches: the
    # statement or the condition it is in where that keeps it (`kept?`), else
    # the innermost block or def, or else the file, around it.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node?
    # @rbs held: Prism::Node?
    # @rbs &block: (Prism::CallNode, Prism::Node?, Prism::Node) -> void
    #: (Prism::Node, Prism::Node?, Prism::Node?) { (Prism::CallNode, Prism::Node?, Prism::Node) -> void } -> void
    def find(node, scope, held, &block)
      scope, held = node, nil if scope.nil? || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::DefNode)
      yield node, node.receiver, held || scope if node.is_a?(Prism::CallNode)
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
