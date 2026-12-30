# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../facts"
require_relative "../filtered_lists"
require_relative "../checker/implements"
require_relative "../parameters"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # The nil that a parameter holds only because a caller's test does not show
  # in the type of what it hands on:
  #
  #     order.merge_into!(others.first) if others.one?
  #
  #     def merge_into!(other)
  #       other.save!
  #     end
  #
  # The type of `other` is what the callers pass, and `others.first` may be
  # nil by its type. The check knows better where the call is
  # `others.first.save!` itself, by the test in front of it. So this asks it
  # just that: `asked` writes the refused call at each caller, on what the
  # caller hands on, and where the check has nothing left to say of it at any
  # of them, `edits` writes a value that is no nil in place of the
  # parameter's reads, and the checker says what is left of its refusals. A
  # caller without the test keeps the finding, and so does a misspelled call.
  #
  # What `initialize` keeps in a variable that nothing else writes is the same
  # value, so the reads of the variable in the class, and of its
  # `attr_reader`, are read so too.
  #
  # A read in the default of another parameter runs only for the callers that
  # leave that one out, so only they are asked:
  #
  #     def ship(order, label: order.note.strip)
  #
  # The type of the parameter stays as it is: the test may be one that holds
  # only while nothing else changes the rows of a table in between.
  #
  # It is pure: the app's texts, the parameters' types, the checker's calls,
  # and its refusals in, the places of each text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class HandedNils
    # A parameter whose type holds a nil, with its def and the names of the
    # methods it was refused for.
    Taken = Data.define(
      :path, #: String
      :name, #: String -- the method as the checker names it, `::Order#merge_into!`
      :parameter, #: String
      :index, #: Integer? -- its place among the arguments, nil for a keyword
      :reads, #: Array[Prism::LocalVariableReadNode | Prism::InstanceVariableReadNode | Prism::CallNode]
      :asks, #: Array[String]
      :refused, #: bool -- whether a refusal stands on it, else it is only handed on
      :beside #: [String, Integer?]? -- the parameter whose default holds the reads, with its place among the arguments
    )

    # A call written at a caller.
    Probe = Data.define(
      :path, #: String
      :line, #: Integer
      :ask #: String
    )

    REFUSED = /\AType `[^`]*\bnil\b[^`]*` does not have method `([^`]+)`/ #: Regexp
    HANDED = /\ACannot pass a value of type `[^`]*\bnil\b/ #: Regexp

    # What each of Ruby's own classes answers and nil does not, for a
    # parameter that is only handed on. A model's record answers `save`.
    ANSWERS = {
      "::String" => "upcase", "::Symbol" => "upcase", "::Integer" => "succ", "::Float" => "floor", "::Array" => "first", "::Hash" => "keys",
      "::Time" => "utc", "::Date" => "next_day", "::ActiveSupport::TimeWithZone" => "utc"
    }.freeze #: Hash[String, String]

    # A method that a call with no argument may be written of.
    PLAIN = /\A[a-z_]\w*[?!]?\z/ #: Regexp

    # Names tried for one parameter: the first may be a misspelled one.
    TRIED = 3 #: Integer

    # @rbs @texts: Hash[String, String]
    # @rbs @models: Set[String]
    # @rbs @trees: Hash[String, Prism::Node]
    # @rbs @taken: Array[Taken]

    # Whether the diagnostic may stand on such a nil.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = REFUSED.match?(diagnostic.message) || HANDED.match?(diagnostic.message)

    # The parameters that a refusal may stand on, and the ones that may hand
    # them their nil. models are the names of the
    # app's models.
    # @rbs texts: Hash[String, String]
    # @rbs decided: Array[Parameters::Decision]
    # @rbs refused: Array[Diagnostic]
    # @rbs models: Set[String]
    #: (Hash[String, String], Array[Parameters::Decision], Array[Diagnostic], Set[String]) -> void
    def initialize(texts, decided, refused, models)
      @texts = texts
      @models = models
      @trees = {}
      nils = decided.select { |row| (type = row.type) && holds_nil?(type) && !solely_nil?(type) }
      rows = refused.select { HandedNils.may?(_1) }.group_by(&:path)
      named = nils.map(&:method).uniq.map { Regexp.escape(_1.delete_prefix("self.")) }
      @taken = nils.empty? || rows.empty? ? [] : texts.select { |_, text| text.match?(/\bdef\s+(?:self\.)?(?:#{named.join("|")})(?!\w)/) }.flat_map { |path, _| found_in(path, rows.fetch(path, []), nils) }
      @taken = [] if @taken.none?(&:refused)
      # What a parameter that is only handed on may be asked.
      pool = @taken.flat_map(&:asks).uniq
      @taken = @taken.map { _1.asks.empty? ? _1.with(asks: pool) : _1 }
    end

    attr_reader :taken #: Array[Taken]

    # What to write at the callers of the parameter, with the probes there,
    # and nil where a caller hands on what no test can stand in front of, or
    # one that the checker did not match to the parameter. The texts are the
    # ones the calls were found in.
    # @rbs one: Taken
    # @rbs calls: Array[Parameters::Call]
    #: (Taken, Array[Parameters::Call]) -> [Hash[String, Array[FilteredLists::place]], Array[Probe]]?
    def asked(one, calls)
      places = {} #: Hash[String, Array[FilteredLists::place]]
      probes = [] #: Array[Probe]
      spared = false
      calls.select { _1.reached.include?(one.name) }.group_by { [_1.path, _1.line] }.each_value do |rows|
        return nil if rows.any?(&:spread)

        # A nil that comes with the other parameter too reaches no default.
        if one.beside
          rows, passed = rows.partition { left_out?(one, _1) }
          spared ||= passed.any? { |row| given(one, row)&.then { holds_nil?(_1) } }
          next if rows.empty?
        end

        types = rows.map { given(one, _1) }
        # A keyword or an argument that is not there would be the default's.
        whole = types.compact
        return nil if whole.size < types.size
        next unless (type = whole.find { holds_nil?(_1) })

        asks = asks(type, one.asks)
        # A call has no column, so each one of the line is asked.
        values = handed(one, rows)
        return nil if asks.empty? || values.size < rows.size || values.any? { _1.location.start_line != _1.location.end_line }

        values.each do |value|
          written = asks.map { "#{value.slice}.#{_1};" }.join
          path = rows.fetch(0).path
          (places[path] ||= []) << FilteredLists.over(value.location, "(#{written}#{value.slice})")
          asks.each { probes << Probe.new(path:, line: value.location.start_line, ask: _1) }
        end
      end
      # Where no caller explains the nil of the type, it is from elsewhere.
      [places, probes] if one.beside.nil? || spared || probes.any?
    end

    # Whether the checker refuses the probe for a nil among these rows.
    # @rbs probe: Probe
    # @rbs rows: Array[Diagnostic]
    #: (Probe, Array[Diagnostic]) -> bool
    def self.refused?(probe, rows)
      rows.any? { |row| row.path == probe.path && row.line == probe.line && row.message[REFUSED, 1] == probe.ask }
    end

    # A value that is no nil in place of each read of the parameter, and of
    # the variable that keeps it. In a default the value has to tell the
    # checker nothing of the parameter itself: the body runs for the callers
    # that pass the other one too, and they may hand on the nil.
    # @rbs one: Taken
    #: (Taken) -> Array[FilteredLists::place]
    def self.edits(one)
      one.reads.map { FilteredLists.over(_1.location, one.beside ? "([#{_1.slice}].compact.fetch(0))" : "(#{_1.slice}||::Kernel.raise)") }
    end

    private

    # The type of what a call hands on for the parameter.
    # @rbs one: Taken
    # @rbs row: Parameters::Call
    #: (Taken, Parameters::Call) -> String?
    def given(one, row) = (index = one.index) ? row.arguments[index]&.last : row.keywords[one.parameter]

    # Whether a call leaves out the parameter whose default holds the reads.
    # @rbs one: Taken
    # @rbs row: Parameters::Call
    #: (Taken, Parameters::Call) -> bool
    def left_out?(one, row)
      name, index = one.beside
      index ? row.arguments.size <= index : !row.keywords.key?(name.to_s)
    end

    # @rbs type: String
    #: (String) -> bool
    def holds_nil?(type) = Results.arms(type).any? { _1 == "nil" || _1.end_with?("?") }

    # @rbs type: String
    #: (String) -> bool
    def solely_nil?(type) = Results.arms(type) == ["nil"]

    # The methods to ask of the value: one that its class answers for sure,
    # and else the ones the parameter was refused for.
    # @rbs type: String
    # @rbs refused: Array[String]
    #: (String, Array[String]) -> Array[String]
    def asks(type, refused)
      arms = Results.arms(type).map { _1.delete_suffix("?") } - ["nil"]
      sure = arms.map { |arm| ANSWERS[arm[/\A[\w:]+/].to_s] || ("save" if @models.include?(arm.delete_prefix("::"))) }.uniq
      only = sure.first
      sure.one? && only ? [only] : refused.first(TRIED)
    end

    # @rbs path: String
    # @rbs rows: Array[Diagnostic]
    # @rbs nils: Array[Parameters::Decision]
    #: (String, Array[Diagnostic], Array[Parameters::Decision]) -> Array[Taken]
    def found_in(path, rows, nils)
      found = [] #: Array[Taken]
      defs(tree(path), []) do |owner, node|
        named = "#{"self." if node.receiver}#{node.name}"
        nils.each do |row|
          next unless row.owner.delete_prefix("::") == owner && row.method == named

          index = placed(node, row.parameter) or next
          name = node.name == :initialize ? "::#{owner}.new" : "::#{owner}#{node.receiver ? "." : "#"}#{node.name}"
          place = index if index.is_a?(Integer)
          defaults(node).each do |beside, value|
            on = rows.select { |one| ([one.line, one.column] <=> [value.location.start_line, value.location.start_character_column]).to_i >= 0 && ([one.line, one.column] <=> [value.location.end_line, value.location.end_character_column]).to_i < 0 }
            next if on.empty?

            read = reads(value, row.parameter) or next
            found << Taken.new(path:, name:, parameter: row.parameter, index: place, reads: read, asks: names(on), refused: true, beside:)
          end
          reads = reads(node.body, row.parameter) or next
          reads += kept(path, owner, node, row.parameter) if named == "initialize"
          on = rows.select { |one| reads.any? { |read| one.line.between?(read.location.start_line, read.location.end_line + 1) } }
          found << Taken.new(path:, name:, parameter: row.parameter, index: place, reads:, asks: names(on), refused: on.any?, beside: nil)
        end
      end
      found
    end

    # The place of a parameter that has no default, and `:keyword` for one
    # that is called by its name.
    # @rbs node: Prism::DefNode
    # @rbs name: String
    #: (Prism::DefNode, String) -> (Integer | :keyword | nil)
    def placed(node, name)
      list = node.parameters or return
      return :keyword if list.keywords.any? { _1.is_a?(Prism::RequiredKeywordParameterNode) && _1.name.to_s == name }

      list.requireds.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name.to_s == name }
    end

    # The methods that the rows refuse, the most frequent first.
    # @rbs rows: Array[Diagnostic]
    #: (Array[Diagnostic]) -> Array[String]
    def names(rows) = rows.filter_map { _1.message[REFUSED, 1] }.grep(PLAIN).tally.sort_by { |ask, count| [-count, ask] }.map(&:first)

    # The default of each parameter, with the parameter's name and its place.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[[[String, Integer?], Prism::Node]]
    def defaults(node)
      list = node.parameters or return []
      found = list.optionals.filter_map.with_index { |one, at| [[one.name.to_s, list.requireds.size + at], one.value] if one.is_a?(Prism::OptionalParameterNode) && list.posts.empty? } #: Array[[[String, Integer?], Prism::Node]]
      list.keywords.each { |one| found << [[one.name.to_s, nil], one.value] if one.is_a?(Prism::OptionalKeywordParameterNode) }
      found
    end

    # The reads of the parameter, and nil where the def gives the name
    # another value, or reads it in a shape that no expression can take.
    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> Array[Prism::LocalVariableReadNode]?
    def reads(node, name)
      found = [] #: Array[Prism::LocalVariableReadNode]
      waiting = [node].compact #: Array[Prism::Node]
      while (one = waiting.shift)
        case one
        when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then next
        when Prism::ImplicitNode
          value = one.value
          return nil if value.is_a?(Prism::LocalVariableReadNode) && value.name.to_s == name
        when Prism::LocalVariableReadNode then found << one if one.name.to_s == name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode, Prism::RequiredKeywordParameterNode,
             Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockLocalVariableNode
          return nil if one.name.to_s == name
        end
        waiting.concat(one.compact_child_nodes)
      end
      found unless found.empty?
    end

    # The reads, in the class's body in this file, of the variable that
    # `initialize` puts the parameter in, where no other code of the app
    # writes a variable of the name.
    # @rbs path: String
    # @rbs owner: String
    # @rbs node: Prism::DefNode
    # @rbs name: String
    #: (String, String, Prism::DefNode, String) -> Array[Prism::InstanceVariableReadNode | Prism::CallNode]
    def kept(path, owner, node, name)
      writes = [] #: Array[Prism::InstanceVariableWriteNode]
      each(node) { writes << _1 if _1.is_a?(Prism::InstanceVariableWriteNode) && (value = _1.value).is_a?(Prism::LocalVariableReadNode) && value.name.to_s == name }
      variable = writes.first&.name
      return [] if variable.nil? || writes.size > 1 || @texts.each_value.sum { |text| text.scan(/#{variable}\s*(?:[-+*\/|&]{0,2}=(?![=~>])|,)|\battr_(?:writer|accessor)\b.*:#{variable.to_s.delete_prefix("@")}\b/).size } != 1

      found = [] #: Array[Prism::InstanceVariableReadNode | Prism::CallNode]
      bodies(tree(path), [], owner).each do |body|
        reader = variable.to_s.delete_prefix("@")
        shown = false
        named = false
        each(body) do |one|
          case one
          when Prism::DefNode then named ||= one.name.to_s == reader
          when Prism::CallNode
            shown ||= one.name == :attr_reader && (one.arguments&.arguments || []).any? { |given| given.is_a?(Prism::SymbolNode) && given.unescaped == reader }
          end
        end
        each(body) do |one|
          found << one if one.is_a?(Prism::InstanceVariableReadNode) && one.name == variable
          found << one if shown && !named && one.is_a?(Prism::CallNode) && one.variable_call? && one.name.to_s == reader
        end
      end
      found
    end

    # The bodies of a class in a tree.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs owner: String
    #: (Prism::Node, Array[String], String) -> Array[Prism::Node]
    def bodies(node, nesting, owner)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        nesting += [Implements.path(node.constant_path).to_s.delete_prefix("::")]
        return [node.body].compact if nesting.join("::") == owner
      end
      node.compact_child_nodes.flat_map { bodies(_1, nesting, owner) }
    end

    # Each node but what a class or a module inside it holds.
    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { |child| each(child, &block) unless child.is_a?(Prism::ClassNode) || child.is_a?(Prism::ModuleNode) }
    end

    # What the callers on one line hand on for the parameter, fewer than the
    # calls where the line has another call of the name, or where a value may
    # not say the same when it is read twice.
    # @rbs one: Taken
    # @rbs rows: Array[Parameters::Call]
    #: (Taken, Array[Parameters::Call]) -> Array[Prism::Node]
    def handed(one, rows)
      nodes = calls_at(rows.fetch(0))
      return [] unless nodes.size == rows.size

      nodes.filter_map do |node|
        list = node.arguments&.arguments || [] #: Array[Prism::Node]
        if (index = one.index)
          value = list[index]
        else
          pairs = list.last
          pair = pairs.elements.find { _1.is_a?(Prism::AssocNode) && (key = _1.key).is_a?(Prism::SymbolNode) && key.unescaped == one.parameter } if pairs.is_a?(Prism::KeywordHashNode)
          value = pair.value if pair.is_a?(Prism::AssocNode)
        end
        value if value && plain?(value)
      end
    end

    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> Array[Prism::CallNode]
    def calls_at(call)
      found = [] #: Array[Prism::CallNode]
      waiting = [tree(call.path)] #: Array[Prism::Node]
      while (node = waiting.shift)
        next unless call.line.between?(node.location.start_line, node.location.end_line)

        waiting.concat(node.compact_child_nodes)
        found << node if node.is_a?(Prism::CallNode) && node.name.to_s == call.name && [node.location.start_line, node.message_loc&.start_line].include?(call.line)
      end
      found
    end

    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def plain?(value)
      case value
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::SelfNode, Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode,
           Prism::NumberedReferenceReadNode, Prism::BackReferenceReadNode then true
      when Prism::CallNode
        given = value.arguments&.arguments || [] #: Array[Prism::Node]
        value.block.nil? && (given.empty? || !value.closing_loc.nil?) && (value.message_loc.nil? || value.name == :[] || PLAIN.match?(value.name.to_s)) &&
          (receiver = value.receiver).nil? | (!receiver.nil? && plain?(receiver)) && given.all? { plain?(_1) }
      else false
      end
    end

    # @rbs path: String
    #: (String) -> Prism::Node
    def tree(path) = @trees[path] ||= Trees.parse(@texts[path] || "").value

    # Each def with the class or module it is written in.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (String, Prism::DefNode) -> void
    #: (Prism::Node, Array[String]) { (String, Prism::DefNode) -> void } -> void
    def defs(node, nesting, &block)
      case node
      when Prism::ClassNode, Prism::ModuleNode then nesting += [Implements.path(node.constant_path).to_s.delete_prefix("::")]
      when Prism::DefNode
        yield nesting.join("::"), node if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        return
      end
      node.compact_child_nodes.each { defs(_1, nesting, &block) }
    end
  end
end
