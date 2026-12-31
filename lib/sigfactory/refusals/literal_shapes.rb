# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "asked_nils"
require_relative "child_status"
require_relative "../diagnosis"
require_relative "filled_targets"
require_relative "../filtered_lists"
require_relative "filtered_readers"
require_relative "handed_forms"
require_relative "leading_slices"
require_relative "literal_rows"
require_relative "match_values"
require_relative "../parameters"
require_relative "../passed_blocks"
require_relative "rescued_locals"
require_relative "saved_records"
require_relative "string_streams"
require_relative "pipe_pids"
require_relative "temp_paths"
require_relative "web_addresses"
require_relative "../trees"

module Sigfactory
  # The refusals of a call on what a method of Ruby's gives, where the literal
  # it is called with says more than its signature:
  #
  #     note.scan(/\d+/).map(&:to_i)
  #     note.scan(/(\w+)=(\w+)/).each { |key, value| tags[key.downcase] = value.strip }
  #     totals.each_cons(2).map { |before, after| after - before }
  #     totals.each_slice(2) { |left, right| left + (right || 0) }
  #     (0..60).step(15).map { |minute| minute * 60 }
  #     CSV.parse(text, headers: true).map { |row| row["name"] }
  #
  # A pattern without a group gives strings, and one with groups gives a list
  # with a string for each, none of them nil where every match goes through
  # the group. The signature says "a String or an Array of what may be nil"
  # for both. Each list of `each_cons(2)`, `combination(2)`, and
  # `permutation(2)` has two elements, and each of `each_slice(2)` a first
  # one, while the checker takes every name of a block for one that may be
  # missing. And a range that goes on by a whole number gives what its
  # signature's Numeric hides, the class it starts with. `CSV.parse` gives
  # what `CSV.read` and `CSV.foreach` do, whose signatures know the headers.
  # And `unpack1("H*")` gives a string, an empty one at the least, as
  # `unpack1("N")` does a number where the bytes are `random_bytes(4)`.
  #
  # The tests of a block that picks elements say more too (FilteredLists),
  # and so does what it asked of their readers (FilteredReaders). A call that
  # saves a record says that its columns are filled (SavedRecords), and the
  # first lines of a body what a `rescue` finds (RescuedLocals). So do the
  # tests that ask for a nil in other words (AskedNils), and a block that is
  # handed on where there may be none (PassedBlocks), what a match gave behind
  # that match (MatchValues), what a process left behind (ChildStatus), a slice
  # from the start (LeadingSlices), the rows of a list written out
  # (LiteralRows), a list whose length is (FilledTargets), a StringIO in the place of `$stdout`
  # (StringStreams), the path of a Tempfile (TempPaths), the process of a pipe (PipePids), and the parts of an
  # address on the web (WebAddresses). The caller hands
  # in what else is to be written, as a value that a test in front of it
  # settles (TestedValues).
  #
  # `written` gives the text with another chain of Ruby's own methods in
  # place of each such call, one that the checker gives the exact type:
  # `lines` for a `scan` without a group. No line moves. The checker then says
  # what is left of its refusals, so a misspelled method stays refused.
  #
  # It is pure: a text, the calls the checker found, and the diagnostics in.
  # It knows Prism and nothing of Steep or files.
  class LiteralShapes
    # What the checker says of a value whose class is another one.
    REFUSALS = %w[Ruby::NoMethod Ruby::ArgumentTypeMismatch Ruby::BlockTypeMismatch Ruby::UnresolvedOverloading].freeze #: Array[String]

    # Ruby's own methods, as the checker names them.
    OWN = {
      scan: ["::String#scan"], each_cons: ["::Enumerable#each_cons"], each_slice: ["::Enumerable#each_slice"],
      combination: ["::Array#combination"], permutation: ["::Array#permutation"], step: ["::Range#step", "::Numeric#step"],
      parse: ["::CSV.parse"], unpack1: ["::String#unpack1"]
    }.freeze #: Hash[Symbol, Array[String]]

    # The methods whose owner a text here is written by.
    NAMES = [*OWN.keys, *FilteredLists::NAMES, *FilteredReaders::KEEPS, *FilteredReaders::JOINS, *FilteredReaders::TIMES, *FilteredReaders::SPANS, :pluck, *LeadingSlices::NAMES, *LiteralRows::NAMES, *FilledTargets::NAMES, :not].to_set.freeze #: Set[Symbol]

    # What gives the type of a `scan` by how many groups its pattern has, and
    # what gives the pairs of a list.
    LISTS = ["lines", "lines.map{|_s|[_s]}", "then{{\"\"=>\"\"}}.to_a", "lines.map{|_s|_s.partition(\"\")}"].freeze #: Array[String]
    PAIRS = "to_h{|_s|[_s,_s]}.to_a.each" #: String
    SLICES = "to_h{|_s|[_s,[_s].find{true}]}.to_a.each" #: String

    # What `unpack1` reads a string by, however short the bytes are.
    TEXTS = /\A[aAZbBhHmMu](?:\d+|\*)?\z/ #: Regexp

    # Calls of the same name can share targets on a line. These
    # literals cannot be the String that provided unpack1.
    NON_STRINGS = [Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode,
                   Prism::ArrayNode, Prism::HashNode].freeze #: Array[singleton(Prism::Node)]

    # What it reads a number by, with how many bytes that takes, and what gives
    # as many bytes as it is asked for.
    NUMBERS = {
      "C" => 1, "c" => 1, "S" => 2, "s" => 2, "n" => 2, "v" => 2, "L" => 4, "l" => 4, "N" => 4, "V" => 4, "Q" => 8, "q" => 8, "J" => 8, "j" => 8
    }.freeze #: Hash[String, Integer]
    BYTES = /\A(?:::)?(?:OpenSSL::Random\.random_bytes|SecureRandom\.(?:random_)?bytes|Random\.bytes)\z/ #: Regexp

    # What the checker says of the value of a def as a whole. With a block,
    # `each_cons` gives the list back, and the pairs in its place are another
    # one, which says nothing of the names in the block.
    WHOLE = ["Ruby::MethodBodyTypeMismatch", "Ruby::ReturnTypeMismatch"].freeze #: Array[String]

    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # Text in place of a call: its line, the columns it stood between, the
    # bytes it stood on, and what stands there now.
    Edit = Data.define(
      :line, #: Integer
      :from, #: Integer
      :to, #: Integer
      :bytes, #: Range[Integer]
      :width, #: Integer
      :text #: String
    )

    # @rbs @text: String
    # @rbs @literal_unpack: Set[[Integer, Integer]]
    # @rbs @program: Prism::Node
    # @rbs @edits: Array[Edit]
    # @rbs @defines: ^(String) -> bool
    # @rbs @newer: Array[Array[Edit]]
    # @rbs @queries: FilteredReaders::Queries
    # @rbs @saved: Set[String]
    # @rbs @rewriting: ^(Symbol) -> Set[Symbol]?

    # Whether the diagnostic may stand on such a call.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = REFUSALS.include?(diagnostic.id)

    # The text of a file, and the calls the checker found in it, with the
    # queries of the models and the models that SavedRecords may follow,
    # and what else is to be written in it, the places of each newer kind
    # apart (`others`). defines says whether a file of the
    # project defines a method of a name.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs queries: FilteredReaders::Queries
    # @rbs saved: Set[String]
    # @rbs more: Array[FilteredLists::place]
    # @rbs newer: Array[Array[FilteredLists::place]]
    # @rbs defines: ^(String) -> bool
    # @rbs rewriting: ^(Symbol) -> Set[Symbol]?
    # @rbs once: ^(String) -> bool -- whether the project defines a method of a name in one place
    #: (String, Array[Parameters::Call], ?FilteredReaders::Queries, ?Set[String], ?Array[FilteredLists::place], ?newer: Array[Array[FilteredLists::place]], ?defines: ^(String) -> bool, ?rewriting: ^(Symbol) -> Set[Symbol]?, ?once: ^(String) -> bool) -> void
    def initialize(text, calls, queries = FilteredReaders::NO_QUERIES, saved = Set.new, more = [], newer: [], defines: ->(_) { false }, rewriting: SavedRecords::ANY, once: ->(_) { false })
      @text = text
      @defines = defines
      @queries = queries
      @saved = saved
      @rewriting = rewriting
      @literal_unpack = Set.new #: Set[[Integer, Integer]]
      @program = Trees.parse(text).value
      # A call has no column, so every one of the name in a line must agree.
      reached = {} #: Hash[[Integer, Symbol], Array[String]]
      own = saved.empty? ? Set.new : text.scan(/\bdef (\w+[?!]?)/).to_set { |found,| found.to_s.to_sym } #: Set[Symbol]
      calls.each do |call|
        name = call.name.to_sym
        (reached[[call.line, name]] ||= []).concat(call.reached) if NAMES.include?(name) || queries.scopes.key?(name) || queries.lists.call(name) || own.include?(name) || (!saved.empty? && SavedRecords.name?(name))
      end
      more += MatchValues.new(defines).edits(@program)
      more += method_names(@program) unless defines.call("__method__")
      more += ChildStatus.edits(@program) if ChildStatus::CALLED.match?(text)
      more += StringStreams.edits(@program) if StringStreams::CALLED.match?(text)
      more += TempPaths.edits(@program) if TempPaths::CALLED.match?(text)
      more += WebAddresses.edits(@program) if WebAddresses::CALLED.match?(text) && !defines.call("URI")
      records = SavedRecords.handed(@program, saved, once) { reached_by(_1, reached) }
      later = [*newer, handed].map { |kind| kind.map { placed(_1) } }
      @newer = [*later, records.map { placed(_1) }].reject(&:empty?)
      @edits = edits(reached, more + records) + later.flatten
    end

    # The same without the places of one or more of the newer kinds, none
    # where the text has no such place. A place may bring a refusal of its own
    # into a def, as the pid does in `row = { pid: out.pid }` ahead of
    # `row[:note] = nil`, and that keeps every other refusal there. So the
    # caller reads each of the texts and leaves out what is gone in any: a
    # newer kind then never costs what the others settle.
    #: () -> Array[LiteralShapes]
    def others
      (1..@newer.size).flat_map { |size| @newer.combination(size).to_a }.map do |kinds|
        other = dup
        other.instance_variable_set(:@edits, @edits - kinds.flatten)
        other
      end
    end

    # The text the checker is to read, or nil where it holds no such call.
    #: () -> String?
    def written
      return if @edits.empty?

      bytes = @text.b
      # Inserting twice at one byte puts the second text first. Close the
      # wider call first so its argument closes inside it, even without
      # parentheses. Replace a word before inserting anything ahead of it.
      @edits.each_with_index.sort_by { |edit, index| [-edit.bytes.begin, edit.from < edit.to ? 0 : 1, -edit.width, index] }.each { |edit, _| bytes[edit.bytes] = edit.text.b }
      text = bytes.force_encoding(@text.encoding)
      # The checker refuses nothing in a text that is no Ruby.
      text if Prism.parse_success?(text)
    end

    # The refusals that are gone once the checker reads that text: before is
    # what it said of the file, and after what it says of the written text. A
    # line where the written text brings a new one behind an old one, as
    # `$1[1..].upcase` does, keeps its own, and so does a def where a new one
    # stands on another line.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, moved(_1.line, _1.column), _1.id] }
      left = after.to_set { [_1.line, _1.column, _1.id] }
      lines = after.reject { WHOLE.include?(_1.id) || known.include?([_1.line, _1.column, _1.id]) }.map(&:line)
      gone = before.select { |row| !left.include?([row.line, moved(row.line, row.column), row.id]) && LiteralShapes.may?(row) }
      behind = lines & gone.map(&:line)
      scopes = (lines - behind).map { scope_of(@program, _1) }
      gone.reject do |row|
        # Retain the original error without changing the temporary
        # text. A different rewrite could erase errors on nearby calls.
        next true if row.id == "Ruby::NoMethod" && @literal_unpack.include?([row.line, row.column])

        scope = scope_of(@program, row.line)
        behind.include?(row.line) || scopes.any? { _1.equal?(scope) }
      end
    end

    private

    # @rbs line: Integer
    # @rbs column: Integer
    #: (Integer, Integer) -> Integer
    def moved(line, column) = column + @edits.select { _1.line == line && _1.to <= column }.sum { _1.text.size - (_1.to - _1.from) }

    # Each `__method__` in a def, as `to_enum(__method__)`, with the name of
    # that def, since Ruby gives nil only outside of all of them.
    # @rbs node: Prism::Node
    # @rbs around: Prism::DefNode?
    #: (Prism::Node, ?Prism::DefNode?) -> Array[FilteredLists::place]
    def method_names(node, around = nil)
      case node
      when Prism::DefNode then around = node
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then around = nil
      end
      found = node.compact_child_nodes.flat_map { method_names(_1, around) }
      found << FilteredLists.over(node.location, "(#{around.name.inspect})") if around && node.is_a?(Prism::CallNode) && node.name == :__method__ && node.receiver.nil? && node.arguments.nil?
      found
    end

    # The innermost def, class, or module around a line.
    # @rbs node: Prism::Node
    # @rbs line: Integer
    # @rbs found: Prism::Node
    #: (Prism::Node, Integer, ?Prism::Node) -> Prism::Node
    def scope_of(node, line, found = node)
      node.compact_child_nodes.each do |child|
        next unless line.between?(child.location.start_line, child.location.end_line)

        found = scope_of(child, line, SCOPES.include?(child.class) ? child : found)
      end
      found
    end

    # @rbs reached: Hash[[Integer, Symbol], Array[String]]
    # @rbs more: Array[FilteredLists::place]
    #: (Hash[[Integer, Symbol], Array[String]], Array[FilteredLists::place]) -> Array[Edit]
    def edits(reached, more)
      found = more.map { placed(_1) } #: Array[Edit]
      waiting = [@program] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        SavedRecords.edits(node, @saved, @rewriting) { reached_by(_1, reached) }.each { found << placed(_1) } unless @saved.empty?
        RescuedLocals.edits(node, scope_of(@program, node.location.start_line)).each { found << placed(_1) } if node.is_a?(Prism::BeginNode)

        AskedNils.edits(node, @program).each { found << placed(_1) } if node.is_a?(Prism::CallNode)
        LeadingSlices.edits(node, scope_of(@program, node.location.start_line), @program) { reached_by(_1, reached) }.each { found << placed(_1) } if node.is_a?(Prism::CallNode)
        LiteralRows.edits(node, scope_of(@program, node.location.start_line)) { reached_by(_1, reached) }.each { found << placed(_1) } if node.is_a?(Prism::CallNode)
        FilledTargets.edits(node) { reached_by(_1, reached) }.each { found << placed(_1) } if node.is_a?(Prism::StatementsNode)
        PassedBlocks.edits(node).each { found << placed(_1) }
        next unless node.is_a?(Prism::CallNode) && node.receiver && (selector = node.message_loc)

        names = reached_by(node, reached)
        places = FilteredLists::NAMES.include?(node.name) ? FilteredLists.edits(node, names) : [] #: Array[FilteredLists::place]
        # The question stands ahead of what the block then gives.
        places += FilteredReaders.edits(node, @queries) { reached_by(_1, reached) }
        places.each { found << placed(_1) }
        next unless OWN.key?(node.name)

        text = shape(node) or next
        last = node.name == :parse ? selector : node.closing_loc || node.arguments&.location or next
        next unless selector.start_line == last.end_line && !names.empty? && (names - OWN.fetch(node.name)).empty?

        if node.name == :unpack1 && text == "to_s" && (receiver = node.receiver) && NON_STRINGS.include?(receiver.class) && !custom_unpack?(node)
          @literal_unpack << [selector.start_line, selector.start_character_column]
        end
        found << Edit.new(width: 0, line: selector.start_line, from: selector.start_character_column, to: last.end_character_column, bytes: selector.start_offset...last.end_offset, text:)
      end
      # A read that comes after two saves is named by both.
      over, between = found.partition { _1.from < _1.to }
      between + over.uniq
    end

    # The arguments in a form that a library takes. The call has a type then,
    # so a nil behind it on a later line is a refusal of its own.
    #: () -> Array[FilteredLists::place]
    def handed
      found = [] #: Array[FilteredLists::place]
      waiting = [@program] #: Array[Prism::Node]
      waiting.each do |node|
        waiting.concat(node.compact_child_nodes)
        found.concat(HandedForms.edits(node, @defines)) if node.is_a?(Prism::CallNode)
      end
      found
    end

    # @rbs place: FilteredLists::place
    #: (FilteredLists::place) -> Edit
    def placed(place)
      line, from, to, first, last, text, width = place
      Edit.new(line:, from:, to:, bytes: first...last, width:, text:)
    end

    # @rbs call: Prism::CallNode
    # @rbs reached: Hash[[Integer, Symbol], Array[String]]
    #: (Prism::CallNode, Hash[[Integer, Symbol], Array[String]]) -> Array[String]
    def reached_by(call, reached)
      [call.location.start_line, (call.message_loc || call.location).start_line].uniq.flat_map { reached.fetch([_1, call.name], []) }
    end

    # What to write in place of the call.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def shape(call)
      given = call.arguments&.arguments || []
      return if call.block.is_a?(Prism::BlockArgumentNode)
      return call.block ? "foreach" : "read" if call.name == :parse
      return stepped(call, given) if call.name == :step

      only = given.first
      return unless given.one?
      return (unpacked(call, only.unescaped) if only.is_a?(Prism::StringNode)) if call.name == :unpack1
      return (call.name == :each_slice ? SLICES : PAIRS if only.is_a?(Prism::IntegerNode) && only.value == 2) unless call.name == :scan

      text = case only
             when Prism::StringNode then LISTS.first
             when Prism::RegularExpressionNode then scanned(only)
             end
      return text unless text && call.block

      # `scan` gives the string back where it takes a block, as `each_line`
      # does.
      text == LISTS.first ? "each_line" : "#{text}.each"
    end

    # @rbs call: Prism::CallNode
    # @rbs format: String
    #: (Prism::CallNode, String) -> String?
    def unpacked(call, format)
      return "to_s" if TEXTS.match?(format)

      bytes = call.receiver
      if bytes.is_a?(Prism::LocalVariableReadNode)
        scope = scope_of(@program, call.location.start_line)
        writes = nodes(scope).select { FilteredLists.gives?(_1, bytes.name) }
        write = writes.first
        return unless writes.one? && write.is_a?(Prism::LocalVariableWriteNode) && nodes(scope).none? { cuts?(_1, bytes.name) }

        bytes = write.value
      end
      return unless bytes.is_a?(Prism::CallNode) && bytes.block.nil? && BYTES.match?("#{bytes.receiver&.slice}.#{bytes.name}")

      asked = bytes.arguments&.arguments || [] #: Array[Prism::Node]
      count = asked.first
      size = NUMBERS[format]
      "bytesize" if size && asked.one? && count.is_a?(Prism::IntegerNode) && count.value >= size
    end

    # Class hooks and autoload can leave before a definition is reached.
    # A reflective call uses decoded names, not their source spellings.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.loading_hook?(node)
      name = case node
             when Prism::CallNode, Prism::DefNode, Prism::ConstantReadNode then node.name.to_s
             when Prism::ConstantPathNode then node.name.to_s
             when Prism::SymbolNode, Prism::StringNode then node.unescaped
             end
      return true if name && %w[TracePoint set_trace_func const_get const_added autoload ObjectSpace eval].include?(name)

      node.compact_child_nodes.any? { loading_hook?(_1) }
    end

    # Only cross literal inputs and simple operations on them.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def simple_unpack_input?(node)
      case node
      when Prism::CallNode
        return false if node.block || @defines.call(node.name.to_s)

        receiver = node.receiver
        case node.name
        when :upcase
          return false unless receiver.is_a?(Prism::CallNode) && receiver.name == :unpack1 && !node.arguments
        when :unpack1
          args = node.arguments&.arguments || []
          format = args.first
          return false unless args.one? && format.is_a?(Prism::StringNode) && TEXTS.match?(format.unescaped) && !format.unescaped.match?(/\d/)
          return false unless receiver.is_a?(Prism::StringNode)
        else return false
        end
      # Building a nonempty hash may dispatch hash or eql? on a key.
      when Prism::HashNode then return node.elements.empty?
      when Prism::ArgumentsNode, Prism::StringNode
      else
        return false unless NON_STRINGS.include?(node.class)
      end
      node.compact_child_nodes.all? { simple_unpack_input?(_1) }
    end

    # A refinement can supply unpack1 even when its name is computed.
    # A method_missing hook can also dispatch the call.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def custom_unpack?(call)
      return true if @defines.call("unpack1") || @defines.call("method_missing") || @defines.call("method_added") || @defines.call("inherited")
      # Follow only eager array elements and receivers. Arguments,
      # blocks and fallback branches need not evaluate the call.
      scope = scope_of(@program, call.location.start_line)
      # A conditional definition can itself be the feature guard.
      # Walk from the program, including the enclosing definitions.
      node = @program
      until node.equal?(call)
        child = case node
                when Prism::ProgramNode then node.statements
                when Prism::DefNode
                  node.body unless node.parameters || node.receiver
                when Prism::ClassNode
                  node.body if !node.superclass && node.constant_path.is_a?(Prism::ConstantReadNode)
                when Prism::ModuleNode
                  node.body if node.constant_path.is_a?(Prism::ConstantReadNode)
                when Prism::ParenthesesNode then node.body
                when Prism::StatementsNode
                  if node.location.start_offset <= scope.location.start_offset && scope.location.end_offset <= node.location.end_offset
                    # An earlier executable statement may skip the definition.
                    prior = node.body.take_while { _1.location.end_offset <= call.location.start_offset }
                    return true unless prior.all? { _1.is_a?(Prism::DefNode) && !_1.receiver }

                    node.body[prior.size]
                  elsif node.body.one?
                    node.body.first
                  end
                when Prism::ArrayNode
                  # A preceding helper or yield can leave the method.
                  prior = node.elements.take_while { _1.location.end_offset <= call.location.start_offset }
                  return true unless prior.all? { simple_unpack_input?(_1) }

                  node.elements[prior.size]
                when Prism::CallNode then node.receiver
                end
        return true unless child

        node = child
      end

      # An earlier element or the receiver itself can leave the method.
      return true unless call.compact_child_nodes.all? { simple_unpack_input?(_1) }

      nodes(@program).any? do |node|
        next false unless node.is_a?(Prism::CallNode) && node.location.start_offset < call.location.start_offset

        next true if %i[using refine define_method].include?(node.name)
        next false unless %i[send __send__ public_send].include?(node.name)

        target = node.arguments&.arguments&.first
        case target
        when Prism::SymbolNode, Prism::StringNode then %w[using refine define_method].include?(target.unescaped)
        else true
        end
      end
    end

    # Whether the call may leave the text of the local a shorter one.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def cuts?(node, name)
      return false unless node.is_a?(Prism::CallNode)

      text = node.receiver
      text.is_a?(Prism::LocalVariableReadNode) && text.name == name && (node.name.end_with?("!") || MatchedSizes::CHANGES.include?(node.name))
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def nodes(node) = [node, *node.compact_child_nodes.flat_map { nodes(_1) }]

    # A range gives its own elements, and a number written out counts up to
    # another one.
    # @rbs call: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> String?
    def stepped(call, given)
      return if given.empty? || !given.all?(Prism::IntegerNode)
      return (given.size == 2 ? "upto(#{given.first&.slice})" : nil) if call.receiver.is_a?(Prism::IntegerNode)

      "each" if given.one?
    end

    # @rbs pattern: Prism::RegularExpressionNode
    #: (Prism::RegularExpressionNode) -> String?
    def scanned(pattern)
      count = MatchValues.groups(pattern.content) unless pattern.extended?
      LISTS[count] if count && (1..count).all? { MatchValues.always?(pattern.content, _1) }
    end
  end
end
