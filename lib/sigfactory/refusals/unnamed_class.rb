# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../checker/implements"
require_relative "../trees"

module Sigfactory
  # The refusals in the block of a class that gets no name, and on a value
  # that gets a method of its own:
  #
  #     entry = Struct.new(:terms) do
  #       def size = terms.size
  #     end.new([])
  #
  #     job = Class.new(ApplicationJob) do
  #       def perform = logger.info("done")
  #     end
  #
  #     def entry.title = "one"
  #     entry.title
  #
  # The checker reads the defs of such a block on the class around it, so it
  # refuses `terms` and `logger`, and it says that no signature declares the
  # defs. No signature can: the class has no name to declare it by.
  #
  # The block of a scope is one more: Active Record makes a module of it, which
  # the scope's relation extends itself with.
  #
  # So is the block of a controller's or a mailer's `helper`: Rails makes a
  # module of it for the views, so a def there answers what a view answers.
  #
  # What the text itself gives the class or the value is known here: its defs,
  # its members, its readers and writers. For a class above it with a name,
  # `written` gives the text with a note that says so on each def, and the
  # checker says what is left. A name that neither answers stays refused. Only
  # where the class above is an expression, as in `Class.new(described_class)`,
  # does nothing say what an unknown name is, and its refusal goes.
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class UnnamedClass
    UNDECLARED = "Ruby::UndeclaredMethodDefinition" #: String
    REFUSED = /\AType `[^`]+` does not have method `([^`]+)`\z/ #: Regexp

    # The calls that make a class from a block, with the class above it.
    ABOVE = { "Class.new" => "::Object", "Struct.new" => "::Struct[untyped]", "Data.define" => "::Data", "Module.new" => nil }.freeze #: Hash[String, String?]

    RELATION = "::ActiveRecord_Relation" #: String

    # The view class that Signatures writes for a controller, and the one that
    # stands in where it writes none.
    VIEWS = "Sigfactory::Views::" #: String
    VIEW = "ActionView::Base" #: String

    ATTRIBUTES = { attr_reader: [""], attr_writer: ["="], attr_accessor: ["", "="] }.freeze #: Hash[Symbol, Array[String]]

    # A block of one, with what its text gives an instance and the class
    # itself. above is the class it inherits from, nil where that is not
    # known, and open says that it is an expression. mixed says that the block
    # is a module's, and only its defs run on an object of above.
    Made = Data.define(
      :block, #: Prism::BlockNode
      :above, #: String?
      :open, #: bool
      :mixed, #: bool
      :instance, #: Array[String]
      :own #: Array[String]
    )

    # Whether the text may hold such a block or def at all.
    # @rbs text: String
    #: (String) -> bool
    def self.may?(text) = text.match?(/\b(?:Class|Struct|Module)\.new\b|\bData\.define\b|\bdef\s+[a-z_]\w*\s*\.|\bdefine_singleton_method\b|^\s*scope\b|\bhelper(?:\(\))?\s*(?:do\b|\{)/)

    # @rbs @text: String
    # @rbs @concerns: Set[String]
    # @rbs @controllers: Set[String]
    # @rbs @known: ^(String) -> bool
    # @rbs @refused: Array[Diagnostic]
    # @rbs @gone: Array[Diagnostic]
    # @rbs @noted: Array[[Diagnostic, Made, Prism::DefNode?]]

    # known says whether a signature declares a class of the name.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    # @rbs known: ^(String) -> bool
    # @rbs controllers: Set[String]
    #: (String, Array[Diagnostic], ^(String) -> bool, Set[String], ?Set[String]) -> void
    def initialize(text, refused, known, controllers, concerns = Set.new)
      @concerns = concerns
      @controllers = controllers
      @text = text
      @known = known
      @refused = refused
      @gone = []
      @noted = []
      program = Trees.parse(text).value
      ways = {} #: Hash[[Integer, Integer], Array[Prism::Node]]
      ways_to(program, [], refused.to_set { [_1.line, _1.column] }, ways)
      refused.each { |row| (way = ways[[row.line, row.column]]) && judge(row, way) }
    end

    # The text the checker is to read, or nil where nothing is left to ask.
    #: () -> String?
    def written
      return if @noted.empty?

      made = @noted.to_h { |_, each, _| [each.block.location.start_offset, each] }
      # `with_ends` moves no line and no column of a block.
      text = Implements.ended(@text, made.values.flat_map { Implements.own_defs(_1.block.body) }.select(&:equal_loc))
      notes = {} #: Hash[Integer, String]
      each(Trees.parse(text).value) do |node|
        next unless node.is_a?(Prism::BlockNode)

        one = made.values.find { _1.block.opening_loc.start_line == node.opening_loc.start_line && _1.block.opening_loc.start_column == node.opening_loc.start_column } or next
        above = one.above or next
        singleton = "singleton(#{above[/\A[\w:]+/]})"
        line = Implements.do_line(node) unless one.mixed
        notes[line] = singleton if line
        Implements.own_defs(node.body).each do |held|
          at = Implements.note_line(held, singleton: true)
          notes[at] = held.receiver ? singleton : above if at
        end
      end
      Implements.noted(text, notes)
    end

    # The refusals that go: the ones the text alone answers, and the ones the
    # checker takes back once it reads the written text.
    # @rbs after: Array[Diagnostic]?
    #: (Array[Diagnostic]?) -> Array[Diagnostic]
    def gone(after)
      return @gone if after.nil?

      left = after.to_set { [_1.line, name(_1)] }
      @gone + @noted.map(&:first).reject { left.include?([_1.line, name(_1)]) }
    end

    private

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String?
    def name(diagnostic) = REFUSED.match(diagnostic.message)&.[](1)

    # The way from the top to the call or def that each place names.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    # @rbs places: Set[[Integer, Integer]]
    # @rbs found: Hash[[Integer, Integer], Array[Prism::Node]]
    #: (Prism::Node, Array[Prism::Node], Set[[Integer, Integer]], Hash[[Integer, Integer], Array[Prism::Node]]) -> void
    def ways_to(node, above, places, found)
      way = [*above, node]
      place = case node
              when Prism::CallNode then node.message_loc
              when Prism::DefNode then node.name_loc
              end
      at = place && [place.start_line, place.start_character_column] #: [Integer, Integer]?
      found[at] = way if at && places.include?(at)
      node.compact_child_nodes.each { ways_to(_1, way, places, found) }
    end

    # @rbs row: Diagnostic
    # @rbs way: Array[Prism::Node]
    #: (Diagnostic, Array[Prism::Node]) -> void
    def judge(row, way)
      node = way.last
      if row.id == UNDECLARED
        return unless node.is_a?(Prism::DefNode)

        receiver = node.receiver
        value = receiver && !receiver.is_a?(Prism::SelfNode) && !receiver.is_a?(Prism::ConstantReadNode) && !receiver.is_a?(Prism::ConstantPathNode)
        @gone << row if value || made(way[0...-1] || [])
        return
      end

      called = name(row) or return
      return unless node.is_a?(Prism::CallNode) && node.name.to_s == called

      # In an inclusion hook the controller receives helper itself.
      # Let the same host check decide both the macro and its body.
      if node.name == :helper && !node.receiver && (block = node.block).is_a?(Prism::BlockNode) && host_hook?(way) && made([*way, block])
        @gone << row
        return
      end

      own = node.receiver
      if own.nil? || own.is_a?(Prism::SelfNode)
        on_self(row, called, way)
      elsif own.is_a?(Prism::LocalVariableReadNode)
        @gone << row if given(own.name, way).include?(called)
      end
    end

    # @rbs row: Diagnostic
    # @rbs called: String
    # @rbs way: Array[Prism::Node]
    #: (Diagnostic, String, Array[Prism::Node]) -> void
    def on_self(row, called, way)
      defs = way.filter_map { _1 if _1.is_a?(Prism::DefNode) }
      inner = defs.last
      if inner && (receiver = inner.receiver).is_a?(Prism::LocalVariableReadNode)
        @gone << row if given(receiver.name, way).include?(called)
        return
      end

      one = made(way) or return
      held = defs.find { |each| each.location.start_offset > one.block.location.start_offset }
      names = held && held.receiver.nil? ? one.instance : one.own
      if names.include?(called) || one.open then @gone << row
      elsif one.above then @noted << [row, one, held]
      end
    end

    # A module can install helpers through the host Ruby passes to included.
    #: (Array[Prism::Node]) -> bool
    def host_hook?(way)
      hook = way.filter_map { _1 if _1.is_a?(Prism::DefNode) }.last
      return false unless hook && hook.receiver.is_a?(Prism::SelfNode) && %i[included prepended].include?(hook.name)
      parameter = hook.parameters&.requireds&.first
      return false unless parameter.is_a?(Prism::RequiredParameterNode)
      body = hook.body
      return false unless body.is_a?(Prism::StatementsNode) && body.body.one?

      call = body.body.first
      call.is_a?(Prism::CallNode) && way.include?(call) && %i[class_eval module_eval].include?(call.name) &&
        (host = call.receiver).is_a?(Prism::LocalVariableReadNode) && host.name == parameter.name
    end

    # The innermost block of a class with no name around a place, nil where
    # another class or another self stands between.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Made?
    def made(way)
      nesting = way.filter_map { _1 if _1.is_a?(Prism::ClassNode) || _1.is_a?(Prism::ModuleNode) }
      way.each_with_index.reverse_each do |node, index|
        return if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
        next unless node.is_a?(Prism::BlockNode)

        call = way[index - 1]
        next unless call.is_a?(Prism::CallNode)

        maker = "#{call.receiver&.slice&.delete_prefix("::")}.#{call.name}"
        if ABOVE.key?(maker)
          # A constant names the class, and Implements says so.
          return if index > 1 && way[index - 2].is_a?(Prism::ConstantWriteNode)

          return made_by(call, node, maker, nesting)
        end
        if %i[scope helper].include?(call.name) && call.receiver.nil? && call.block.equal?(node)
          names = [] #: Array[String]
          nesting.each do |space|
            names.clear if space.constant_path.slice.start_with?("::")
            path = Implements.path(space.constant_path)
            names << path if path
          end
          around = names.join("::")
          if call.name == :helper && !@controllers.include?(around)
            return unless @concerns.include?(around)
            return unless host_hook?(way.first(index)) || way.first(index).any? do |outer|
              outer.is_a?(Prism::CallNode) && outer.receiver.nil? && %i[included prepended].include?(outer.name)
            end
          end

          above = call.name == :scope ? known(around)&.+(RELATION) : known("#{VIEWS}#{around}") || known(VIEW)
          return Made.new(block: node, above:, open: false, mixed: true, instance: Implements.own_defs(node.body).map { _1.name.to_s }, own: [])
        end
        return if Implements::OTHER_SELF.include?(call.name)
      end
      nil
    end

    # @rbs call: Prism::CallNode
    # @rbs block: Prism::BlockNode
    # @rbs maker: String
    # @rbs nesting: Array[Prism::ClassNode | Prism::ModuleNode]
    #: (Prism::CallNode, Prism::BlockNode, String, Array[Prism::ClassNode | Prism::ModuleNode]) -> Made
    def made_by(call, block, maker, nesting)
      first = call.arguments&.arguments&.first
      above = ABOVE.fetch(maker)
      open = false
      if maker == "Class.new" && first
        above = resolved(first, nesting)
        open = above.nil?
      end
      members = %w[Struct.new Data.define].include?(maker) ? symbols(call) : [] #: Array[String]
      defs = Implements.own_defs(block.body)
      instance = members + members.map { "#{_1}=" } + defs.select { _1.receiver.nil? }.map { _1.name.to_s }
      Implements.statements(block.body).each do |node|
        next unless node.is_a?(Prism::CallNode) && node.receiver.nil?

        symbols = symbols(node)
        ATTRIBUTES.fetch(node.name, []).each { |ending| instance.concat(symbols.map { "#{_1}#{ending}" }) }
        instance.concat(symbols.first(1)) if node.name == :define_method
      end
      Made.new(block:, above:, open:, mixed: false, instance:, own: defs.select(&:receiver).map { _1.name.to_s })
    end

    # The names a call is given as symbols.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def symbols(call) = (call.arguments&.arguments || []).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) }

    # The class a constant names, by the nesting it is written in, nil where
    # no signature declares one.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[Prism::ClassNode | Prism::ModuleNode]
    #: (Prism::Node, Array[Prism::ClassNode | Prism::ModuleNode]) -> String?
    def resolved(node, nesting)
      path = Implements.path(node) or return
      return known(path) if node.slice.start_with?("::")

      around = nesting.sort_by { _1.location.start_offset }.map { Implements.path(_1.constant_path).to_s }
      (0..around.size).reverse_each do |count|
        found = known([*around.first(count), path].join("::"))
        return found if found
      end
      nil
    end

    # @rbs name: String
    #: (String) -> String?
    def known(name) = @known.call(name) ? "::#{name}" : nil

    # The methods that the code around a place gives the value of a local
    # itself: a `def value.name`, or a `define_singleton_method` on it. Only
    # the blocks and the def around the place count, since a local of the name
    # elsewhere is another one.
    # @rbs local: Symbol
    # @rbs way: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Array[String]
    def given(local, way)
      names = [] #: Array[String]
      way.each do |scope|
        next unless [Prism::DefNode, Prism::BlockNode, Prism::ProgramNode].include?(scope.class)

        within(scope) do |node|
          case node
          when Prism::DefNode
            receiver = node.receiver
            names << node.name.to_s if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == local
          when Prism::CallNode
            receiver = node.receiver
            symbol = node.arguments&.arguments&.first
            names << symbol.unescaped if node.name == :define_singleton_method && receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == local && symbol.is_a?(Prism::SymbolNode)
          end
        end
      end
      names
    end

    # The nodes of a scope, without what is in a block or a def in it.
    # @rbs scope: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def within(scope, &block)
      scope.compact_child_nodes.each do |node|
        yield node
        within(node, &block) unless node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode)
      end
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
