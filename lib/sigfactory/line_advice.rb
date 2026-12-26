# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "facts"
require_relative "passed_values"
require_relative "signatures"
require_relative "trees"

module Sigfactory
  # Where one line of RBS would settle the most calls: the methods whose
  # untyped parameters the project's untyped receivers come from, most calls
  # first. What comes from outside the code can't be inferred from it, so a
  # person has to say it, and this says which method to start with.
  # Pure: the texts, the calls the checker found, and the methods in, rows
  # out. It writes no type and takes none for granted. A count is a ceiling:
  # a call behind the parameter may meet the next untyped value. A class it
  # suggests has the methods the code calls on the value. How a value is used
  # never proves its class, so a suggestion stays out of the line to write.
  # With what the tests passed (PassedValues), a row that a person can answer
  # with a yes comes before one to choose in, and that before one to think
  # about, and says which test to look at.
  class LineAdvice
    # One method to write a line for. count is how many calls with an untyped
    # receiver lead back to its parameters, use how the code calls it, and
    # signature the line to start from, with the types its calls pass.
    Row = Data.define(
      :count, #: Integer
      :method, #: String
      :path, #: String
      :line, #: Integer
      :parameters, #: Array[String]
      :use, #: String
      :passes, #: String
      :signature, #: String
      :asks, #: Hash[String, Array[String]] -- the methods the code calls on each parameter's value, those that every object has left out
      :candidates, #: Hash[String, Array[String]] -- the few classes that have all of them
      :passed, #: Hash[String, Array[PassedValues::Shape]] -- what the calls of a run gave each parameter
      :answer, #: String -- what is left for a person: "yes", "choose", or "think"
      :line_if_yes #: String? -- the line with the type of each question in it, where a yes answers them all
    )

    # What a person has to do, least first.
    ANSWERS = %w[yes choose think].freeze #: Array[String]

    # A test passes one to read what the code prints, where the program
    # passes an IO.
    STAND_IN = "StringIO" #: String

    class Row
      # What a person can do about it, by who calls the method. A method made
      # private is typed from its calls, so that helps only where they pass
      # typed values.
      #: () -> String
      def advice
        write = "write the line in sig/"
        case use
        when "written" then "its line in sig/ leaves them untyped: narrow it"
        when "private" then "it is private, and its calls do not settle its types: #{write}"
        when "constructor" then "it takes what the callers of new give: #{write}"
        when "unused" then "no call the checker could resolve reaches it, so it is probably public API or called by a framework: #{write}"
        when "self"
          if passes == "typed" then "only its own class calls it, with these types: make it private, or #{write}"
          else "only its own class calls it: #{write}; private alone gives no type, as the calls pass untyped values"
          end
        else "other code here calls it: #{write}"
        end
      end

      #: () -> Hash[Symbol, untyped]
      def to_h = super().merge(advice: advice, passed: passed.transform_values { |shapes| shapes.map(&:to_h) })

      #: () -> String
      def to_s
        guesses = parameters.flat_map { |name| [seen(name), fitting(name)] }.compact.map { "\n    #{_1}" }
        yes = "\n    if yes: #{line_if_yes}" if line_if_yes && line_if_yes != signature
        "up to #{count}  #{method} (#{parameters.join(", ")})  #{path}:#{line}\n    #{signature}\n    #{advice}#{guesses.join}#{yes}"
      end

      private

      # What the calls of the run gave a parameter, as a question.
      #: (String) -> String?
      def seen(name)
        shapes = passed[name] or return
        types = shapes.map(&:type)
        parts = shapes.map do |shape|
          calls = shape.calls ? " in #{shape.calls} #{shape.calls == 1 ? "call" : "calls"}" : ""
          "#{shape.type}#{calls}#{", first from #{shape.from}" if shape.from}"
        end
        return "the tests passed too many kinds of #{name} for a question: #{parts.join("; ")}" if types.include?(PassedValues::MORE)

        stand_in = " (a test often passes a StringIO where the program passes an IO)" if types.include?(STAND_IN)
        "is #{name} always #{types.join(" or ")}? the tests passed #{"only " if types.size == 1}#{parts.join("; ")}#{stand_in}"
      end

      # The classes that have what the code calls on a parameter: a question
      # where no test says more, else what the tests may not show.
      #: (String) -> String?
      def fitting(name)
        classes = candidates[name] or return
        calls = "the code calls #{asks.fetch(name).join(", ")} on it"
        return "is #{name} a #{classes.join(" or ")}? #{calls}" unless passed.key?(name)

        others = classes - passed.fetch(name).map(&:type)
        "or any #{others.join(" or ")}? #{calls}" unless others.empty?
      end
    end

    # A def of the checked code.
    Def = Data.define(
      :path, #: String
      :owner, #: String
      :singleton, #: bool
      :node #: Prism::DefNode
    )

    class Def
      #: () -> String
      def id = "#{owner}#{singleton ? "." : "#"}#{node.name}"
    end

    # A parameter that a value comes from.
    Source = Data.define(
      :definition, #: Def
      :name #: String
    )

    # Past this many types, a parameter's calls say nothing a line can use,
    # and past this many classes, a suggestion names none.
    MOST_TYPES = 3 #: Integer

    # @rbs @calls: Array[Parameters::Call]
    # @rbs @methods: Hash[String, Facts::Method]
    # @rbs @results: Hash[String, String]
    # @rbs @written: Set[String]
    # @rbs @settled: Set[String]
    # @rbs @defs: Hash[String, Def]
    # @rbs @nodes: Hash[String, Array[Prism::Node]]
    # @rbs @parents: Hash[Prism::Node, Prism::Node]
    # @rbs @within: Hash[Prism::Node, Def]
    # @rbs @writes: Hash[[String, String], Array[Prism::Node]]
    # @rbs @owners: Hash[Prism::Node, String]
    # @rbs @paths: Hash[Prism::Node, String]
    # @rbs @reached: Hash[[String, Integer, String], Array[String]]
    # @rbs @sites: Hash[String, Array[Prism::CallNode]]
    # @rbs @found: Hash[Prism::Node, Source?]
    # @rbs @asks: Hash[[String, String], Array[String]]?

    # @rbs texts: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs methods: Hash[String, Facts::Method] -- each method the project defines, as "Cart#add"
    # @rbs results: Hash[String, String] -- the result type of each that has one
    # @rbs written: Set[String] -- the methods the project's own signature files declare with an untyped parameter
    # @rbs settled: Set[String] -- each parameter that has a type, as "Cart#add item"
    #: (Hash[String, String], calls: Array[Parameters::Call], methods: Hash[String, Facts::Method], ?results: Hash[String, String], ?written: Set[String], ?settled: Set[String]) -> void
    def initialize(texts, calls:, methods:, results: {}, written: Set.new, settled: Set.new)
      @asks = nil
      @calls = calls
      @methods = methods
      @results = results
      @written = written
      @settled = settled
      @defs = {}
      @nodes = {}
      @parents = {} #: Hash[Prism::Node, Prism::Node]
      @within = {} #: Hash[Prism::Node, Def]
      @owners = {} #: Hash[Prism::Node, String]
      @paths = {} #: Hash[Prism::Node, String]
      @found = {} #: Hash[Prism::Node, Source?]
      [@parents, @within, @owners, @paths, @found].each(&:compare_by_identity)
      @writes = Hash.new { |hash, key| hash[key] = [] }
      texts.each do |path, text|
        @nodes[path] = []
        read(path, Trees.parse(text).value, [], false, nil)
      end
      by_place = calls.group_by do |call|
        [call.path, call.line, call.name] #: [String, Integer, String]
      end
      @reached = by_place.transform_values { |all| all.flat_map(&:reached).map { _1.delete_prefix("::") }.uniq }
      @sites = Hash.new { |hash, key| hash[key] = [] }
      @nodes.each do |path, nodes|
        nodes.each do |node|
          next unless node.is_a?(Prism::CallNode)

          reached(node, path).each { @sites[_1] << node }
        end
      end
    end

    # How many calls have an untyped receiver.
    #: () -> Integer
    def untyped_calls = @calls.count { _1.receiver_type == "untyped" }

    # The rows a yes settles come first, then most calls first.
    # @rbs classes: Hash[Array[String], Array[String]] -- for each group of names in asks, the classes that have them all
    # @rbs passed: PassedValues -- what the calls of a run gave the parameters
    # @rbs plain: Set[String] -- the classes that a signature declares with no type parameter, whose name alone is a type
    #: (?Hash[Array[String], Array[String]], ?passed: PassedValues, ?plain: Set[String]) -> Array[Row]
    def rows(classes = {}, passed: PassedValues.new, plain: Set.new)
      held = Hash.new { |hash, key| hash[key] = Hash.new(0) } #: Hash[Def, Hash[String, Integer]]
      untyped = @calls.select { _1.receiver_type == "untyped" }.map { [_1.path, _1.line, _1.name] }.tally
      @nodes.each do |path, nodes|
        nodes.each do |node|
          next unless node.is_a?(Prism::CallNode) && node.receiver

          place = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
          next unless untyped.fetch(place, 0).positive?

          untyped[place] -= 1
          source = source_of(node.receiver) or next
          held[source.definition][source.name] += 1
        end
      end
      held.map { |definition, names| row(definition, names, classes, passed, plain) }.sort_by { [ANSWERS.index(_1.answer) || ANSWERS.size, -_1.count, _1.method] }
    end

    # The methods the code calls on the value of each parameter, by the
    # parameter's method and name.
    #: () -> Hash[[String, String], Array[String]]
    def asks = @asks ||= asked

    private

    #: () -> Hash[[String, String], Array[String]]
    def asked
      asks = Hash.new { |hash, key| hash[key] = [] } #: Hash[[String, String], Array[String]]
      @nodes.each_value do |nodes|
        nodes.each do |node|
          next unless node.is_a?(Prism::CallNode) && (receiver = node.receiver)

          name = node.name.to_s
          next if Object.method_defined?(name)

          held_by(receiver).each { asks[[_1.definition.id, _1.name]] << name }
        end
      end
      asks.transform_values { _1.uniq.sort }
    end

    # @rbs definition: Def
    # @rbs names: Hash[String, Integer]
    # @rbs classes: Hash[Array[String], Array[String]]
    # @rbs passed: PassedValues
    # @rbs plain: Set[String]
    #: (Def, Hash[String, Integer], Hash[Array[String], Array[String]], PassedValues, Set[String]) -> Row
    def row(definition, names, classes, passed, plain)
      id = definition.id
      method = @methods[id]
      parameters = @methods.key?(id) ? method.parameters : LineAdvice.parameters(definition.node)
      callers = callers_of(definition)
      types = parameters.to_h { [_1.name.to_s, passed(callers, parameters, _1)] }
      known = types.compact #: Hash[String, String]
      ordered = parameters.map { _1.name.to_s }.select { names.key?(_1) }
      spelled = "#{"self." if definition.singleton}#{definition.node.name}"
      result = definition.node.name == :initialize ? "void" : @results.fetch(id, "untyped")
      yields = parameters.any? { _1.kind == "block" } || @nodes.fetch(definition.path).any? { |node| node.is_a?(Prism::YieldNode) && @within[node].equal?(definition) }
      own = ordered.filter_map { |name| (all = asks[[id, name]]) && [name, all] }.to_h #: Hash[String, Array[String]]
      few = own.transform_values { classes.fetch(_1, []) }.select { |_, all| all.size.between?(1, MOST_TYPES) }
      line = ->(given) { "def #{spelled}: #{Signatures.parameters(parameters, types: given)} #{"#{Signatures::BLOCK} " if yields}-> #{result}" } #: ^(Hash[String, String]) -> String
      given = ordered.filter_map { |name| (shapes = passed.of(id, name)) && [name, shapes] }.to_h #: Hash[String, Array[PassedValues::Shape]]
      left = ordered.to_h { |name| [name, answer(known[name], given[name], few[name], plain)] }
      worst = left.each_value.map(&:first).max_by { ANSWERS.index(_1) || ANSWERS.size } || "think"
      yes = line.(known.merge(left.transform_values(&:last).compact)) if worst == "yes"
      Row.new(count: names.values.sum, method: id, path: definition.path, line: definition.node.location.start_line,
              parameters: ordered, use: use(definition, method, callers), passes: ordered.all? { known.key?(_1) } ? "typed" : "untyped",
              signature: line.(known), asks: own, candidates: few, passed: given, answer: worst, line_if_yes: yes)
    end

    # What is left for a person to say about a parameter, and its type where
    # a yes says it: the type its calls pass, where no test says otherwise, the one class the tests
    # passed, or, where no test reached it, the one class that has what the
    # code calls. A class whose name alone is no type, as Hash, and one that
    # no signature declares, as a test's own, is not a yes.
    # @rbs known: String?
    # @rbs shapes: Array[PassedValues::Shape]?
    # @rbs fitting: Array[String]?
    # @rbs plain: Set[String]
    #: (String?, Array[PassedValues::Shape]?, Array[String]?, Set[String]) -> [String, String?]
    def answer(known, shapes, fitting, plain)
      if known && !known.match?(/\A\(?(?:::)?(?:Basic)?Object\b|\Anil\z/)
        # Calls in the code that no test takes, or the other way round: a
        # person has to look at which of the two the method is for.
        same = shapes.nil? || known.delete("()?:").split(" | ").to_set == (shapes.map(&:type) - ["nil"]).to_set { _1.delete(":") }
        return same ? ["yes", known] : ["choose", nil]
      end
      unless shapes
        return ["think", nil] unless fitting

        one = fitting[0] if fitting.size == 1
        return one && plain.include?(one) ? ["yes", "::#{one}"] : ["choose", nil]
      end
      types = shapes.map(&:type)
      real = types - ["nil"]
      # An empty Array or Hash says nothing beside one that holds something.
      real -= %w[Array Hash].select { |name| real.any? { _1.start_with?("#{name}[") } }
      return ["think", nil] if real.empty? || types.include?(PassedValues::MORE)

      one = real[0] if real.size == 1 && real[0] != STAND_IN
      if one && (type = PassedValues.type(one, plain))
        ["yes", "#{type}#{"?" if types.include?("nil")}"]
      else
        [real.map { _1[/\A[^\[]+/] }.uniq.size <= MOST_TYPES ? "choose" : "think", nil]
      end
    end

    # @rbs definition: Def
    #: (Def) -> Array[Parameters::Call]
    def callers_of(definition)
      id = definition.node.name == :initialize ? "#{definition.owner}.new" : definition.id
      @calls.select { |call| call.reached.any? { _1.delete_prefix("::") == id } }
    end

    # @rbs definition: Def
    # @rbs method: Facts::Method?
    # @rbs callers: Array[Parameters::Call]
    #: (Def, Facts::Method?, Array[Parameters::Call]) -> String
    def use(definition, method, callers)
      return "written" if @written.include?(definition.id)
      return "constructor" if definition.node.name == :initialize
      return "private" if method&.visibility == "private"
      return "unused" if callers.empty?

      callers.all? { [nil, "self"].include?(_1.receiver) } ? "self" : "others"
    end

    # The type every call passes for a parameter, nil where one passes an
    # untyped value, leaves the parameter to its default, or can't be matched.
    # @rbs callers: Array[Parameters::Call]
    # @rbs parameters: Array[Facts::Parameter]
    # @rbs parameter: Facts::Parameter
    #: (Array[Parameters::Call], Array[Facts::Parameter], Facts::Parameter) -> String?
    def passed(callers, parameters, parameter)
      return if callers.empty?

      index = parameters.take_while { %w[req opt].include?(_1.kind) }.index(parameter)
      types = callers.map do |call|
        return if call.spread

        if index then call.arguments[index]&.last
        elsif %w[key keyreq].include?(parameter.kind) then call.keywords[parameter.name.to_s]
        end
      end.uniq
      return if types.size > MOST_TYPES || types.any? { |type| type.nil? || type.match?(/\b(?:untyped|self|instance|class|top|bot|void)\b/) }

      types.compact.sort.join(" | ")
    end

    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs singleton: bool
    # @rbs definition: Def?
    #: (String, Prism::Node, Array[String], bool, Def?) -> void
    def read(path, node, nesting, singleton, definition)
      @nodes.fetch(path) << node
      @paths[node] = path
      @within[node] = definition if definition
      owner = nesting.join("::")
      @owners[node] = owner
      case node
      when Prism::ClassNode, Prism::ModuleNode
        nesting += [node.constant_path.slice.delete_prefix("::")]
        singleton = false
        definition = nil
      when Prism::SingletonClassNode
        singleton = true
      when Prism::DefNode
        definition = Def.new(path: path, owner: owner, singleton: singleton || node.receiver.is_a?(Prism::SelfNode), node: node)
        @defs[definition.id] = definition
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
        @writes[[owner, node.name.to_s]] << node.value
      end
      node.compact_child_nodes.each do |child|
        @parents[child] = node
        read(path, child, nesting, singleton, definition)
      end
    end

    # The methods of the project a call reaches, as the checker says.
    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[String]
    def reached(node, path)
      @reached.fetch([path, node.location.start_line, node.name.to_s], []).filter_map do |id|
        made = id.sub(/\.new\z/, "#initialize")
        if @defs.key?(id) then id
        elsif @defs.key?(made) then made
        end
      end
    end

    # The parameter an untyped value comes from: back through the calls on
    # it, the variables that hold it, and the methods of the project that
    # give it. A private method's parameter comes from its calls. nil where
    # it comes from somewhere else, such as a library.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Source?
    def source_of(node)
      return unless node
      return @found[node] if @found.key?(node)

      # A value that comes from itself has no source on that way.
      @found[node] = nil
      found = nil #: Source?
      origins(node).each { |origin| found ||= origin.is_a?(Source) ? given(origin) : source_of(origin) }
      @found[node] = found
    end

    # @rbs source: Source
    #: (Source) -> Source
    def given(source)
      definition = source.definition
      return source if definition.node.name == :initialize || @methods[definition.id]&.visibility != "private"

      parameters = LineAdvice.parameters(definition.node)
      index = parameters.index { _1.name == source.name }
      return source unless index

      keyword = %w[key keyreq].include?(parameters.fetch(index).kind)
      @sites.fetch(definition.id, []).each do |site|
        arguments = site.arguments&.arguments || [] #: Array[Prism::Node]
        found = source_of(keyword ? LineAdvice.keyword(arguments.last, source.name) : arguments[index])
        return found if found
      end
      source
    end

    # The parameters whose own value a node is, and not something made from
    # it: through a local or an instance variable with one write, the
    # project's own methods with one exit, and the arguments of the calls.
    # A value that may be one of several things says nothing of any.
    # @rbs node: Prism::Node
    # @rbs seen: Set[Prism::Node | Source]
    #: (Prism::Node, ?Set[Prism::Node | Source]) -> Array[Source]
    def held_by(node, seen = Set.new.compare_by_identity)
      return [] if seen.include?(node)

      seen << node
      from = case node
             when Prism::ParenthesesNode, Prism::StatementsNode, Prism::InstanceVariableReadNode then origins(node)
             when Prism::LocalVariableReadNode then local(node, node.name)
             when Prism::CallNode then reads_own?(node) ? call_origins(node) : []
             else []
             end #: Array[Prism::Node | Source]
      return [] unless from.size == 1 && (one = from.first)
      return passed_on(one, seen) if one.is_a?(Source)

      # What a block is given, or a part of a value taken apart, is not the
      # value itself.
      return [] if node.is_a?(Prism::LocalVariableReadNode) && !@parents[one].is_a?(Prism::LocalVariableWriteNode)

      held_by(one, seen)
    end

    # A call on self, or one that reaches a method of the project.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def reads_own?(node)
      return true if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      reached(node, @paths.fetch(node)).any? { !_1.end_with?("#initialize") }
    end

    # A parameter, with each one whose value a call hands to it.
    # @rbs source: Source
    # @rbs seen: Set[Prism::Node | Source]
    #: (Source, Set[Prism::Node | Source]) -> Array[Source]
    def passed_on(source, seen)
      parameters = LineAdvice.parameters(source.definition.node)
      index = parameters.index { _1.name == source.name } or return [source]

      keyword = %w[key keyreq].include?(parameters.fetch(index).kind)
      callers = @sites.fetch(source.definition.id, []).flat_map do |site|
        arguments = site.arguments&.arguments || [] #: Array[Prism::Node]
        given = keyword ? LineAdvice.keyword(arguments.last, source.name) : arguments[index]
        given ? held_by(given, seen) : []
      end
      [source, *callers].uniq
    end

    # What a value is made from, one step back.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node | Source]
    def origins(node)
      case node
      when Prism::ParenthesesNode, Prism::ElseNode, Prism::BeginNode, Prism::WhenNode
        [node.is_a?(Prism::ParenthesesNode) ? node.body : node.statements].compact
      when Prism::StatementsNode then [node.body.last].compact
      when Prism::OrNode, Prism::AndNode then [node.left, node.right]
      when Prism::IfNode then [node.statements, node.subsequent].compact
      when Prism::UnlessNode then [node.statements, node.else_clause].compact
      when Prism::CaseNode then [*node.conditions, node.else_clause].compact
      when Prism::ArrayNode then node.elements
      when Prism::HashNode, Prism::KeywordHashNode then node.elements.filter_map { _1.value if _1.is_a?(Prism::AssocNode) }
      when Prism::SplatNode then [node.expression].compact
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::LocalVariableOrWriteNode then [node.value]
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode then @writes.fetch([@owners.fetch(node), node.name.to_s], [])
      when Prism::LocalVariableReadNode then local(node, node.name)
      when Prism::ItLocalVariableReadNode then local(node, :it)
      when Prism::CallNode then call_origins(node)
      else []
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node | Source]
    def call_origins(node)
      own = reached(node, @paths.fetch(node)).reject { _1.end_with?("#initialize") }.filter_map { @defs[_1] }
      return own.flat_map { ends(_1) } unless own.empty?

      receiver = node.receiver
      return [receiver] if receiver && !receiver.is_a?(Prism::SelfNode)

      # A reader has no def: it gives the variable of its name.
      node.arguments ? [] : @writes.fetch([@owners.fetch(node), "@#{node.name}"], [])
    end

    # @rbs definition: Def
    #: (Def) -> Array[Prism::Node]
    def ends(definition)
      returns = @nodes.fetch(definition.path).select { |node| node.is_a?(Prism::ReturnNode) && @within[node].equal?(definition) }
      [definition.node.body, *returns.flat_map { |node| node.is_a?(Prism::ReturnNode) ? node.arguments&.arguments || [] : [] }].compact
    end

    # A local holds what its block is given, what is written to it, or what
    # its method was called with.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Node | Source]
    def local(node, name)
      child = node
      while (around = @parents[child]) && !around.is_a?(Prism::DefNode)
        if around.is_a?(Prism::BlockNode) && LineAdvice.binds?(around, name)
          call = @parents[around]
          return [] unless call.is_a?(Prism::CallNode)

          return [call.receiver, *(call.arguments&.arguments || [])].compact
        end
        child = around
      end
      definition = @within[node] or return []

      written = @nodes.fetch(definition.path).filter_map do |part|
        next unless @within[part].equal?(definition)

        case part
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode then part.value if part.name == name
        when Prism::LocalVariableTargetNode
          target = part.name == name ? @parents[part] : nil
          target.value if target.is_a?(Prism::MultiWriteNode)
        end
      end #: Array[Prism::Node | Source]
      parameter = LineAdvice.parameters(definition.node).any? { _1.name == name.to_s && _1.kind != "block" }
      parameter &&= !@settled.include?("#{definition.id} #{name}")
      parameter ? [Source.new(definition: definition, name: name.to_s), *written] : written
    end

    # @rbs block: Prism::BlockNode
    # @rbs name: Symbol
    #: (Prism::BlockNode, Symbol) -> bool
    def self.binds?(block, name)
      case (parameters = block.parameters)
      when Prism::NumberedParametersNode then name.match?(/\A_[1-9]\z/)
      when Prism::ItParametersNode then name == :it
      when nil then false
      else
        nodes = [parameters] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.any? { |node| node.is_a?(Prism::RequiredParameterNode) && node.name == name }
      end
    end

    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> Prism::Node?
    def self.keyword(node, name)
      return unless node.is_a?(Prism::KeywordHashNode)

      pair = node.elements.find { |part| part.is_a?(Prism::AssocNode) && part.key.is_a?(Prism::SymbolNode) && part.key.unescaped == name }
      pair.value if pair.is_a?(Prism::AssocNode)
    end

    # A def's parameters, as Method#parameters gives them.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Facts::Parameter]
    def self.parameters(node)
      list = node.parameters or return []
      [*list.requireds, *list.optionals, list.rest, *list.posts, *list.keywords, list.keyword_rest, list.block].filter_map do |part|
        kind, name = case part
                     when Prism::RequiredParameterNode then ["req", part.name]
                     when Prism::MultiTargetNode then ["req", nil]
                     when Prism::OptionalParameterNode then ["opt", part.name]
                     when Prism::RestParameterNode then ["rest", part.name]
                     when Prism::RequiredKeywordParameterNode then ["keyreq", part.name]
                     when Prism::OptionalKeywordParameterNode then ["key", part.name]
                     when Prism::KeywordRestParameterNode then ["keyrest", part.name]
                     when Prism::BlockParameterNode then ["block", part.name]
                     end
        Facts::Parameter.new(kind: kind, name: name&.to_s) if kind
      end
    end
  end
end
