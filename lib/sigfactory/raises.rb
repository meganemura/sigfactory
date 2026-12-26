# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "rails/conversions"

require_relative "literal"
require_relative "outline"
require_relative "redefined"
require_relative "trees"


module Sigfactory
  # Where a call of raise or fail is surely Ruby's own Kernel's, which never
  # returns, so an exit that ends with it gives no value. Two questions, each
  # answered from what the text shows and nothing else:
  #
  # - whose call it is (calls): one on self in a def that stands in the body
  #   of a class or a module. The caller asks every object that runs the def
  #   (Signatures::Writer#raising_owners), since Thread and Fiber have a
  #   raise that returns.
  # - whether the app gives the name to anything (free): no text defines it,
  #   and none spells it for a call to write a method from, as
  #   `config_accessor :raise` does.
  #
  # Pure: texts in, places and names out. It knows Prism and nothing of
  # Steep, Rails, or files.
  module Raises
    NAMES = %w[raise fail].freeze #: Array[String]

    # The methods of a library whose every run ends in Kernel's raise. A
    # shipped contract holds the body of each and types it bot, and where the
    # contract does not stand the call is untyped and nothing here counts.
    LIBRARY = %w[ActionCable::Connection::Authorization#reject_unauthorized_connection].freeze #: Array[String]

    # What every object inherits from, so its methods run on any object.
    ROOTS = %w[Object Kernel BasicObject].freeze #: Array[String]

    # One such call: the place of its name, as the checker counts columns,
    # and the class or module around the def. own is true in a def of the
    # class or module itself, whose self is that class or module.
    Call = Data.define(
      :line, #: Integer
      :column, #: Integer
      :name, #: String
      :owner, #: String
      :own #: bool
    )

    # The names of them that no text of the app gives to a method.
    # @rbs texts: Hash[String, String]
    # @rbs names: Array[String]
    #: (Hash[String, String], ?Array[String]) -> Array[String]
    def self.free(texts, names = NAMES)
      definitions = Redefined.definitions(texts)
      trees = texts.each_value.flat_map { trees(_1) }
      inert = trees.any? { other_rails?(_1) } ? [] : SETTINGS.select { |reader, writer| inert?(trees, definitions, reader.to_s, writer.to_s) } #: Array[[Symbol, Symbol]]
      names.reject { |name| definitions.any? { ClosedWorld.gives?(_1, name) } || trees.any? { spelled?(_1, name, inert) } }
    end

    # The tree of a text, and one for each string in it that may be code,
    # however deep: `class_eval "config_accessor :raise"` writes a method
    # from a name that stands in a string alone. What runs a string, or
    # hands it on, is not asked. Every text is parsed: a search for the
    # word would miss a name that an escape or an interpolation writes.
    # @rbs text: String
    #: (String) -> Array[Prism::ProgramNode]
    def self.trees(text)
      found = [Trees.of(text).value]
      found.each do |tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          code = Outline.code(node) unless apostrophe?(node)
          found << Trees.parse(code).value if code&.match?(/\W/)
        end
      end
    end
    private_class_method :trees

    # Whether a parse took the apostrophe of a word, as in `The document's
    # name must include a letter`, for the start of a string: nothing ends
    # it, and what a contraction or a possessive ends with stands after it.
    #: (Prism::Node) -> bool
    def self.apostrophe?(node)
      node.is_a?(Prism::StringNode) && node.opening == "'" && node.closing.to_s.empty? && node.content.match?(/\A(?:s|t|d|m|re|ll|ve)\b/)
    end
    private_class_method :apostrophe?

    # Whether a string is a sentence and no code, not even a part of some:
    # two words stand side by side where Ruby takes one, as in `sorts 2
    # orders and does include them`. A part of a text can be taken out of it
    # and run, such as a line, what stands in a tag of a template, or a call
    # after a few words (lends?), so none of these may stand in it.
    #: (String) -> bool
    def self.sentence?(text)
      return false if text.match?(/[\n%]/)

      parsed = Trees.of(text)
      parsed.errors.any? { _1.type == :expect_eol_after_statement && _1.message.start_with?("unexpected local variable or method") } && !lends?(parsed.value)
    end
    private_class_method :sentence?

    # Whether code in a sentence gives a module to something: a lender called
    # on a receiver or with a constant, or its name for a send to take.
    #: (Prism::Node) -> bool
    def self.lends?(tree)
      nodes = [tree] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        next hands_out?(node, LENDERS) unless node.is_a?(Prism::CallNode) && LENDERS.include?(node.name)

        !node.receiver.nil? || (node.arguments&.arguments || []).any? { constant?(_1) }
      end
    end
    private_class_method :lends?

    # The settings of Rails that take :raise as a word of their own, by the
    # reader of `config` and the writer. Rails compares the value and writes
    # no method from it.
    SETTINGS = [
      %i[active_support deprecation=], %i[active_support disallowed_deprecation=],
      %i[action_controller action_on_unpermitted_parameters=], %i[active_record action_on_strict_loading_violation=]
    ].freeze #: Array[[Symbol, Symbol]]

    # Whether a text spells the name as a symbol, a string, or a key,
    # whatever takes it: a list of the calls that write a method from a name
    # is never whole, and a writer can be one of them. The exception is a
    # setting of Rails (settings). A word of a list counts too, even where the
    # list goes into sentences: a sentence can be split into words again.
    # @rbs tree: Prism::ProgramNode
    # @rbs name: String
    # @rbs inert: Array[[Symbol, Symbol]] -- the settings that are Rails's own in the app
    #: (Prism::ProgramNode, String, Array[[Symbol, Symbol]]) -> bool
    def self.spelled?(tree, name, inert)
      set = [] #: Array[Integer]
      settings(tree, false, false, inert, set) unless inert.empty?
      nodes = [tree] #: Array[Prism::Node]
      nodes.each { |node| nodes.concat(node.compact_child_nodes) }
      nodes.any? { names?(_1, name) && !set.include?(_1.location.start_offset) }
    end
    private_class_method :spelled?

    # Whether a literal, texts put together (`"ra" + "ise"`), or a def gives
    # the name. Where code computes a part of it, what the text says of the
    # rest has to fit the name and to hold a letter: `"#{word}_#{i}"` fits
    # every name with an underscore, and says as little as a variable does.
    # Texts put together have to say two letters in a row, as Conversions
    # asks: `name + "s"` is a plural.
    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.names?(node, name) = names_one?(node, [name])
    private_class_method :names?

    # The calls that run a string, as a text spells them.
    EVAL_NAMES = ClosedWorld::STRING_EVALS.map(&:to_s).freeze #: Array[String]

    # The same for any of several names.
    #: (Prism::Node, Array[String]) -> bool
    def self.names_one?(node, names)
      said = said(node)
      said.is_a?(Regexp) ? names.any? { said.match?(_1) } : !said.nil? && names.include?(said)
    end
    private_class_method :names_one?

    # What a node says of a name: the name that it spells, a pattern where
    # code computes a part of it, or nil where it says nothing. The callers
    # ask every node of an app about name after name, and most of the nodes
    # that say something spell a word, which needs no pattern.
    #: (Prism::Node) -> (String | Regexp | nil)
    def self.said(node)
      added = false
      case node
      when Prism::DefNode then said = node.name.to_s.scrub
      when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::GlobalVariableOperatorWriteNode
        said = ".*#{Conversions.pattern(node.value)}"
        added = true
      else
        word = Outline.spelled(node)&.scrub
        return word if word && !word.include?(Conversions::COMPUTED)

        said = Conversions.pattern(node)
      end
      return if said == ".*"

      like = said.gsub(Conversions::COMPUTED, ".*")
      /\A#{like}\z/m if like.match?(added || node.is_a?(Prism::CallNode) ? /[a-z]{2}/i : /[a-z]/i)
    end
    private_class_method :said

    # Whether a setting is Rails's own in the app, and its value stays
    # there: no text defines a name on the way to it or reads the setting
    # back. The caller asks whether one defines a constant named Rails.
    # @rbs trees: Array[Prism::ProgramNode]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs reader: String
    # @rbs writer: String
    #: (Array[Prism::ProgramNode], Array[Redefined::Definition], String, String) -> bool
    def self.inert?(trees, definitions, reader, writer)
      setting = writer.delete_suffix("=")
      return false if definitions.any? { |each| ["application", "config", "configure", reader, writer, setting].any? { ClosedWorld.gives?(each, _1) } }

      trees.none? do |tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::CallNode then node.name.to_s == setting
          when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then node.read_name.to_s == setting
          else names?(node, setting)
          end
        end
      end
    end
    private_class_method :inert?

    # A string that reads as code that gives the name Rails to something.
    WRITES_RAILS = /\b(?:class|module)\s+(?:[\w:]*::)?Rails\b|\bRails\b\s*(?:\|\||&&)?=(?![=~>])/ #: Regexp

    # Whether a text gives the name Rails to anything but the module at the
    # top, which `module Rails` there opens again, or may give any name to
    # a value (const_set).
    # @rbs tree: Prism::ProgramNode
    #: (Prism::ProgramNode) -> bool
    def self.other_rails?(tree)
      top = tree.statements.body
      return true if Redefined.assigned_constants([tree]).include?(:Rails)

      nodes = [tree] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        next true if sets_constants?(node) || Outline.code(node).to_s.match?(WRITES_RAILS)

        (node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)) && node.name == :Rails && !(top.include?(node) && node.constant_path.is_a?(Prism::ConstantReadNode))
      end
    end
    private_class_method :other_rails?

    # Whether a node names const_set, which gives a constant a name that the
    # text need not show.
    #: (Prism::Node) -> bool
    def self.sets_constants?(node) = (node.is_a?(Prism::CallNode) && node.name == :const_set) || names?(node, "const_set")
    private_class_method :sets_constants?

    # Whether a text runs such code anywhere.
    #: (Prism::Node) -> bool
    def self.runs?(tree)
      nodes = [tree] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        runs_unread?(node)
      end
    end
    private_class_method :runs?

    # Whether a node may run code that no literal gives, as `eval(code)`
    # does, or hands on one of the calls that do.
    #: (Prism::Node) -> bool
    def self.runs_unread?(node)
      return names_one?(node, EVAL_NAMES) unless node.is_a?(Prism::CallNode) && ClosedWorld::STRING_EVALS.include?(node.name)

      code = node.arguments&.arguments&.first
      !code.nil? && Outline.spelled(code).nil?
    end
    private_class_method :runs_unread?
    # The places of the values given to a setting of Rails, as
    # `config.active_support.disallowed_deprecation = :raise` in the block
    # of `Rails.application.configure` or in the body of a class that
    # inherits from Rails::Application, where nothing takes the value the
    # write itself gives.
    # @rbs node: Prism::Node?
    # @rbs used: bool -- whether something takes the node's value
    # @rbs configured: bool -- whether `config` is the application's here
    # @rbs inert: Array[[Symbol, Symbol]]
    # @rbs found: Array[Integer]
    #: (Prism::Node?, bool, bool, Array[[Symbol, Symbol]], Array[Integer]) -> void
    def self.settings(node, used, configured, inert, found)
      case node
      when Prism::ProgramNode then settings(node.statements, false, false, inert, found)
      when Prism::StatementsNode
        last = node.body.last
        node.body.each { settings(_1, used && _1.equal?(last), configured, inert, found) }
      when Prism::ModuleNode then settings(node.body, used, false, inert, found)
      when Prism::ClassNode then settings(node.body, used, %w[Rails::Application ::Rails::Application].include?(node.superclass&.slice), inert, found)
      when Prism::IfNode
        settings(node.statements, used, configured, inert, found)
        settings(node.subsequent, used, configured, inert, found)
      when Prism::ElseNode then settings(node.statements, used, configured, inert, found)
      when Prism::CallNode
        block = node.block
        reader = node.receiver
        if block.is_a?(Prism::BlockNode) && node.name == :configure && reader&.slice == "Rails.application" && block.parameters.nil?
          settings(block.body, used, true, inert, found)
        elsif configured && !used && reader.is_a?(Prism::CallNode) && reader.receiver&.slice == "config" && inert.include?([reader.name, node.name]) && (value = node.arguments&.arguments&.first).is_a?(Prism::SymbolNode)
          found << value.location.start_offset
        end
      end
    end
    private_class_method :settings

    # What the texts say of the line of superclasses of a class, by the last
    # name alone, which is what every way to write a constant shares. The
    # Writer holds the line it resolved against it
    # (Signatures::Writer#settled_line?).
    Lines = Data.define(
      :open, #: bool -- whether a text may give any name to any class (const_set, or code that is run and is no literal)
      :loose, #: Set[String] -- names a text may give to a class otherwise than by `class`
      :parents #: Hash[String, Set[String]] -- by class, the last names of the superclasses the texts write, "" for an expression
    )

    # What a string needs to hold to write a class or another constant.
    WRITES_CONSTANTS = /\bclass\s+(?:::)?[A-Z]|\b[A-Z]\w*\s*(?:\|\||&&)?=(?![=~>])/ #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Lines
    def self.lines(texts)
      trees = texts.each_value.flat_map { trees(_1) } #: Array[Prism::Node]
      parents = {} #: Hash[String, Set[String]]
      loose = Redefined.assigned_constants(trees).to_set(&:to_s)
      nodes = trees.dup
      nodes.each do |node|
        case node
        when Prism::ClassNode
          written = node.superclass
          (parents[node.name.to_s] ||= Set.new) << last_name(written) if written
        when Prism::StringNode, Prism::InterpolatedStringNode
          # A string that reads as code may run, wherever it is handed on.
          code = Outline.code(node).to_s
          code.scan(/\b[A-Z]\w*/) { loose << Regexp.last_match.to_s } if code.match?(WRITES_CONSTANTS)
        end
        nodes.concat(node.compact_child_nodes)
      end
      Lines.new(open: nodes.any? { sets_constants?(_1) || runs_unread?(_1) }, loose:, parents:)
    end

    # The last name of a superclass as written. One made by a call on a
    # constant, as `Struct.new(:id)`, is the constant's.
    #: (Prism::Node) -> String
    def self.last_name(node)
      node = node.receiver || node if node.is_a?(Prism::CallNode)
      node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? node.name.to_s : ""
    end
    private_class_method :last_name

    # The calls that give an object the methods of a module, beside the send
    # of one: a module of `import_methods` lends the bodies of its methods.
    LENDERS = (ClosedWorld::MIXERS + %i[import_methods]).freeze #: Array[Symbol]

    # Words that code may stand behind on a line, where any other word before
    # a mixer makes a sentence of it, as in `Please include`.
    KEYWORDS = %w[then else do begin ensure return and or not if unless while until when in].freeze #: Array[String]

    # A mixer whose arguments a tag of a template stands in: in parentheses,
    # or on the line. The first word before it and what follows the last tag
    # of the line say whether it is a sentence.
    CUT_MIXER = /(?:(?<word>\w+)[ \t]+)?(?<dot>\.\s*)?\b(?:#{LENDERS.join("|")})(?:\s*\((?:(?!%>)[^()]|(?<nest>\((?:[^()]|\g<nest>)*\)))*?<%|[ \t]+(?![=(])(?:(?!%>)[^\n])*?<%[^\n]*%>(?<rest>[^\n]*))/ #: Regexp

    # A class whose superclass a tag stands in.
    CUT_CLASS = /\bclass\s+(?:::)?(?:\w+::)*([A-Z]\w*)\s*<(?!<)[^\n;%]*<%/ #: Regexp

    # Code for what a template writes out where a tag gives a mixer its
    # module, or a class its superclass, as `job.extend(<%= name %>)` does. The
    # Ruby that the template compiles to holds such a call as two strings, and
    # neither says that something is missing. Here a call stands for the value
    # that no text names.
    # @rbs text: String -- a template as written
    #: (String) -> String
    def self.printed(text)
      return "" unless text.include?("<%")

      found = text.to_enum(:scan, CUT_CLASS).map { "class #{Regexp.last_match(1)} < printed.value; end" }
      mixed = text.to_enum(:scan, CUT_MIXER).any? do
        match = Regexp.last_match or next
        next true if match[:dot] || match[:rest].nil?

        (match[:word].nil? || KEYWORDS.include?(match[:word])) && !match[:rest].match?(/\A[ \t]*(?:<(?!%)|(?!(?:#{KEYWORDS.join("|")}|end)\b)[a-zA-Z]{2})/)
      end
      found << "printed.extend(printed.value)" if mixed
      found.uniq.join("\n")
    end

    # The calls that give a refinement, the one object that answers
    # import_methods.
    REFINERS = %w[refine refinements used_refinements].freeze #: Array[String]
    # Those that hand a method out as an object, which `bind` runs on any.
    HANDS_OUT = %i[instance_method public_instance_method].freeze #: Array[Symbol]

    # The blocks that run on a class that takes a concern in, which the
    # booted app says.
    CONCERNS = %i[included prepended class_methods].freeze #: Array[Symbol]

    # The last names of the modules that a text gives to an object, or to a
    # class otherwise than in its body, where the booted app cannot say who
    # runs their methods: `job.extend(Loud)` may be on a Thread. nil where a
    # text gives a module it does not name, or takes one of the calls that do
    # so as a value: that may be any module. A call by a name of which the
    # text says less than two letters in a row does not count, as in
    # ClosedWorld.mixed_later. held names the classes and modules whose
    # mixins the facts hold; the body of any other gives its own to a class
    # nobody asked about, as `class Thread` in a test does. A concern that a
    # text lends gives what its blocks mix in to the class that takes it.
    # @rbs texts: Hash[String, String]
    # @rbs held: Set[String]
    #: (Hash[String, String], Set[String]) -> Set[String]?
    def self.lent(texts, held)
      found = Set.new #: Set[String]
      later = {} #: Hash[String, Array[Prism::Node]]
      # The code of a string runs in a class its text does not show.
      trees = texts.each_value.flat_map { |text| trees(text).each_with_index.map { |tree, i| [tree, i.zero? ? "" : nil] } } #: Array[[Prism::Node, String?]]
      # Where the texts run no code but what a literal spells, a string that
      # Ruby cannot read as code is run by none of them.
      trees = trees.reject { |tree, top| top.nil? && sentence?(tree.slice) } unless trees.any? { |tree, _| runs?(tree) }
      lenders = refines?(trees.map(&:first)) ? LENDERS : LENDERS - %i[import_methods]
      trees.each do |tree, top|
        matchers = Set.new.compare_by_identity #: Set[Prism::Node]
        queue = [[tree, top]] #: Array[[Prism::Node, String?]]
        queue.each do |node, body|
          return nil if hands_out?(node, lenders)

          matchers.merge(matchers_in(node)) if node.is_a?(Prism::CallNode)
          if node.is_a?(Prism::CallNode) && body && body != "" && node.receiver.nil? && CONCERNS.include?(node.name) && (block = node.block)
            (later[body.split("::").last.to_s] ||= []).concat(mixed_in(block, tree))
          end
          next queue.concat(node.compact_child_nodes.map { [_1, body] }) if matchers.include?(node)

          if node.is_a?(Prism::CallNode) && LENDERS.include?(node.name)
            into = ClosedWorld::MIXES_INTO.include?(node.name)
            unless body && body != "" && !into && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
              given = into ? [node.receiver].compact : lent_by(node, tree)

              return nil if (into && given.empty?) || !given.all? { constant?(_1) }

              found.merge(given.map { last_name(_1) })
            end
          end
          if (value = lending_option(node))
            return nil unless constant?(value) || NO_MODULE.any? { value.is_a?(_1) }

            found << last_name(value) if constant?(value)
            next queue << [value, body]
          end
          node.compact_child_nodes.each { |child| queue << [child, inside(node, child, body, held)] }
        end
      end
      lent = found.to_a
      lent.each do |name|
        given = later.delete(name) || []
        return nil unless given.all? { constant?(_1) }

        lent.concat(given.map { last_name(_1) })
      end
      found.merge(lent)
      found unless found.intersect?(Redefined.assigned_constants(trees.map(&:first)).to_set(&:to_s))
    end

    # What the mixers called on self in a concern's block hand over.
    # @rbs block: Prism::Node
    # @rbs tree: Prism::Node
    #: (Prism::Node, Prism::Node) -> Array[Prism::Node]
    def self.mixed_in(block, tree)
      nodes = [block] #: Array[Prism::Node]
      nodes.flat_map do |node|
        nodes.concat(node.compact_child_nodes)
        node.is_a?(Prism::CallNode) && LENDERS.include?(node.name) ? lent_by(node, tree) : []
      end
    end
    private_class_method :mixed_in

    # The calls of RSpec's matcher `include` in what `expect(orders).to` and
    # its kind take: they hold values, and mix nothing in.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.matchers_in(call)
      return [] unless %i[to not_to to_not].include?(call.name) && (on = call.receiver).is_a?(Prism::CallNode) && on.name == :expect && on.receiver.nil?

      nodes = call.arguments&.compact_child_nodes || [] #: Array[Prism::Node]
      nodes.each { |node| nodes.concat(node.compact_child_nodes.grep_v(Prism::BlockNode)) }
      nodes.select { _1.is_a?(Prism::CallNode) && _1.name == :include && _1.receiver.nil? && _1.block.nil? }
    end
    private_class_method :matchers_in

    # Whether a text may hold a refinement. Where none does, a name that
    # fits import_methods, as `:"import_#{reason}"` does, lends nothing.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.refines?(trees)
      nodes = trees.dup
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        (node.is_a?(Prism::CallNode) && REFINERS.include?(node.name.to_s)) || names_one?(node, REFINERS)
      end
    end
    private_class_method :refines?

    # Whether a node hands on a method as an object, or spells the name of a
    # call that lends a module's methods, for a send to take.
    # @rbs node: Prism::Node
    # @rbs lenders: Array[Symbol] -- those of LENDERS that an object of the texts may answer
    #: (Prism::Node, Array[Symbol]) -> bool
    def self.hands_out?(node, lenders)
      return HANDS_OUT.include?(node.name) if node.is_a?(Prism::CallNode)
      return false unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

      word = Outline.spelled(node)&.scrub
      return (lenders + HANDS_OUT).any? { _1.name == word } if word && !word.include?(Conversions::COMPUTED)

      said = Conversions.pattern(node).gsub(Conversions::COMPUTED, ".*")
      said.match?(/[a-z]{2}/) && (lenders + HANDS_OUT).any? { _1.to_s.match?(/\A#{said}\z/m) }
    end
    private_class_method :hands_out?

    # Values that are no module.
    NO_MODULE = [
      Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::InterpolatedSymbolNode,
      Prism::IntegerNode, Prism::FloatNode, Prism::RegularExpressionNode, Prism::ArrayNode, Prism::HashNode
    ].freeze #: Array[singleton(Prism::Node)]

    # The value under a key that spells the name of a call that lends a
    # module's methods, as in `has_many :orders, extend: Listing`, which
    # gives the module to each relation, or `after_action :log, prepend: true`,
    # which gives none.
    #: (Prism::Node) -> Prism::Node?
    def self.lending_option(node)
      node.value if node.is_a?(Prism::AssocNode) && (key = node.key).is_a?(Prism::SymbolNode) && LENDERS.include?(Literal.symbol(key.unescaped))
    end
    private_class_method :lending_option

    # What a call hands to a mixer that may be a module: no text, no options,
    # and no value of a local that holds a module made in place, whose body
    # the walk reads itself. RSpec's matcher `include("text")` takes values.
    # @rbs call: Prism::CallNode
    # @rbs tree: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> Array[Prism::Node]
    def self.lent_by(call, tree)
      given = (call.arguments&.arguments || []).reject { |each| NO_MODULE.any? { each.is_a?(_1) } || plain_options?(each) }
      # `extend self` gives a module's methods to the module alone.
      given = given.grep_v(Prism::SelfNode) if call.name == :extend && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode))
      given.reject { |each| new_module?(each) || (each.is_a?(Prism::LocalVariableReadNode) && made_in_place?(each.name, tree)) }
    end
    private_class_method :lent_by


    #: (Prism::Node) -> bool
    def self.new_module?(node) = node.is_a?(Prism::CallNode) && node.name == :new && node.receiver&.slice == "Module"
    private_class_method :new_module?

    # Whether every place of the text that gives a local of the name a value
    # writes `Module.new` to it.
    # @rbs name: Symbol
    # @rbs tree: Prism::Node
    #: (Symbol, Prism::Node) -> bool
    def self.made_in_place?(name, tree)
      nodes = [tree] #: Array[Prism::Node]
      nodes.all? do |node|
        nodes.concat(node.compact_child_nodes)
        next true if node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::CallNode) || !node.respond_to?(:name) || node.public_send(:name) != name

        node.is_a?(Prism::LocalVariableWriteNode) && new_module?(node.value)
      end
    end
    private_class_method :made_in_place?

    # The class or module in whose body a child node stands, or the concern
    # in whose block, where a mixin is one the facts hold; "" at the top, nil
    # elsewhere.
    # @rbs node: Prism::Node
    # @rbs child: Prism::Node
    # @rbs body: String?
    # @rbs held: Set[String]
    #: (Prism::Node, Prism::Node, String?, Set[String]) -> String?
    def self.inside(node, child, body, held)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        name = path.start_with?("::") || body == "" ? path.delete_prefix("::") : "#{body}::#{path}"
        name if body && held.include?(name)
      when Prism::SingletonClassNode then body if node.expression.is_a?(Prism::SelfNode)
      when Prism::DefNode, Prism::LambdaNode then nil
      when Prism::CallNode then body if !child.is_a?(Prism::BlockNode) || (node.receiver.nil? && CONCERNS.include?(node.name))
      else body
      end
    end
    private_class_method :inside

    # Whether a node is options whose keys and values the text writes out,
    # which are no module.
    #: (Prism::Node) -> bool
    def self.plain_options?(node) = node.is_a?(Prism::KeywordHashNode) && node.elements.all? { _1.is_a?(Prism::AssocNode) }
    private_class_method :plain_options?
    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # The places, as the line and the column of the name, of the calls of
    # the given names with no receiver, wherever they stand: the caller asks
    # that nothing else in the app has such a name, so the checker's word on
    # which method a call reached is the whole answer.
    # @rbs text: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> Array[[Integer, Integer]]
    def self.bare(text, names)
      return [] unless names.any? { text.include?(_1) }

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      found = [] #: Array[[Integer, Integer]]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.receiver.nil? && names.include?(node.name.to_s)

        place = node.message_loc
        found << [place.start_line, place.start_character_column] if place
      end
      found
    end

    # The calls of raise and fail on self in the defs of the text's classes
    # and modules. A def in a block, in a def, in `class << other`, or on
    # another object is on no class the text shows, and is left out. So is a
    # class written as a path inside another one, whose name the text does
    # not settle. concerns says that `class_methods` is Rails's, whose block is
    # the body of the module ClassMethods.
    # @rbs text: String
    # @rbs concerns: bool
    #: (String, ?concerns: bool) -> Array[Call]
    def self.calls(text, concerns: false)
      return [] unless NAMES.any? { text.include?(_1) }

      found = [] #: Array[Call]
      gather(Trees.of(text).value, nil, false, found, concerns)
      found
    end

    # @rbs node: Prism::Node
    # @rbs around: String? -- the class or module whose body this is, nil where none is settled
    # @rbs own: bool -- whether the body is of `class << self`
    # @rbs found: Array[Call]
    # @rbs concerns: bool
    #: (Prism::Node, String?, bool, Array[Call], bool) -> void
    def self.gather(node, around, own, found, concerns)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        name = path.delete_prefix("::") if around == "" || path.start_with?("::")
        name = "#{around}::#{path}" if name.nil? && around && !own && !path.include?("::")
        node.body&.then { gather(_1, name, false, found, concerns) }
      when Prism::SingletonClassNode
        node.body&.then { gather(_1, around, true, found, concerns) } if node.expression.is_a?(Prism::SelfNode) && !own && around != ""
      when Prism::DefNode
        return if around.nil? || around == "" || (node.receiver && (own || !node.receiver.is_a?(Prism::SelfNode)))

        kernel(node, around, own || !node.receiver.nil?, found)
      when Prism::CallNode
        block = node.block
        if concerns && around && around != "" && !own && node.name == :class_methods && node.receiver.nil? && node.arguments.nil? && block.is_a?(Prism::BlockNode)
          block.body&.then { gather(_1, "#{around}::ClassMethods", false, found, concerns) }
        else node.compact_child_nodes.each { gather(_1, around, own, found, concerns) }
        end
      when Prism::BlockNode, Prism::LambdaNode then nil
      when Prism::ProgramNode then gather(node.statements, "", false, found, concerns)
      else node.compact_child_nodes.each { gather(_1, around, own, found, concerns) }
      end
    end
    private_class_method :gather

    # The calls in one def, blocks included: a block that another object
    # runs has that object as its self only where the checker says so.
    #: (Prism::DefNode, String, bool, Array[Call]) -> void
    def self.kernel(definition, owner, own, found)
      nodes = [definition.parameters, definition.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        next if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)

        if node.is_a?(Prism::CallNode) && NAMES.include?(node.name.to_s) && (at = node.message_loc) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          found << Call.new(line: at.start_line, column: at.start_character_column, name: node.name.to_s, owner:, own:)
        end
        nodes.concat(node.compact_child_nodes)
      end
    end
    private_class_method :kernel
  end
end
