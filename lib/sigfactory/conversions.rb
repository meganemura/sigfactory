# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "outline"

module Sigfactory
  # Finds where the app's code gives an object a conversion that the text
  # does not show to be Ruby's: a `to_i` that may give no Integer, or a
  # `to_s` that may give no String. A cast of Active Model calls the
  # conversion of a value it does not know and keeps what it gives, so a
  # type that rests on the cast goes where such an object may exist. Pure:
  # texts in, places out. It knows Prism and nothing of files, Rails, or
  # Steep.
  #
  # It lists what shows the class and never what is strange, since a list of
  # strange bodies is never whole. The same holds for the calls that make a
  # method: one counts as making every conversion unless its text shows
  # that the name is another, and so does the name of such a call wherever
  # it is handed on (`op = :alias_method`), since the call may then stand
  # anywhere under any name. A name that comes from data, as in
  # `send(params[:op])`, stays with the premise that the type states. A conversion that calls the same one on another object is as
  # good as that one, which is read where it is written.
  module Conversions
    # What Ruby's own conversion gives, as the literals that give it.
    GIVES = {
      "to_i" => [Prism::IntegerNode],
      "to_f" => [Prism::FloatNode],
      "to_d" => [], #: Array[untyped]
      "to_s" => [Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::SourceFileNode]
    }.freeze #: Hash[String, Array[untyped]]

    # The method of Kernel that gives the class, or raises.
    KERNEL = { "to_i" => :Integer, "to_f" => :Float, "to_d" => :BigDecimal, "to_s" => :String }.freeze #: Hash[String, Symbol]

    # The class of Ruby whose own `raise` gives a value: what the fiber
    # yields next.
    FIBER = /\bFiber\b/ #: Regexp

    # The method that a command in backticks calls.
    COMMAND = :` #: Symbol
    # What answers a conversion that its object has no method for. Every
    # object has a to_s, but one that starts from nothing.
    MISSING = "method_missing" #: String
    ALL = [*GIVES.keys, MISSING].freeze #: Array[String]
    # The names that every object answers, unless its class starts from
    # nothing.
    EVERY = %w[to_s ! != == equal? eql? nil? is_a? kind_of? instance_of? respond_to? frozen? present? blank? in?].freeze #: Array[String]

    # The writers under a conversion's name. An object that answers any name
    # with what was stored under it, as an ActiveSupport::OrderedOptions
    # does, gives back what `options.to_i = "none"` stored, with no def.
    WRITERS = GIVES.keys.to_h { ["#{_1}=", _1] }.freeze #: Hash[String, String]

    # The calls that make a method, with how the text says its name: the
    # first argument, the last one, or each.
    MAKERS = {
      define_method: :first, define_singleton_method: :first, alias_method: :first,
      attr: :each, attr_reader: :each, attr_accessor: :each,
      def_delegator: :last, def_instance_delegator: :last, def_delegators: :each, def_instance_delegators: :each
    }.freeze #: Hash[Symbol, Symbol]
    # The ones of Rails. Their names are not looked for as values, since
    # `:attribute` and `:delegate` are words of an app too.
    MACROS = {
      class_attribute: :each, config_accessor: :each, mattr_reader: :each, mattr_accessor: :each, cattr_reader: :each, cattr_accessor: :each,
      thread_mattr_reader: :each, thread_mattr_accessor: :each, thread_cattr_reader: :each, thread_cattr_accessor: :each,
      attr_internal: :each, attr_internal_reader: :each, attr_internal_accessor: :each, redefine_method: :first, redefine_singleton_method: :first,
      attribute: :first, alias_attribute: :first, store_accessor: :rest, define_attribute_method: :each, define_attribute_methods: :each,
      belongs_to: :first, has_one: :first, has_many: :first, has_and_belongs_to_many: :first, composed_of: :first, has_one_attached: :first, has_many_attached: :first, has_rich_text: :first
    }.freeze #: Hash[Symbol, Symbol]
    # The calls that put a part of its own around the names they take.
    AFFIXING = %i[delegate store_accessor].freeze #: Array[Symbol]
    # What runs a text, which may make any.
    EVALS = ClosedWorld::STRING_EVALS #: Array[Symbol]
    # The classes whose `new` or `define` makes a reader for each argument.
    RECORDS = { new: "Struct", define: "Data" }.freeze #: Hash[Symbol, String]
    MAKING = (MAKERS.keys + MACROS.keys.grep(/attr_|class_attribute|config_accessor|redefine/) + EVALS).to_set(&:to_s).freeze #: Set[String]
    # What is neither a name nor code.
    PLAIN = [
      Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::HashNode, Prism::KeywordHashNode, Prism::ArrayNode, Prism::LambdaNode
    ].freeze #: Array[singleton(Prism::Node)]
    # What a text holds that may make a conversion.
    WORD = /to_(?:[ifds]\b|#)|method_(?:missing|#)|\b(?:#{(MAKING.to_a | MACROS.keys.map(&:to_s)).join("|")}|delegate|alias|Struct|Data|#{ClosedWorld::SENDS.join("|")})\b/ #: Regexp
    # A text that is put together or changed, which may give the name of
    # such a call with no word of WORD in it.
    BUILT = /["'`\]]\s*\)*\s*(?:\+|<<|%|&?\.\w)|(?:\+|<<|concat\(?)\s*["'%:]|<<~|<<-/ #: Regexp
    # What Outline.code writes for a part of a string that code computes.
    COMPUTED = "__computed" #: String
    BARE = /\b(?:BasicObject|ProxyObject|undef|undef_method)\b/ #: Regexp

    # A part of a text that code computes, or a text put together.
    MIXED = Regexp.union(BUILT, /#\{/) #: Regexp

    # The calls whose first argument is a name they call or ask for.
    CALLERS = %i[
      send __send__ public_send try try! respond_to? method public_method instance_method public_instance_method method_defined?
      map flat_map collect sum inject reduce then
    ].freeze #: Array[Symbol]

    # The calls that take a string for the text it is.
    TEXTS = %i[gsub gsub! sub sub! tr delete split index rindex partition rpartition include? start_with? end_with? join == != << + safe_concat].freeze #: Array[Symbol]
    # The assertions of a test whose second argument is a name they call.
    ASSERTIONS = %i[assert_predicate assert_not_predicate refute_predicate assert_operator assert_not_operator refute_operator].freeze #: Array[Symbol]

    # The calls that give an object a conversion under its own name, by
    # another object's of that name, or give none.
    PASSES = %i[delegate def_delegators def_instance_delegators private public protected undef_method remove_method].freeze #: Array[Symbol]
    # The ones that give it under a last argument of its own.
    RENAMES = %i[def_delegator def_instance_delegator].freeze #: Array[Symbol]

    # Each conversion that some text may make strange, with the first place.
    # Given other names, it says which of them a text may define in a way
    # that a reader of defs does not see: under a name that code computes or
    # a macro takes. The caller reads the defs themselves, and says of a
    # `define_method` with a block whether the block is one it has read.
    # @rbs texts: Hash[String, String]
    # @rbs among: Array[String]
    # @rbs &read: (Prism::CallNode, String) -> bool
    #: (Hash[String, String], ?Array[String]) ?{ (Prism::CallNode, String) -> bool } -> Hash[String, String]
    def self.strange(texts, among = ALL, &read)
      # The searches read each text with its hidden names beside it.
      shown = texts.transform_values { shown(_1) }
      words = among.equal?(ALL) ? WORD : Regexp.union(WORD, *among)
      asked = texts.select { |path, _| shown.fetch(path).match?(words) || shown.fetch(path).match?(BUILT) }.sort.to_h
      return {} if asked.empty?

      # Few conversions end with a call of Kernel, so a text is read for
      # one of its names only when one does.
      answered = {} #: Hash[Symbol, bool]
      replaced = lambda do |name|
        answered.fetch(name) { answered[name] = texts.any? { |path, text| shown.fetch(path).match?(mention(name)) && replaced?(text, name) } }
      end #: ^(Symbol) -> bool
      bare = shown.each_value.any? { _1.match?(BARE) }
      every = among - [MISSING]
      missing = bare ? every : every - EVERY
      found = {} #: Hash[String, String]
      asked.each do |path, text|
        quiet = Set.new.compare_by_identity #: Set[Prism::Node]
        built = built(text)
        nodes = [[Prism.parse(text).value, nil]] #: Array[[Prism::Node, Integer?]]
        nodes.each do |node, within|
          line = within || node.location.start_line
          names = named(node, quiet, among.equal?(ALL) ? replaced : nil, among)
          names = among if node.is_a?(Prism::CallNode) && takes?(node, built, among)
          names = names.reject { |name| read.call(node, name) } if read && node.is_a?(Prism::CallNode)
          names += among & stored(node)
          names.flat_map { _1 == MISSING ? missing : [_1] }.each { |name| found[name] ||= "#{path}:#{line}" }
          nodes.concat(node.compact_child_nodes.map { [_1, within] })
          code = node.is_a?(Prism::CallNode) ? run(node) : nil
          nodes << [Prism.parse(code).value, line] if code
        end
      end
      found
    end

    # The method that a call calls and what it hands to it, through a `send`
    # whose text says the name. nil where the text builds the name from
    # literals in a way that is not read here, so it may be any.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> [Symbol?, Array[Prism::Node]]
    def self.reached(node)
      name = node.name
      given = node.arguments&.arguments || []
      while (ClosedWorld::SENDS + ClosedWorld::TRIES).include?(name) && (first = given.first)
        given = given.drop(1)
        said = Outline.spelled(first)
        return [maker?(first) ? nil : name, given] if said.nil?

        name = said.to_sym
      end
      [name, given]
    end
    private_class_method :reached

    # What may give a local another value.
    OTHERS = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
      Prism::ParametersNode, Prism::BlockParametersNode
    ].freeze #: Array[singleton(Prism::Node)]

    # The calls whose first argument is the name they call at once, which
    # `reached` follows, or which they only ask for.
    ASKERS = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS + %i[respond_to? method_defined?] + PASSES).freeze #: Array[Symbol]

    # Whether an expression may be the name of a call that makes a method:
    # a literal, or a text put together with a literal of three letters or more. A
    # shorter one, as the "s" of a plural, says too little.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.maker?(node)
      said = Outline.spelled(node)
      return MAKING.include?(said) if said

      like = pattern(node)
      like.match?(/[a-z]{3}/i) && MAKING.any? { /\A#{like}\z/m.match?(_1) }
    end
    private_class_method :maker?

    # The variables and constants of a text that hold a literal text which
    # some call changed, as `"ALIAS_METHOD".downcase` or `op << "method"`
    # does. The names of a text are enough: which scope one is of does not
    # matter.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.built(text)
      names = Set.new #: Set[String]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ConstantWriteNode,
             Prism::LocalVariableOrWriteNode, Prism::InstanceVariableOrWriteNode, Prism::ClassVariableWriteNode, Prism::GlobalVariableWriteNode
          names << node.name.to_s if changed?(node.value)
        when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode then names << node.name.to_s if lettered?(node.value)
        when Prism::CallNode
          held = variable(node.receiver)
          names << held if held && (node.arguments&.arguments || []).any? { lettered?(_1) } && CHANGES.include?(node.name)
        end
      end
      names
    end
    private_class_method :built

    # The calls that change a text in place.
    CHANGES = %i[<< concat prepend insert replace []= sub! gsub! tr! delete! squeeze! chomp! delete_prefix! delete_suffix!].freeze #: Array[Symbol]

    # Whether a call sends a name that such a variable holds, or that is
    # changed on the spot, with what may name a conversion.
    # @rbs node: Prism::CallNode
    # @rbs built: Set[String]
    # @rbs among: Array[String]
    #: (Prism::CallNode, Set[String], ?Array[String]) -> bool
    def self.takes?(node, built, among = ALL)
      return false unless (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).include?(node.name)

      first, *given = node.arguments&.arguments || []
      return false if first.nil? || !(built.include?(variable(first).to_s) || changed?(first))

      ClosedWorld::METHOD_OBJECTS.include?(node.name) || given.any? { !PLAIN.include?(_1.class) && may_be(_1, among).any? }
    end
    private_class_method :takes?

    # The name of the variable or the constant that an expression reads.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.variable(node)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode then node.name.to_s
      end
    end
    private_class_method :variable

    # The last part of the constant that an expression reads.
    #: (Prism::Node?) -> String?
    def self.constant(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? node.name.to_s : nil

    # Whether an expression is a literal text with a call on it that
    # `pattern` does not read.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.changed?(node)
      return false unless node.is_a?(Prism::CallNode) && (receiver = node.receiver)

      lettered?(receiver) || changed?(receiver)
    end
    private_class_method :changed?

    # Whether an expression is a text with a letter that a literal gives.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.lettered?(node) = !Outline.spelled(node).nil? || pattern(node).match?(/[a-z]/i)
    private_class_method :lettered?

    # The texts that an expression may give, as a pattern: what its literals
    # say, and anything where code decides.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def self.pattern(node)
      said = Outline.spelled(node)
      # A string may hold bytes that are no text, as "caf\xFF" does.
      return Regexp.escape(said.scrub) if said

      case node
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then node.parts.map { pattern(_1) }.join
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? body.body.map { pattern(_1) }.join : ".*"
      when Prism::CallNode
        receiver = node.receiver
        given = node.arguments&.arguments || []
        return ".*" unless receiver

        case node.name
        when :+, :<<, :concat then [receiver, *given].map { pattern(_1) }.join
        when :to_sym, :intern, :to_s, :freeze, :dup, :+@, :-@ then pattern(receiver)
        when :join then receiver.is_a?(Prism::ArrayNode) ? receiver.elements.map { pattern(_1) }.join(given.empty? ? "" : pattern(given.fetch(0))) : ".*"
        else ".*"
        end
      else ".*"
      end
    end

    # The code that a call runs, where a literal gives it.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def self.run(node)
      name, given = reached(node)
      first = given.first
      name && first && EVALS.include?(name) ? Outline.code(first) : nil
    end
    private_class_method :run

    # The conversions, or the other names asked for, that a call may make
    # under a name that its text does not show to be another.
    # @rbs node: Prism::CallNode
    # @rbs quiet: Set[Prism::Node]
    # @rbs among: Array[String]
    #: (Prism::CallNode, Set[Prism::Node], ?Array[String]) -> Array[String]
    def self.made(node, quiet, among = ALL)
      name, given = reached(node)
      return quiet.include?(node) ? [] : among if name.nil? || (name.to_s == COMPUTED && node.receiver.nil?)
      # A maker handed on as a value, such as method(:define_method).
      return MAKING.include?(Outline.spelled(given.first).to_s) ? among : [] if ClosedWorld::METHOD_OBJECTS.include?(name)

      if EVALS.include?(name)
        first = given.first or return []
        code = Outline.code(first)
        return code.nil? || !Prism.parse(code).success? ? among : []
      end

      receiver = node.receiver
      last = receiver.name.to_s if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
      said = RECORDS[name] == last && last ? given.reject { _1.is_a?(Prism::KeywordHashNode) } : naming(name, given)
      said.flat_map { quiet.include?(_1) ? [] : may_be(_1, among) }.concat(affixed(name, given, among)).uniq
    end
    private_class_method :made

    # The conversions that `delegate :i, to: :code, prefix: :to` may make: a
    # name with a part in front of it or behind it.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::Node]
    # @rbs among: Array[String]
    #: (Symbol, Array[Prism::Node], Array[String]) -> Array[String]
    def self.affixed(name, given, among)
      return [] unless AFFIXING.include?(name)

      parts = {} #: Hash[String, Prism::Node]
      whole = true
      given.each do |hash|
        next unless hash.is_a?(Prism::KeywordHashNode)

        hash.elements.each do |pair|
          key = pair.is_a?(Prism::AssocNode) ? Outline.spelled(pair.key) : nil
          key && pair.is_a?(Prism::AssocNode) ? parts[key] = pair.value : whole = false
        end
      end
      return [] if whole && !parts.key?("prefix") && !parts.key?("suffix")

      own = name == :delegate ? parts["to"] : given.first #: Prism::Node?
      front, back = parts.values_at("prefix", "suffix").map do |value|
        case value
        when nil then whole ? nil : ".*"
        when Prism::FalseNode, Prism::NilNode then nil
        when Prism::TrueNode then own ? pattern(own) : ".*"
        else pattern(value)
        end
      end
      front = front&.then { "(?:#{_1}_)#{"?" unless whole}" }
      back = back&.then { "(?:_#{_1})#{"?" unless whole}" }
      given.grep_v(Prism::KeywordHashNode).flat_map { |node| among.select { /\A#{front}#{pattern(node)}#{back}\z/m.match?(_1) } }
    end
    private_class_method :affixed

    # The arguments that name what a maker makes.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Array[Prism::Node]
    def self.naming(name, given)
      given = given.grep_v(Prism::KeywordHashNode) if MACROS.key?(name)
      case MAKERS[name] || MACROS[name]
      when :first then given.first(1)
      when :last then given.any?(Prism::SplatNode) ? given : given.last(1)
      when :rest then given.first.is_a?(Prism::SplatNode) ? given : given.drop(1)
      when :each then given
      else []
      end
    end
    private_class_method :naming

    # The conversions that a text put together with a literal may name,
    # whatever takes it: a macro of a gem makes a method under the name it is
    # handed. A single letter, as in `"#{name}_s"`, says too little.
    # @rbs node: Prism::Node
    # @rbs quiet: Set[Prism::Node]
    # @rbs among: Array[String]
    #: (Prism::Node, Set[Prism::Node], ?Array[String]) -> Array[String]
    def self.composed(node, quiet, among = ALL)
      return [] if quiet.include?(node) || !Outline.spelled(node).nil?

      like = pattern(node)
      like.match?(/[a-z]{2}/i) ? among.select { /\A#{like}\z/m.match?(_1) } : []
    end
    private_class_method :composed

    # What an expression that gives one text is made of. A write in it is
    # none of them, since it hands the name on.
    PARTS = [
      Prism::CallNode, Prism::ArgumentsNode, Prism::ParenthesesNode, Prism::StatementsNode, Prism::ArrayNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::EmbeddedStatementsNode
    ].freeze #: Array[singleton(Prism::Node)]

    # An expression and the parts that put its text together.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.within(node)
      nodes = [node]
      nodes.each { nodes.concat(_1.compact_child_nodes) if PARTS.include?(_1.class) && !(_1.is_a?(Prism::CallNode) && pattern(_1) == ".*") }
    end
    private_class_method :within

    # The conversions that an expression may name. A plain literal is for
    # `named` to read.
    # @rbs node: Prism::Node
    # @rbs among: Array[String]
    #: (Prism::Node, ?Array[String]) -> Array[String]
    def self.may_be(node, among = ALL)
      said = Outline.spelled(node)
      return computed(said, among) if said

      like = /\A#{pattern(node)}\z/m
      among.select { like.match?(_1) }
    end
    private_class_method :may_be

    # The conversions that a name in a text of code may be, where the text
    # computes a part of it.
    # @rbs name: String
    # @rbs among: Array[String]
    #: (String, ?Array[String]) -> Array[String]
    def self.computed(name, among = ALL)
      return [] unless name.include?(COMPUTED)

      like = /\A#{Regexp.escape(name).gsub(COMPUTED, ".*")}\z/m
      among.select { like.match?(_1) }
    end
    private_class_method :computed

    # The reads of the parameter of a block that runs over a list of
    # literals, as in `%i[a b].each { |name| define_method(name) }`. The
    # list says each name.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.listed(node)
      list = node.receiver
      block = node.block
      return [] unless node.name == :each && list.is_a?(Prism::ArrayNode) && list.elements.all? { Outline.spelled(_1) } && block.is_a?(Prism::BlockNode)

      parameters = block.parameters
      return [] unless parameters.is_a?(Prism::BlockParametersNode) && parameters.slice.match?(/\A\|\s*\w+\s*\|\z/)

      name = parameters.slice.delete("| \n")
      nodes = [block.body].compact #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      reads = nodes.select { _1.is_a?(Prism::LocalVariableReadNode) && _1.name.to_s == name }
      # A write of the local, or a parameter of its name, gives another.
      nodes.any? { OTHERS.include?(_1.class) && _1.slice.match?(/\b#{name}\b/) } ? [] : reads
    end
    private_class_method :listed

    # A text, with each name that it hides after it, for a search.
    # @rbs text: String
    #: (String) -> String
    def self.shown(text)
      return text unless Outline.hides_name?(text)

      names = [] #: Array[String]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        name = Outline.spelled(node) || Outline.code(node)
        names << name.scrub if name
        nodes.concat(node.compact_child_nodes)
      end
      [text.scrub, *names].join("\n")
    end
    private_class_method :shown

    # What a text holds that may give a method of Kernel another body.
    # @rbs name: Symbol
    #: (Symbol) -> Regexp
    def self.mention(name) = Regexp.union(name == COMMAND ? /`/ : /\b#{name}\b/, MIXED, FIBER)
    private_class_method :mention

    # Whether a text mentions a method of Kernel as anything but a call of
    # it, a constant, or the old name of an `alias`. Those leave the method
    # alone, and a list of what may replace it is never whole: a def, an
    # `alias`, an `undef`, a `define_method`, a delegator, or a hash of
    # names that a loop defines. A string counts where it is the name, or code that names
    # it so. A name that is put together counts by the rule for the
    # conversions.
    # @rbs text: String
    # @rbs name: Symbol
    #: (String, Symbol) -> bool
    def self.replaced?(text, name)
      quiet = Set.new.compare_by_identity #: Set[Prism::Node]
      return true if name == :raise && text.scrub.match?(FIBER)

      among = [name.to_s]
      built = built(text)
      edge = name == COMMAND ? "" : "\\b"
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::DefNode then node.name == name || computed(node.name.to_s, among).any?
        when Prism::AliasMethodNode
          quiet << node.old_name
          may_be(node.new_name, among).any?
        when Prism::CallNode
          # A name spelled out counts even where a call only asks for it.
          asked(node).flat_map { within(_1) }.each { quiet << _1 if Outline.spelled(_1).nil? }
          code = run(node)
          nodes << Prism.parse(code).value if code
          takes?(node, built, among) || made(node, quiet, among).any? || composed(node, quiet, among).any?
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then (Outline.spelled(node) == name.to_s && !quiet.include?(node)) || composed(node, quiet, among).any?
        else
          code = Outline.code(node)
          !code.nil? && (code == name.to_s || code.match?(/(?:\b(?:def|alias|undef)\b.*#{edge}|(?<!:):|["'])#{name}#{edge}/)) || composed(node, quiet, among).any?
        end
      end
    end
    private_class_method :replaced?

    # The conversions, and method_missing, that a node may make strange. A
    # parent is asked before its children, and says which of them only call
    # one.
    # @rbs node: Prism::Node
    # @rbs quiet: Set[Prism::Node]
    # @rbs replaced: (^(Symbol) -> bool)?
    # @rbs among: Array[String]
    #: (Prism::Node, Set[Prism::Node], (^(Symbol) -> bool)?, Array[String]) -> Array[String]
    def self.named(node, quiet, replaced, among)
      case node
      when Prism::DefNode
        # A part of a body that code computes makes no method of its own.
        inside = [node.body].compact #: Array[Prism::Node]
        inside.each { inside.concat(_1.compact_child_nodes) }
        inside.each { quiet << _1 if _1.is_a?(Prism::CallNode) && _1.name.to_s == COMPUTED }
        strange = computed(node.name.to_s, among)
        replaced ? written(node, replaced) + strange : strange
      when Prism::BlockArgumentNode
        expression = node.expression
        quiet << expression if expression
        expression && maker?(expression) ? among : []
      when Prism::CallNode
        given = node.arguments&.arguments || []
        asked = asked(node)
        # What `reached` reads as the name of the call is not handed on.
        handed = maker?(node) || (ASKERS.include?(node.name) ? given - asked : given).any? { maker?(_1) }
        asked.flat_map { within(_1) }.each { quiet << _1 }
        listed(node).each { quiet << _1 }
        handed ? among : made(node, quiet, among) | composed(node, quiet, among)
      when Prism::UndefNode
        node.names.each { quiet << _1 }
        []
      when Prism::AliasMethodNode
        quiet << node.old_name
        maker?(node.old_name) ? among : may_be(node.new_name, among)
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        # What a string has beside its computed parts is no name by itself.
        node.parts.each { quiet << _1 if _1.is_a?(Prism::StringNode) } if node.is_a?(Prism::InterpolatedSymbolNode) || node.is_a?(Prism::InterpolatedStringNode)
        name = Outline.spelled(node)
        return among if maker?(node) && !quiet.include?(node)

        name && among.include?(name) && !quiet.include?(node) ? [name] : composed(node, quiet, among)
      else []
      end
    end
    private_class_method :named

    # The conversions that a node stores a value under by a writer: a call of
    # it (`options.to_i = value`, alone, with `||=`, or among others), or its
    # name, which a call may send.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.stored(node)
      name = case node
      when Prism::CallNode, Prism::CallTargetNode then node.name.to_s
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.write_name.to_s
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        like = pattern(node)
        return like.match?(/[a-z]{2}.*=\z/i) ? WRITERS.select { |writer, _| /\A#{like}\z/m.match?(writer) }.values : []
      end
      [WRITERS[name.to_s]].compact
    end
    private_class_method :stored

    # The arguments of a call that name a method and make none.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.asked(node)
      given = node.arguments&.arguments || []
      ASKERS.include?(node.name) ? called(node) + given.first(1) : called(node)
    end
    private_class_method :asked

    # The arguments of a call that name a conversion and make none.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.called(node)
      given = node.arguments&.arguments || []
      return given if PASSES.include?(node.name)
      return given.first(1) if CALLERS.include?(node.name)
      return given.map { frozen(_1) }.grep(Prism::StringNode) if TEXTS.include?(node.name)
      return given[1, 1] || [] if ASSERTIONS.include?(node.name)
      return given.drop(1) if node.name == :alias_method
      return [] unless RENAMES.include?(node.name)

      last = given.last
      reached = given[1]
      given.size < 3 || (last.is_a?(Prism::SymbolNode) && reached.is_a?(Prism::SymbolNode) && last.unescaped == reached.unescaped) ? given : given.first(2)
    end
    private_class_method :called

    # What `"text".freeze` is said on, in parentheses or not.
    #: (Prism::Node) -> Prism::Node
    def self.frozen(node)
      body = node.is_a?(Prism::ParenthesesNode) ? node.body : nil
      return frozen(body.body.fetch(0)) if body.is_a?(Prism::StatementsNode) && body.body.one?

      node.is_a?(Prism::CallNode) && node.name == :freeze && node.receiver ? node.receiver : node
    end
    private_class_method :frozen

    # A def of a conversion with an end that does not show its class, and
    # one of method_missing with an end that is not super.
    # @rbs node: Prism::DefNode
    # @rbs replaced: ^(Symbol) -> bool
    #: (Prism::DefNode, ^(Symbol) -> bool) -> Array[String]
    def self.written(node, replaced)
      name = node.name.to_s
      return [] unless GIVES.key?(name) || name == MISSING

      given = ends(node.body) + returned(node.body)
      return given.any? && given.all? { above?(_1) && !left?(_1) } ? [] : [name] if name == MISSING

      given.all? { shown?(_1, name, replaced) } ? [] : [name]
    end
    private_class_method :written

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.above?(node) = node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
    private_class_method :above?

    # Whether an expression at the end of a conversion shows that it gives
    # the class of Ruby's own, or nil, which every reader that rests on a
    # cast may be, or nothing at all.
    # @rbs node: Prism::Node
    # @rbs name: String
    # @rbs replaced: ^(Symbol) -> bool
    #: (Prism::Node, String, ^(Symbol) -> bool) -> bool
    def self.shown?(node, name, replaced)
      return false if left?(node)
      return !replaced.call(COMMAND) if node.is_a?(Prism::XStringNode) || node.is_a?(Prism::InterpolatedXStringNode)
      return true if node.is_a?(Prism::NilNode) || above?(node) || GIVES.fetch(name).include?(node.class)
      return false unless node.is_a?(Prism::CallNode)

      node.receiver ? node.name.to_s == name : (node.name == KERNEL.fetch(name) || node.name == :raise) && !replaced.call(node.name)
    end
    private_class_method :shown?

    # Whether the block written on a call may end the call with a value of
    # its own, as in `super { break "none" }`. A call that hands a value to
    # its block may give back what `next` gives there. What a `return` in
    # the block gives is an end of the def (returned).
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.left?(node)
      return false unless node.is_a?(Prism::CallNode) || above?(node)

      block = node.compact_child_nodes.find { _1.is_a?(Prism::BlockNode) }
      nodes = [block].compact #: Array[Prism::Node]
      nodes.each { |inside| nodes.concat(inside.compact_child_nodes) }
      nodes.any? { |inside| inside.is_a?(Prism::BreakNode) || inside.is_a?(Prism::NextNode) || (inside.is_a?(Prism::CallNode) && inside.name == :throw) }
    end
    private_class_method :left?

    # The expressions that a body may end with. One that is not taken apart
    # here is an end itself.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.ends(node)
      case node
      when nil then []
      when Prism::StatementsNode then ends(node.body.last)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::ElseNode, Prism::WhenNode, Prism::InNode then ends(node.statements)
      when Prism::IfNode then ends(node.statements) + ends(node.subsequent)
      when Prism::UnlessNode then ends(node.statements) + ends(node.else_clause)
      when Prism::CaseNode, Prism::CaseMatchNode then node.conditions.flat_map { ends(_1) } + ends(node.else_clause)
      when Prism::BeginNode then ends(node.statements) + ends(node.rescue_clause) + ends(node.else_clause)
      when Prism::RescueNode then ends(node.statements) + ends(node.subsequent)
      when Prism::RescueModifierNode then ends(node.expression) + ends(node.rescue_expression)
      when Prism::OrNode, Prism::AndNode then ends(node.left) + ends(node.right)
      else [node]
      end
    end
    private_class_method :ends

    # What each `return` of the def itself gives.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.returned(node)
      return [] if node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)

      own = [] #: Array[Prism::Node]
      if node.is_a?(Prism::ReturnNode) && (given = node.arguments)
        # `return 1, 2` gives an Array, so its arguments are one end.
        own = given.arguments.one? ? given.arguments.flat_map { ends(_1) } : [given]
      end
      own + node.compact_child_nodes.flat_map { returned(_1) }
    end
    private_class_method :returned
  end
end
