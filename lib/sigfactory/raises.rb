# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "conversions"
require_relative "outline"
require_relative "redefined"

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

    # The names that no text of the app gives to a method.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[String]
    def self.free(texts)
      definitions = Redefined.definitions(texts)
      trees = texts.each_value.flat_map { trees(_1) }
      inert = SETTINGS.select { |reader, writer| inert?(trees, definitions, reader.to_s, writer.to_s) }
      NAMES.reject { |name| definitions.any? { ClosedWorld.gives?(_1, name) } || trees.any? { spelled?(_1, name, inert) } }
    end

    # The tree of a text, and one for each string in it that may be code,
    # however deep: `class_eval "config_accessor :raise"` writes a method
    # from a name that stands in a string alone. What runs a string, or
    # hands it on, is not asked. Every text is parsed: a search for the
    # word would miss a name that an escape or an interpolation writes.
    # @rbs text: String
    #: (String) -> Array[Prism::ProgramNode]
    def self.trees(text)
      found = [Prism.parse(text).value]
      found.each do |tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          code = Outline.code(node)
          found << Prism.parse(code).value if code&.match?(/\W/)
        end
      end
    end
    private_class_method :trees

    # The settings of Rails that take :raise as a word of their own, by the
    # reader of `config` and the writer. Rails compares the value and writes
    # no method from it.
    SETTINGS = [
      %i[active_support deprecation=], %i[active_support disallowed_deprecation=],
      %i[action_controller action_on_unpermitted_parameters=], %i[active_record action_on_strict_loading_violation=]
    ].freeze #: Array[[Symbol, Symbol]]

    # Whether a text spells the name as a symbol, a string, or a key,
    # whatever takes it: a list of the calls that write a method from a name
    # is never whole, and a writer can be one of them. The one exception is
    # a setting of Rails (settings).
    # @rbs tree: Prism::ProgramNode
    # @rbs name: String
    # @rbs inert: Array[[Symbol, Symbol]] -- the settings that are Rails's own in the app
    #: (Prism::ProgramNode, String, Array[[Symbol, Symbol]]) -> bool
    def self.spelled?(tree, name, inert)
      set = [] #: Array[Integer]
      settings(tree, false, false, inert, set) unless inert.empty?
      nodes = [tree] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        names?(node, name) && !set.include?(node.location.start_offset)
      end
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
    def self.names?(node, name)
      added = false
      case node
      when Prism::DefNode then said = node.name.to_s.scrub
      when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::GlobalVariableOperatorWriteNode
        said = ".*#{Conversions.pattern(node.value)}"
        added = true
      else said = Conversions.pattern(node)
      end
      return false if said == ".*"

      like = said.gsub(Conversions::COMPUTED, ".*")
      like.match?(added || node.is_a?(Prism::CallNode) ? /[a-z]{2}/i : /[a-z]/i) && name.match?(/\A#{like}\z/m)
    end
    private_class_method :names?

    # Whether a setting is Rails's own in the app, and its value stays
    # there: no text defines a name on the way to it, defines a constant
    # named Rails, or reads the setting back.
    # @rbs trees: Array[Prism::ProgramNode]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs reader: String
    # @rbs writer: String
    #: (Array[Prism::ProgramNode], Array[Redefined::Definition], String, String) -> bool
    def self.inert?(trees, definitions, reader, writer)
      setting = writer.delete_suffix("=")
      return false if definitions.any? { |each| ["application", "config", "configure", reader, writer, setting].any? { ClosedWorld.gives?(each, _1) } }

      trees.none? do |tree|
        next true if other_rails?(tree)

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

    # Whether a node may run code that no literal gives, as `eval(code)`
    # does, or hands on one of the calls that do.
    #: (Prism::Node) -> bool
    def self.runs_unread?(node)
      return ClosedWorld::STRING_EVALS.any? { names?(node, _1.to_s) } unless node.is_a?(Prism::CallNode) && ClosedWorld::STRING_EVALS.include?(node.name)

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

    # The calls of raise and fail on self in the defs of the text's classes
    # and modules. A def in a block, in a def, in `class << other`, or on
    # another object is on no class the text shows, and is left out. So is a
    # class written as a path inside another one, whose name the text does
    # not settle.
    # @rbs text: String
    #: (String) -> Array[Call]
    def self.calls(text)
      return [] unless NAMES.any? { text.include?(_1) }

      found = [] #: Array[Call]
      gather(Prism.parse(text).value, nil, false, found)
      found
    end

    # @rbs node: Prism::Node
    # @rbs around: String? -- the class or module whose body this is, nil where none is settled
    # @rbs own: bool -- whether the body is of `class << self`
    # @rbs found: Array[Call]
    #: (Prism::Node, String?, bool, Array[Call]) -> void
    def self.gather(node, around, own, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        name = path.delete_prefix("::") if around == "" || path.start_with?("::")
        name = "#{around}::#{path}" if name.nil? && around && !own && !path.include?("::")
        node.body&.then { gather(_1, name, false, found) }
      when Prism::SingletonClassNode
        node.body&.then { gather(_1, around, true, found) } if node.expression.is_a?(Prism::SelfNode) && !own && around != ""
      when Prism::DefNode
        return if around.nil? || around == "" || (node.receiver && (own || !node.receiver.is_a?(Prism::SelfNode)))

        kernel(node, around, own || !node.receiver.nil?, found)
      when Prism::BlockNode, Prism::LambdaNode then nil
      when Prism::ProgramNode then gather(node.statements, "", false, found)
      else node.compact_child_nodes.each { gather(_1, around, own, found) }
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
