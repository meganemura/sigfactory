# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "literal"
require_relative "outline"
require_relative "parameters"
require_relative "results"
require_relative "specs"
require_relative "trees"

module Sigfactory
  # The calls whose object may answer with another body than the method that
  # the checker names, though the receiver's type is right: a class below the
  # type overrides a library's method (`def label = to_s` in a class, and
  # `def to_s = nil` in one that inherits it), or a definition that no
  # signature shows gives the name (`attr_reader(*FIELDS)`). The checker reads
  # the library's signature there, which says nothing of the project's body.
  # A method the project defines itself has a family instead, whose types it
  # holds already (Results.answered). Pure: texts, the checker's calls, and
  # the caller's answer about a class in, the calls with the place of the
  # other body out. It knows Prism and nothing of Steep, Rails, or files.
  class OverriddenCalls
    # A class or module as the checkers print one, with its own object's mark.
    NAMED = /(singleton\()?::([A-Z]\w*(?:::[A-Z]\w*)*)/ #: Regexp

    # An interface that sigfactory writes of a class's own methods, as
    # `::Order::_Record#note`: what it names is the class's.
    INTERFACE = /::_[A-Z]\w*(?=[#.])/ #: Regexp

    # An interface or an alias in a type, which NAMED reads as what it stands in.
    INTERFACE_TYPE = /::[_a-z]/ #: Regexp

    # An interface of what the view of a helper answers, as
    # `::RoomsHelper::_View#drop_actions`. The type of each of its methods
    # holds what every body gives that may answer (Writer#views_answering), so
    # another one behind the call takes no type away.
    VIEW = /::_View#/ #: Regexp

    # A text without one of these words opens no example group.
    GROUPS = /\b(?:#{Specs::GROUPS.join("|")})\b/ #: Regexp

    # What a method of Ruby's own gives where another gives it, by what the
    # checkers name as reached: an error's message is what its to_s says.
    STANDS_ON = { "::Exception#message" => "to_s" }.freeze #: Hash[String, String]

    # Ruby's methods that give their receiver back, whatever their block
    # gives, so another body behind `tap(&:save)` changes no type.
    KEEPING = %w[::Array#each ::Array#reverse_each ::Enumerable#each_entry ::Hash#each ::Hash#each_key ::Hash#each_value ::Kernel#tap ::Object#tap ::Range#each ::Set#each].freeze #: Array[String]

    # The `tap` that sigfactory writes for a record that may not be saved. It
    # is Ruby's where no text defines one.
    UNSAVED_TAP = /::_Unsaved#tap\z/ #: Regexp
    TAPS = /\b(?:def|alias) +(?:\w+\.)?tap\b|:tap\b|["']tap["']|%[iIwW]\W[^\])}>|]*\btap\b/ #: Regexp

    # What a list, a hash, or a proc holds has a type too, which another body
    # that runs on it could change.
    HOLDING = /[\[{^"]|\buntyped\b/ #: Regexp

    # The object whose code makes the call, as a checker prints its type.
    SELF = /\b(?:self|instance|class)\b/ #: Regexp

    # @rbs @first: ^(String, bool, String, Set[[String, bool]]?, bool) -> String?
    # @rbs @hosted: ^(String, String, Set[[String, bool]]) -> String?
    # @rbs @written: ^(String, String) -> String?
    # @rbs @decided: Set[String]
    # @rbs @bodies: Hash[String, Array[[Integer, Integer, String?, Integer?]]]
    # @rbs @blocks: Hash[String, Hash[Integer?, Array[[Integer, Integer, String?, Integer?]]]]
    # @rbs @passed: Hash[[String, Integer, String], Array[String]]
    # @rbs @taps: bool
    # @rbs @names: Hash[[String, Integer, String], Array[[String, Integer, String]]]

    # first gives the place of a body that may answer a method first on an
    # object of a class or module, of its instances or of itself
    # (Signatures::Writer#answering_first), told the owners of the methods that
    # the checker found, or nil where it names none, and whether the object may
    # be of any class that answers, as one that an interface types. decided
    # holds the methods that a family decides, as the checkers name what a call
    # reached. groups holds the names of the example groups that have a class
    # (Specs), whose blocks run on it and on its instances. hosted gives
    # the place of a class method that may answer on the class of an object
    # that runs a module's methods (Signatures::Writer#answering_classes).
    # written gives the place of a method of the project's own that an object
    # of a class may run under a name (Signatures::Writer#written_for).
    # @rbs texts: Hash[String, String]
    # @rbs groups: Set[String]
    # @rbs decided: Set[String]
    # @rbs first: ^(String, bool, String, Set[[String, bool]]?, bool) -> String?
    # @rbs hosted: ^(String, String, Set[[String, bool]]) -> String?
    # @rbs written: ^(String, String) -> String?
    #: (Hash[String, String], Set[String], ^(String, bool, String, Set[[String, bool]]?, bool) -> String?, ?groups: Set[String], ?hosted: ^(String, String, Set[[String, bool]]) -> String?, ?written: ^(String, String) -> String?) -> void
    def initialize(texts, decided, first, groups: Set.new, hosted: ->(_module, _name, _seen) { nil }, written: ->(_class, _name) { nil })
      @first = first
      @hosted = hosted
      @written = written
      @decided = decided
      @bodies = {}
      @blocks = {}
      @passed = {}
      @names = {}
      @taps = texts.each_value.none? { _1.match?(TAPS) }
      texts.each do |path, text|
        @bodies[path] = []
        root = Trees.parse(text).value
        walk(path, root, nil)
        next if groups.empty? || !text.match?(GROUPS)

        spans = @bodies.fetch(path) #: Array[[Integer, Integer, String?, Integer?]]
        Specs.spans(root, path).each { |name, from, to| spans << [from, to, name, nil] if groups.include?(name) }
      end
    end

    # The calls that another body may answer, each with the place of it. rows
    # say whose method each def is.
    # @rbs rows: Array[Results::Result]
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Results::Result], Array[Parameters::Call]) -> Array[[String, Integer, String, String]]
    def found(rows, calls)
      owners = rows.to_h { |row| [[row.path, row.line], [row.owner.to_s.delete_prefix("::"), row.singleton]] } #: Hash[[String, Integer], [String, bool]]
      none = Set.new #: Set[[String, bool]]
      calls.uniq.flat_map do |call| #$ [String, Integer, String, String]
        next [] unless call.kind == "typed"

        here = [] #: Array[[String, Integer, String, String]]
        reached = call.reached.map { _1.sub(INTERFACE, "") }
        unless !reached.empty? && (reached.all? { @decided.include?(_1) } || call.reached.all? { _1.match?(VIEW) })
          seen = reached.filter_map { |each| [each.delete_prefix("::")[/\A[\w:]+/].to_s, each.match?(/\w\./)] if each.start_with?("::") }.to_set #: Set[[String, bool]]
          on = receivers(call, owners)
          why = on.filter_map { |name, singleton, any| @first.(name, singleton, call.name, seen, any) }.first
          # The checkers type `self.class` in a module as the module's own
          # object, and Ruby gives the class of the object that holds it.
          why ||= on.filter_map { |name, singleton, _| @hosted.(name, call.name, seen) if singleton }.first unless [nil, "const", "self"].include?(call.receiver)
          under = call.reached.filter_map { STANDS_ON[_1] }.first
          why ||= on.filter_map { |name, singleton, _| @written.(name, under) unless singleton }.first if under
          here << [call.path, call.line, call.name, why] if why
        end
        # `rows.map(&:to_s)` calls the method on what the receiver holds.
        next here if keeps?(call)

        (@passed[[call.path, call.line, call.name]] || []).each do |name|
          holding = held(call, owners)
          why = holding.filter_map { |one, singleton| @first.(one, singleton, name, nil, true) }.first
          why ||= holding.filter_map { |one, singleton| @hosted.(one, name, none) if singleton }.first
          here << [call.path, call.line, name, why] if why
        end
        here
      end
    end

    # The names passed as a block, by where they are written, whose every call
    # on the line gives its receiver back.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Set[[String, Integer, String]]
    def kept(calls)
      listed = calls.uniq.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      @names.select { |_, passing| passing.tally.all? { |key, count| (here = listed.fetch(key, [])).size >= count && here.all? { keeps?(_1) } } }.keys.to_set
    end

    private

    # Whether nothing reads what a method passed as the block of the call
    # gives, and the method runs on objects that hold none of another type.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def keeps?(call)
      type = call.receiver_type or return false
      type = type[/\A::(?:Array|Set|Range|Hash)\[(.*)\]\z/m, 1] || type unless call.name == "tap"
      !call.reached.empty? && call.reached.all? { KEEPING.include?(_1) || (@taps && _1.match?(UNSAVED_TAP)) } && !type.match?(HOLDING)
    end

    # The classes and modules that the type of a call's receiver names, or
    # those whose code makes a call on self. The last of each says whether an
    # interface alone types the object, so that it may be of any class.
    # @rbs call: Parameters::Call
    # @rbs owners: Hash[[String, Integer], [String, bool]]
    #: (Parameters::Call, Hash[[String, Integer], [String, bool]]) -> Array[[String, bool, bool]]
    def receivers(call, owners)
      return own(call, owners).map { [_1, _2, false] } if call.receiver.nil?

      type = call.receiver_type.to_s
      Results.arms(type).reject { _1.start_with?("^") }.flat_map do |arm|
        outer = arm
        outer = outer.gsub(/\[[^\[\]]*\]/, "") while outer.match?(/\[[^\[\]]*\]/)
        named = outer.scan(NAMED).map { |own, name| [name.to_s, !own.nil?] } #: Array[[String, bool]]
        named += own(call, owners) if outer.match?(SELF)
        any = outer.scan(INTERFACE_TYPE).size >= named.size
        named.map { [_1, _2, any] } #: Array[[String, bool, bool]]
      end.uniq
    end

    # A body wholly within one block of lines can only own calls there.
    # Keep crossing bodies together, even a class spanning the whole file.
    BLOCK_LINES = 64 #: Integer

    # Self in a def is an object of the def's owner. In the body of a class or
    # an example group the text does not say whether a block runs on the class
    # or an object.
    # @rbs call: Parameters::Call
    # @rbs owners: Hash[[String, Integer], [String, bool]]
    #: (Parameters::Call, Hash[[String, Integer], [String, bool]]) -> Array[[String, bool]]
    def own(call, owners)
      blocks = @blocks[call.path] ||= @bodies.fetch(call.path, []).group_by do |first, last|
        first / BLOCK_LINES if first / BLOCK_LINES == last / BLOCK_LINES
      end
      # Equal spans stay in the same list, in their original order.
      spans = blocks.fetch(call.line / BLOCK_LINES, []) + blocks.fetch(nil, [])
      _, _, name, from = spans.select { |first, last| call.line.between?(first, last) }.max_by { |first, last| [first, -last] }
      owner = from && owners.fetch([call.path, from], nil)
      return [owner] if owner

      [[name || "Object", false], [name || "Object", true]]
    end

    # What a list may hold: the classes that its type names anywhere, and
    # those a name of the type stands in, as Customer in
    # `::Customer::ActiveRecord_Relation`. A list on self holds anything.
    # @rbs call: Parameters::Call
    # @rbs owners: Hash[[String, Integer], [String, bool]]
    #: (Parameters::Call, Hash[[String, Integer], [String, bool]]) -> Array[[String, bool]]
    def held(call, owners)
      type = call.receiver_type.to_s
      return [["Object", false]] if call.receiver.nil? || type == "self"

      named = type.scan(NAMED).flat_map do |own, name|
        parts = name.to_s.split("::")
        parts.each_index.map { |last| [parts.take(last + 1).join("::"), !own.nil?] } #: Array[[String, bool]]
      end
      (type.match?(SELF) ? named + own(call, owners) : named).uniq
    end

    # The lines of each class body and each def, and the names that a call
    # passes as its block.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs owner: String?
    #: (String, Prism::Node, String?) -> void
    def walk(path, node, owner)
      first = node.location.start_line
      last = node.location.end_line
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = Outline.written(node.constant_path).to_s
        owner = name.start_with?("::") || owner.nil? ? name.delete_prefix("::") : "#{owner}::#{name}"
        @bodies.fetch(path) << [first, last, owner, nil]
      when Prism::DefNode
        @bodies.fetch(path) << [first, last, owner, first]
      when Prism::CallNode
        block = node.block
        symbol = block.expression if block.is_a?(Prism::BlockArgumentNode)
        if symbol.is_a?(Prism::SymbolNode)
          [first, node.message_loc&.start_line].compact.uniq.each { |line| (@passed[[path, line, node.name.to_s]] ||= []) << Literal.symbol(symbol.unescaped).to_s }
          (@names[[path, symbol.location.start_line, Literal.symbol(symbol.unescaped).to_s]] ||= []) << [path, node.message_loc&.start_line || first, node.name.to_s]
        end
      end
      node.compact_child_nodes.each { walk(path, _1, owner) }
    end
  end
end
