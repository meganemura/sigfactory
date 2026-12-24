# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "computed_names"
require_relative "elsewhere"
require_relative "given_names"
require_relative "../literal"
require_relative "loaded_files"
require_relative "../outline"
require_relative "../redefined"

module Sigfactory
  # The names that a call by a computed name can take, and the code that a
  # string with an interpolation can hold, where a parameter gives them and
  # every call of the method writes a symbol there:
  # `def self.within(parent) = define_method(:up) { send(parent) }` with
  # `within :book` sends book alone. It is pure: every text of the app in,
  # checked or not, and the methods that a library may call; the names and
  # the code out. It knows Prism and no checker, no file, and no Rails.
  #
  # A block that runs once for each argument of a rest parameter reads one of
  # them: `def self.priced(*fields) = fields.each { |field| ... send(field) }`.
  #
  # GivenNames settles the sends of a class method and of a private method by
  # a rule of its own, and its names stand here as they are.
  #
  # The methods are settled together. The first call that hands one of them
  # a value no text writes would come from a call by a name, or from code in
  # a string, that these texts do not settle, or that an earlier such call
  # gave its name. So where every way to call by a value is settled as long
  # as all of the methods are, no such call comes first, and none comes.
  module SettledSends
    # names holds the names each line's computed sends can take, and code
    # what each line's interpolated strings can hold, by path and line. A
    # line with one that is not settled is left out. reads holds the same
    # names by path and the offset of the read that a send takes. ends holds,
    # for the lines of names, what the names begin and end with that the
    # text gives in part (Elsewhere.ends), and how many arguments follow.
    Found = Data.define(
      :names, #: Hash[[String, Integer], Array[String]]
      :code, #: Hash[[String, Integer], Array[String]]
      :reads, #: Hash[String, Hash[Integer, Array[String]]]
      :ends #: Hash[[String, Integer], Array[[String, String, Integer?]]]
    )

    NONE = Found.new(names: Hash.new.freeze, code: Hash.new.freeze, reads: Hash.new.freeze, ends: Hash.new.freeze) #: Found

    # One use of a parameter: the def, the last name of the class or module
    # around it, the call, and the reads that its name or its code takes.
    Use = Data.define(
      :path, #: String
      :owner, #: String
      :method, #: Prism::DefNode
      :level, #: Integer
      :call, #: Prism::CallNode
      :reads, #: Array[Prism::LocalVariableReadNode]
      :each #: Symbol? -- the one of them that is each argument of a rest parameter in turn
    )

    class Use
      # The method as Reflect takes it: a library may reach it on any
      # receiver, as a class's own, and on its own self, as an object's.
      #: () -> String
      def key = "#{owner}*#{method.name}"
    end

    # The calls by a name, which run it at once.
    SENDS = (ClosedWorld::SENDS + ClosedWorld::TRIES).freeze #: Array[Symbol]

    # The calls that take a name and run it, or run code, when something
    # hands them on by their own name (`x.method(:send).call(name)`).
    HANDED = (SENDS + ClosedWorld::METHOD_OBJECTS + ClosedWorld::STRING_EVALS).to_set.freeze #: Set[Symbol]

    # The other calls that take the name of a method.
    NAMED = (Elsewhere::NAMED.to_a + ComputedNames::ENUMERATORS - SENDS).to_set.freeze #: Set[Symbol]

    # The methods whose callers in the libraries `of` has to know.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Array[String]
    def self.asked(texts)
      texts.flat_map do |text|
        next [] unless text.match?(MAY)

        uses(["", Prism.parse(text).value]).reject { _1.owner.empty? }.map(&:key)
      end.uniq.sort
    end

    MAY = /\b(?:#{Regexp.union((SENDS + ClosedWorld::STRING_EVALS).map(&:to_s)).source})\b/ #: Regexp

    # callers holds what the calls of the libraries pass each method, by the
    # keys `asked` gives. A method it lacks is not settled.
    # @rbs texts: Hash[String, String]
    # @rbs callers: Hash[String, Array[Array[String?]?]]
    #: (Hash[String, String], Hash[String, Array[Array[String?]?]]) -> Found
    def self.of(texts, callers)
      trees = [] #: Array[[String, Prism::Node]]
      given = Hash.new.compare_by_identity #: Hash[Prism::Node, Array[String]]
      whole = true
      words = Set.new #: Set[String]
      texts.each do |path, text|
        found = Elsewhere.trees(path, text)
        if found.empty?
          # A text no one parsed may call any method that it spells, and one
          # by a value it holds.
          whole = false if !LoadedFiles.foreign?(text) && text.scrub.match?(Elsewhere::SENT)
        else
          found.each { trees << [path, _1] }
          # The names go by offset, and the Ruby of tags has others.
          given.merge!(GivenNames.reads(path, text, found.fetch(0))) unless text.include?("<%")
        end
        text.scrub.scan(Elsewhere::WORD) { |word| words << word.to_s } if found.empty? || !Elsewhere.ruby?(path, text)
      end
      # A name that takes the next one, or that makes an object, says less
      # than what it runs.
      given.reject! { |_, names| takes?(names) }
      uses = trees.flat_map { uses(_1) }
      finders = FINDERS.reject { |name| words.include?(name.to_s) || trees.any? { |_, tree| spells?(tree, name) } }
      whole &&= !uses.empty? && trees.none? { |path, tree| Redefined.binds?(tree) || handed_on?(tree, path.start_with?("test/", "spec/") ? finders : []) }
      strings = trees.flat_map { |path, tree| evals(tree).map { [path, _1] } } #: Array[[String, Prism::CallNode]]
      none = {} #: Hash[Prism::Node, Array[String]]
      known, filled = (settle(trees, strings, uses, words, callers, given) if whole) || [given, none]
      found(trees, strings, known, filled)
    end

    # The names of each read, and the code of each call, that are settled as
    # long as all of them are; nil where none is.
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs strings: Array[[String, Prism::CallNode]]
    # @rbs uses: Array[Use]
    # @rbs words: Set[String]
    # @rbs callers: Hash[String, Array[Array[String?]?]]
    # @rbs given: Hash[Prism::Node, Array[String]]
    #: (Array[[String, Prism::Node]], Array[[String, Prism::CallNode]], Array[Use], Set[String], Hash[String, Array[Array[String?]?]], Hash[Prism::Node, Array[String]]) -> [Hash[Prism::Node, Array[String]], Hash[Prism::Node, Array[String]]]?
    def self.settle(trees, strings, uses, words, callers, given)
      procs = Redefined.proc_constants(trees.map(&:last))
      affixed = trees.any? { |_, tree| Elsewhere::AFFIXES.any? { |name| spells?(tree, name.to_sym) || called?(tree, name.to_sym) } }
      # A library's call with nothing for the rest parameter runs its block for
      # no name.
      left = uses.reject { |use| joined?(use, affixed) || words.include?(use.method.name.to_s) || use.owner.empty? || !callers[use.key]&.none? { fits?(use.method, _1) && !(use.each && _1&.size == use.method.parameters&.requireds&.size) } }
      # What the calls that the texts show pass, with no send read yet. The
      # code that a string holds calls too, and may give a string more to
      # hold, so the texts are read again until they say the same.
      shown = passed(trees)
      codes = [] #: Array[[String, String]]
      ROUNDS.times do
        before = [left.size, codes]
        known = given.dup
        filled = Hash.new.compare_by_identity #: Hash[Prism::Node, Array[String]]
        left = left.select do |use|
          rows = rows(use, shown) or next false
          if code?(use)
            filled[use.call] = rows.map { fill(_1, use) }.uniq
          else
            names = rows.map { _1.values.fetch(0) }.uniq
            next false if takes?(names)

            known[use.reads.fetch(0)] = names
          end
          true
        end
        # Code in a string calls as any other text does, and writes the
        # locals of the def that runs it.
        codes = [] #: Array[[String, String]]
        changed = Hash.new.compare_by_identity #: Hash[Prism::Node, Set[Symbol]]
        written = strings.flat_map do |path, call|
          code = filled[call] || literal(call) or return
          code.map do |text|
            codes << [path, text]
            parsed = Prism.parse(text)
            return unless parsed.success? && !Redefined.binds?(parsed.value) && !handed_on?(parsed.value) && evals(parsed.value).empty?

            within(parsed.value) { |node| (changed[call] ||= Set.new) << (_ = node).name if WRITES.any? { node.is_a?(_1) } }
            [path, parsed.value] #: [String, Prism::Node]
          end
        end
        macros = Redefined.macro_calls(trees + written, known, procs)
        left = left.select do |use|
          macros.key?(use.method.name) && evals(use.method).none? { |call| use.reads.any? { |read| changed[call]&.include?(read.name) } }
        end
        return [known, filled] if [left.size, codes] == before
        return if left.empty?

        shown = passed(trees + written)
      end
      nil
    end
    private_class_method :settle

    # How often the texts are read again before nothing counts as settled.
    ROUNDS = 12 #: Integer

    # The nodes that write a local.
    WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode,
              Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode].freeze #: Array[Class]

    # What each call of a name passes.
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> Hash[Symbol, Array[Array[Prism::Node]]]
    def self.passed(trees)
      found = Hash.new { |hash, name| hash[name] = [] } #: Hash[Symbol, Array[Array[Prism::Node]]]
      trees.each { |_, tree| within(tree) { found[_1.name] << (_1.arguments&.arguments || []) if _1.is_a?(Prism::CallNode) } }
      found
    end
    private_class_method :passed

    # Whether one of the names takes the name of what it runs, or runs more
    # than a call of it says.
    # @rbs names: Array[String]
    #: (Array[String]) -> bool
    def self.takes?(names) = names.any? { Elsewhere::TAKES.include?(Literal.symbol(_1)) }
    private_class_method :takes?

    # Whether a call of a library runs the method: Ruby raises on one that
    # passes more or fewer arguments than it takes. nil may be any number.
    # @rbs method: Prism::DefNode
    # @rbs passed: Array[String?]?
    #: (Prism::DefNode, Array[String?]?) -> bool
    def self.fits?(method, passed)
      least, most = Redefined.arity(method)
      passed.nil? || passed.size >= least && (most.nil? || passed.size <= most)
    end
    private_class_method :fits?

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs strings: Array[[String, Prism::CallNode]]
    # @rbs known: Hash[Prism::Node, Array[String]]
    # @rbs filled: Hash[Prism::Node, Array[String]]
    #: (Array[[String, Prism::Node]], Array[[String, Prism::CallNode]], Hash[Prism::Node, Array[String]], Hash[Prism::Node, Array[String]]) -> Found
    def self.found(trees, strings, known, filled)
      names = {} #: Hash[[String, Integer], Array[String]?]
      reads = {} #: Hash[String, Hash[Integer, Array[String]]]
      ends = {} #: Hash[[String, Integer], Array[[String, String, Integer?]]]
      twice = trees.map(&:first).tally.select { |_, count| count > 1 }
      trees.each do |path, tree|
        # So does one that hands a macro a name, whatever its send can take.
        Elsewhere.handlers(tree).each { join(names, [path, _1.location.start_line], nil) }
        within(tree) do |node|
          next unless node.is_a?(Prism::CallNode)

          given = node.arguments&.arguments || [] #: Array[Prism::Node]
          first = given.first
          unless SENDS.include?(node.name)
            # Another call of the line takes a name that nothing settles.
            join(names, [path, node.location.start_line], nil) if NAMED.include?(node.name) && !given.all? { literal?(_1) }
            next
          end
          next if first.nil? || first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)

          sent = known[first] || Outline.choices(first)&.then { _1 unless takes?(_1) }
          (reads[path] ||= {})[first.location.start_offset] = sent if sent && !twice.key?(path)
          # A read is a local, so a name with ends has no names of its own.
          place = [path, node.location.start_line] #: [String, Integer]
          part = Elsewhere.ends(first)
          (ends[place] ||= []) << [part.fetch(0), part.fetch(1), Elsewhere.passes(node)] if part
          join(names, place, part ? sent.to_a : sent)
        end
      end
      code = {} #: Hash[[String, Integer], Array[String]?]
      strings.each { |path, call| join(code, [path, call.location.start_line], filled[call]) unless literal(call) }
      names = names.compact
      Found.new(names:, code: code.compact, reads:, ends: ends.slice(*names.keys))
    end
    private_class_method :found

    # Whether a library may run the method by a name that it joins.
    # @rbs use: Use
    # @rbs affixed: bool -- whether a text calls one of Elsewhere::AFFIXES
    #: (Use, bool) -> bool
    def self.joined?(use, affixed)
      ways = Elsewhere.joined(use.method.name.to_s)
      ways.any? { _1 != :affix || affixed }
    end
    private_class_method :joined?

    # @rbs tree: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.called?(tree, name)
      within(tree) { return true if _1.is_a?(Prism::CallNode) && _1.name == name }
      false
    end
    private_class_method :called?

    # Adds what one call of a line can take. nil, for one that is not
    # settled, stays.
    # @rbs table: Hash[[String, Integer], Array[String]?]
    # @rbs place: [String, Integer]
    # @rbs more: Array[String]?
    #: (Hash[[String, Integer], Array[String]?], [String, Integer], Array[String]?) -> void
    def self.join(table, place, more)
      held = table.fetch(place, [])
      table[place] = held && more ? held | more : nil
    end
    private_class_method :join

    # For each call of the method, the symbols it writes for the parameters
    # that the use reads, by name; nil where one writes another value.
    # @rbs use: Use
    # @rbs shown: Hash[Symbol, Array[Array[Prism::Node]]]
    #: (Use, Hash[Symbol, Array[Array[Prism::Node]]]) -> Array[Hash[Symbol, String]]?
    def self.rows(use, shown)
      method = use.method
      calls = shown.fetch(method.name, [])
      return if calls.empty? || Redefined.runs_first?(method, apart: true)

      parameters = method.parameters or return
      calls.flat_map do |arguments|
        choices = use.reads.uniq(&:name).map do |read|
          index = parameters.requireds.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == read.name }
          if index then values = [arguments[index]]
          elsif use.each == read.name then values = apiece(arguments, parameters, code?(use)) or return
          else values = [Redefined.keyword_value(arguments, read.name)]
          end
          # A string can be changed in place before the method reads it.
          values.map { |value| value.is_a?(Prism::SymbolNode) ? [read.name, value.unescaped] : (return nil) }
        end
        choices.empty? ? [] : choices.fetch(0).product(*choices.drop(1)).map(&:to_h)
      end
    end
    private_class_method :rows

    # The arguments that a rest parameter takes; nil where a splat gives
    # some. A hash is no name, and a send of one raises, but code can hold
    # the text of one.
    # @rbs arguments: Array[Prism::Node]
    # @rbs parameters: Prism::ParametersNode
    # @rbs code: bool
    #: (Array[Prism::Node], Prism::ParametersNode, bool) -> Array[Prism::Node]?
    def self.apiece(arguments, parameters, code)
      return if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::BlockArgumentNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      given = arguments.drop(parameters.requireds.size + parameters.optionals.size)
      code ? given : given.grep_v(Prism::KeywordHashNode)
    end
    private_class_method :apiece

    # @rbs use: Use
    #: (Use) -> bool
    def self.code?(use) = ClosedWorld::STRING_EVALS.include?(use.call.name)
    private_class_method :code?

    # @rbs row: Hash[Symbol, String]
    # @rbs use: Use
    #: (Hash[Symbol, String], Use) -> String
    def self.fill(row, use)
      text = use.call.arguments&.arguments&.first
      parts = text.is_a?(Prism::InterpolatedStringNode) ? text.parts : [] #: Array[Prism::Node]
      parts.map { |part| part.is_a?(Prism::StringNode) ? part.unescaped : row.fetch((_ = part).statements.body.first.name) }.join
    end
    private_class_method :fill

    # The code of a call that runs a string written in whole.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]?
    def self.literal(call)
      text = call.arguments&.arguments&.first
      [text.unescaped] if text.is_a?(Prism::StringNode)
    end
    private_class_method :literal

    # The calls of a tree that run a string.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::CallNode]
    def self.evals(tree)
      found = [] #: Array[Prism::CallNode]
      within(tree) { found << _1 if _1.is_a?(Prism::CallNode) && ClosedWorld::STRING_EVALS.include?(_1.name) && _1.arguments }
      found
    end
    private_class_method :evals

    # The calls that compare a name or ask for it, and run nothing by it.
    ASKS = %i[== != === respond_to?].freeze #: Array[Symbol]

    # What a system test calls to press what a page shows (Capybara). Its one
    # argument is the text of a button or a link, as in `click_on "send"`.
    # A send needs a name after its own, and nothing here gives it one.
    FINDERS = %i[click_on click_button click_link click_link_or_button].freeze #: Array[Symbol]

    # Whether a text names a method other than by a call, so that the app may
    # have one of its own.
    # @rbs tree: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.spells?(tree, name)
      within(tree) do |node|
        return true if node.is_a?(Prism::DefNode) && node.name == name
        return true if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && Literal.symbol(node.unescaped) == name
      end
      false
    end
    private_class_method :spells?

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.literal?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    private_class_method :literal?

    # Whether a text hands on, as a value, the name of a method that calls
    # by a name or runs code: what is called through it then shows nowhere.
    # The first name that a call by a name takes is read as that call
    # (Redefined.sent), and a key names nothing.
    # finders holds the names of FINDERS that the app has no method of.
    # @rbs tree: Prism::Node
    # @rbs finders: Array[Symbol]
    #: (Prism::Node, ?Array[Symbol]) -> bool
    def self.handed_on?(tree, finders = [])
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        case node
        when Prism::AssocNode
          nodes << node.value
          nodes << node.key unless node.key.is_a?(Prism::SymbolNode)
          next
        when Prism::SymbolNode, Prism::StringNode
          return true if HANDED.include?(Literal.symbol(node.unescaped))
        when Prism::CallNode
          if finders.include?(node.name) && node.block.nil? && node.arguments&.arguments&.then { _1.size == 1 && _1.first.is_a?(Prism::StringNode) }
            nodes << (_ = node.receiver) if node.receiver
            next
          end
          if ASKS.include?(node.name)
            given = node.arguments&.arguments || [] #: Array[Prism::Node]
            nodes.concat([node.receiver, node.block].compact, given.reject { literal?(_1) })
            next
          end
        when Prism::DefNode then return true if HANDED.include?(node.name)
        when Prism::AliasMethodNode
          return true if [node.new_name, node.old_name].any? { !_1.is_a?(Prism::SymbolNode) }
        end
        nodes.concat(node.compact_child_nodes)
      end
      false
    end
    private_class_method :handed_on?

    # The calls by a name, and of code in a string, that take required
    # parameters of the def around them and nothing else that is computed.
    # @rbs entry: [String, Prism::Node]
    #: ([String, Prism::Node]) -> Array[Use]
    def self.uses(entry)
      path, tree = entry
      found = [] #: Array[Use]
      left = [[tree, "", nil, 0, nil]] #: Array[[Prism::Node, String, Prism::DefNode?, Integer, [Symbol, Integer]?]]
      while (each = left.pop)
        node, owner, method, level, turn = each
        case node
        when Prism::ClassNode, Prism::ModuleNode then owner, method, turn = node.name.to_s, nil, nil
        when Prism::DefNode then method, level, turn = node, 0, nil
        when Prism::BlockNode, Prism::LambdaNode then level += 1
        when Prism::CallNode
          reads = method ? taken(node) : nil
          if method && reads
            in_turn, others = reads.partition { |read| turn && read.name == turn.first && read.depth == level - turn.last && !Redefined.writes?(method, read.name) }
            found << Use.new(path:, owner:, method:, level:, call: node, reads:, each: in_turn.first&.name) if others.all? { parameter?(method, level, _1) }
          end
          if method && level.zero? && (name = each_of_rest(method, node))
            left << [node.block || node, owner, method, level, [name, 1]]
            next
          end
        end
        node.compact_child_nodes.each { left << [_1, owner, method, level, turn] }
      end
      found
    end
    private_class_method :uses

    # The parameter of the block that a call right in the def runs for each
    # argument of the def's rest parameter: `fields.each do |field|`. The def
    # does nothing else with the list, so it holds what the caller wrote.
    # @rbs method: Prism::DefNode
    # @rbs call: Prism::CallNode
    #: (Prism::DefNode, Prism::CallNode) -> Symbol?
    def self.each_of_rest(method, call)
      parameters = method.parameters
      rest = parameters&.rest
      block = call.block
      return unless parameters && parameters.posts.empty? && rest.is_a?(Prism::RestParameterNode) && (list = rest.name)
      return unless call.name == :each && call.arguments.nil? && (on = call.receiver).is_a?(Prism::LocalVariableReadNode) && on.name == list && block.is_a?(Prism::BlockNode)

      taken = block.parameters
      only = taken.parameters if taken.is_a?(Prism::BlockParametersNode)
      one = only.requireds.first if only && only.compact_child_nodes.size == 1
      return unless one.is_a?(Prism::RequiredParameterNode) && one.name != list && taken.is_a?(Prism::BlockParametersNode) && taken.locals.empty?

      reads = 0
      within(method) do |node|
        reads += 1 if node.is_a?(Prism::LocalVariableReadNode) && node.name == list
        return if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) || (node.is_a?(Prism::CallNode) && node.receiver.equal?(call))
      end
      one.name if reads == 1 && !Redefined.writes?(method, list)
    end
    private_class_method :each_of_rest

    # The locals that give a call the name it calls, or the parts of the
    # code it runs; nil where another value does.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::LocalVariableReadNode]?
    def self.taken(call)
      first = call.arguments&.arguments&.first
      if SENDS.include?(call.name)
        [first] if first.is_a?(Prism::LocalVariableReadNode)
      elsif ClosedWorld::STRING_EVALS.include?(call.name) && first.is_a?(Prism::InterpolatedStringNode)
        inner = first.parts.reject { _1.is_a?(Prism::StringNode) }.map do |part|
          body = part.is_a?(Prism::EmbeddedStatementsNode) ? part.statements&.body || [] : [] #: Array[Prism::Node]
          one = body.first
          return nil unless body.size == 1 && one.is_a?(Prism::LocalVariableReadNode)

          one
        end
        inner unless inner.empty?
      end
    end
    private_class_method :taken

    # Whether the read gives a required parameter of the def, which the def
    # never writes. Every text is asked for a binding, which could.
    # @rbs method: Prism::DefNode
    # @rbs level: Integer
    # @rbs read: Prism::LocalVariableReadNode
    #: (Prism::DefNode, Integer, Prism::LocalVariableReadNode) -> bool
    def self.parameter?(method, level, read)
      parameters = method.parameters
      return false unless parameters && read.depth == level && !Redefined.writes?(method, read.name)

      parameters.requireds.any? { _1.is_a?(Prism::RequiredParameterNode) && _1.name == read.name } ||
        parameters.keywords.any? { _1.is_a?(Prism::RequiredKeywordParameterNode) && _1.name == read.name }
    end
    private_class_method :parameter?

    # @rbs tree: Prism::Node
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def self.within(tree)
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        yield node
      end
    end
    private_class_method :within
  end
end
