# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"
require_relative "compare_only_classes"

module Sigfactory
  # Which classes of the app a text gives away as a value, so that code which
  # no text shows may build one: `config.middleware.use Guard` has Rack call
  # `Guard.new(app)`. The calls of `new` in the texts then do not say what
  # initialize takes.
  #
  # A class stays where the text calls a method on it, derives from it, looks
  # a constant up in it, or only compares it. It stays too as an element of a
  # list that the text runs a block over at once, where the block does no more
  # than that with it. Everywhere else it goes on, an assignment and the value
  # of a def included, since the place that reads it may be anywhere. `self` in
  # the body of a class and in its class methods is the class, and so is
  # `self.class` in its other methods.
  #
  # `box.class` handed on may be any class, so it opens each one. One made
  # into a String (`"\#{error.class}"`) gives no class away.
  #
  # What it leaves out: the class of what a library's own constant gives, as
  # `ActionText::ContentHelper.sanitizer.class`, which is the library's, and a
  # name of one word in a string, which a library may look a class up by.
  #
  # Pure: texts in, the last name of each such class with the first place out.
  # It knows Prism, and nothing of the checker, files, or Rails.
  class HandedClasses
    # What asks about a class and keeps none. Ruby and the test libraries give
    # each of these names one meaning. `raise` and `fail` are omitted because
    # passing a class to them calls `exception`, which builds one with `new`.
    ASKS = %i[
      is_a? kind_of? instance_of? === == != equal? eql? <= < >= > <=> include? include extend prepend
      be_a be_an be_kind_of be_instance_of be_an_instance_of raise_error describe context expect allow
      allow_any_instance_of expect_any_instance_of instance_double class_double
    ].to_set.freeze #: Set[Symbol]

    # The checks of Minitest and Active Support, by the start of the name.
    CHECKS = /\A(?:assert|refute)(?:_|\z)/ #: Regexp

    # The calls on a class that give it back, something that holds it, or may
    # build one through reflection or exception creation.
    GIVES = %i[itself tap then yield_self freeze dup clone extend method public_method singleton_method to_proc presence with_options with in? to_enum enum_for singleton_class ancestors allocate exception send public_send __send__ class_eval module_eval instance_eval class_exec module_exec instance_exec try try!].to_set.freeze #: Set[Symbol]

    # The calls that give the class of an object.
    CLASSES = %i[class singleton_class superclass].to_set.freeze #: Set[Symbol]

    # What runs a block over a list and gives only what the block gives.
    RUNS = %i[map flat_map filter_map any? all? none? sum].to_set.freeze #: Set[Symbol]

    # A string that is the path of a constant. One word alone is a title or a
    # label as often as the name of a class.
    PATH = /\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)+\z/ #: Regexp

    # The nodes in which a class does no more than name something.
    NAMES = [
      Prism::ClassNode, Prism::ModuleNode, Prism::ConstantPathNode, Prism::ConstantPathWriteNode, Prism::RescueNode, Prism::WhenNode, Prism::InNode,
      Prism::DefNode, Prism::SingletonClassNode, Prism::DefinedNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode, Prism::ArrayPatternNode,
      Prism::HashPatternNode, Prism::FindPatternNode, Prism::AlternationPatternNode, Prism::CapturePatternNode
    ].freeze #: Array[singleton(Prism::Node)]

    # Where a node stands: the nodes around it from the outside in, the class
    # or module it is written in, and whether self is that class there.
    Place = Data.define(
      :around, #: Array[Prism::Node]
      :host, #: String?
      :itself, #: bool
      :nesting #: Array[String]
    )

    # @rbs @found: Hash[String, String]
    # @rbs @written: Set[String]
    # @rbs @unnamed: Array[[String, String?]]
    # @rbs @compare_only: Hash[String, Array[{ owner: String, index: Integer }]]
    # @rbs @rescue_from_owners: Set[String]
    # @rbs @superclasses: Hash[String, Array[String]]

    # The place each class is handed on at first, by its last name.
    attr_reader :found #: Hash[String, String]

    # @rbs texts: Hash[String, String] -- by path, a template as the Ruby its handler wrote
    # @rbs compare_only: Array[CompareOnlyClasses::Entry]
    # @rbs rescue_from_owners: Set[String]
    # @rbs superclasses: Hash[String, Array[String]]
    #: (Hash[String, String], ?compare_only: Array[CompareOnlyClasses::Entry], ?rescue_from_owners: Set[String], ?superclasses: Hash[String, Array[String]]) -> void
    def initialize(texts, compare_only: [], rescue_from_owners: Set.new, superclasses: {})
      @found = {}
      @written = Set.new
      @unnamed = []
      @superclasses = superclasses
      @rescue_from_owners = rescue_from_owners
      @compare_only = safe_compare_only(texts, compare_only)
      texts.each { |path, text| read(path, Trees.parse(text).value, Place.new(around: [], host: nil, itself: false, nesting: [])) if text.scrub.match?(/[A-Z]|\bself\b|class\b/) }
    end

    # Drops any compare-only entry whose reader, method, or owner is touched
    # in app texts in a way that could expose or redefine the container.
    # @rbs texts: Hash[String, String]
    # @rbs compare_only: Array[CompareOnlyClasses::Entry]
    #: (Hash[String, String], Array[CompareOnlyClasses::Entry]) -> Hash[String, Array[{ owner: String, index: Integer }]]
    def safe_compare_only(texts, compare_only)
      return {} if compare_only.empty?

      forbidden = Set.new #: Set[String]
      owner_names = compare_only.to_set(&:owner)
      texts.each_value do |text|
        parsed = Trees.parse(text)
        stack = [[parsed.value, []]] #: Array[[Prism::Node, Array[String]]]
        while (node, nesting = stack.pop)
          case node
          when Prism::DefNode
            forbidden << node.name.to_s
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::AliasMethodNode
            forbidden << node.new_name.unescaped if node.new_name.is_a?(Prism::SymbolNode)
            forbidden << node.old_name.unescaped if node.old_name.is_a?(Prism::SymbolNode)
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::SymbolNode
            compare_only.each do |entry|
              forbidden << "reader:#{entry.owner}:#{entry.reader}" if entry.reader && node.unescaped == entry.reader
              forbidden << entry.name if node.unescaped == entry.name
            end
          when Prism::StringNode
            compare_only.each do |entry|
              forbidden << "reader:#{entry.owner}:#{entry.reader}" if entry.reader && node.unescaped == entry.reader
            end
          when Prism::CallNode
            forbidden << node.name.to_s if %i[=== == != < <= > >= keys fetch [] []= << find detect].include?(node.name) && node.receiver.nil?
            compare_only.each do |entry|
              reader = entry.reader
              forbidden << "reader:#{entry.owner}:#{reader}" if reader && node.name.to_s == reader
              recv = node.receiver ? CompareOnlyClasses.resolve_const(node.receiver, nesting) : nil
              if recv && owner_names.include?(recv) && GIVES.include?(node.name)
                forbidden << "owner:#{recv}"
              end
            end
            if %i[define_method define_singleton_method alias_method].include?(node.name)
              first = node.arguments&.arguments&.first
              forbidden << first.unescaped if first.is_a?(Prism::SymbolNode)
              forbidden << first.unescaped if first.is_a?(Prism::StringNode)
            end
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::ClassNode, Prism::ModuleNode
            resolved = CompareOnlyClasses.resolve_const(node.constant_path, nesting)
            forbidden << "owner:#{resolved}" if resolved && owner_names.include?(resolved)
            child_nesting = resolved ? resolved.split("::") : nesting
            node.body&.compact_child_nodes&.each { stack << [_1, child_nesting] }
          when Prism::SingletonClassNode
            resolved = CompareOnlyClasses.resolve_const(node.expression, nesting)
            forbidden << "owner:#{resolved}" if resolved && owner_names.include?(resolved)
            node.body&.compact_child_nodes&.each { stack << [_1, nesting] }
          when Prism::LocalVariableWriteNode
            val = CompareOnlyClasses.resolve_const(node.value, nesting)
            forbidden << "owner:#{val}" if val && owner_names.include?(val)
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode
            val = CompareOnlyClasses.resolve_const(node.value, nesting)
            forbidden << "owner:#{val}" if val && owner_names.include?(val)
            node.compact_child_nodes.each { stack << [_1, nesting] }
          else
            node.compact_child_nodes.each { stack << [_1, nesting] }
          end
        end
      end

      grouped = {} #: Hash[String, Array[{ owner: String, index: Integer }]]
      compare_only.each do |entry|
        next if forbidden.include?(entry.name)
        next if entry.reader && (forbidden.include?(entry.reader) || forbidden.include?("reader:#{entry.owner}:#{entry.reader}"))
        next if forbidden.include?("owner:#{entry.owner}")

        (grouped[entry.name] ||= []) << { owner: entry.owner, index: entry.index }
      end
      grouped
    end

    # The method, open where one of the classes whose `new` runs it is handed
    # on. Only an initialize is asked about.
    # @rbs method: Parameters::Method
    #: (Parameters::Method) -> Parameters::Method
    def opening(method)
      return method if method.open || method.name != "initialize"

      builders = method.callers.map { _1.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::") }
      given = builders.find { @found.key?(_1.split("::").last.to_s) }
      return method.with(open: "#{@found.fetch(given.split("::").last.to_s)} hands #{given} on, and what takes it may build one") if given

      place = unnamed
      place.nil? ? method : method.with(open: "#{place} hands on the class of an object that the text does not name, and what takes it may build one")
    end

    # The first place that hands on a class which the text does not name.
    #: () -> String?
    def unnamed = @unnamed.find { |_, constant| constant.nil? || @written.include?(constant) }&.first

    private

    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (String, Prism::Node, Place) -> void
    def read(path, node, place)
      name = named(node, place)
      if name
        @found[name] ||= "#{path}:#{node.location.start_line}" unless kept?(node, place)
      elsif node.is_a?(Prism::CallNode) && CLASSES.include?(node.name) && !spelled?(place.around) && !kept?(node, place)
        @unnamed << ["#{path}:#{node.location.start_line}", root(node)]
      end
      inside = place.with(around: place.around + [node])
      case node
      when Prism::ClassNode, Prism::ModuleNode
        resolved = CompareOnlyClasses.resolve_const(node.constant_path, place.nesting)
        child_nesting = resolved ? resolved.split("::") : place.nesting + [node.name.to_s]
        inside = inside.with(host: node.name.to_s, itself: true, nesting: child_nesting)
        @written << node.name.to_s
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode then @written << node.name.to_s
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then @written << node.target.name.to_s
      when Prism::SingletonClassNode then inside = inside.with(itself: false)
      when Prism::DefNode
        # A def in `class << self` is one of the class too.
        inside = inside.with(itself: !node.receiver.nil? || place.around.reverse.find { !_1.is_a?(Prism::StatementsNode) && !_1.is_a?(Prism::CallNode) && !_1.is_a?(Prism::ArgumentsNode) }.is_a?(Prism::SingletonClassNode))
      end
      node.compact_child_nodes.each { read(path, _1, inside) }
    end

    # The last name of the class that the node gives, nil where it gives none
    # that the text shows.
    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Place) -> String?
    def named(node, place)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.name&.to_s
      when Prism::StringNode, Prism::SymbolNode then node.unescaped.scrub.then { |word| word.split("::").last if word.match?(PATH) }
      when Prism::SelfNode then place.host if place.itself
      when Prism::CallNode then place.host if node.name == :class && !place.itself && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      end
    end

    # The last name of the constant that a chain of calls starts at, nil
    # where it starts at another value.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def root(node)
      case node
      when Prism::CallNode then node.receiver&.then { root(_1) }
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.name.to_s
      end
    end

    # Whether the value goes into a String.
    # @rbs around: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def spelled?(around)
      list = around.last
      around[-2].is_a?(Prism::EmbeddedStatementsNode) && list.is_a?(Prism::StatementsNode) && list.body.size == 1
    end

    # Whether the place leaves the class with the code around it.
    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Place) -> bool
    def kept?(node, place)
      around = place.around
      parent = around.last
      return parent.target.equal?(node) if parent.is_a?(Prism::ConstantPathWriteNode)
      return true if NAMES.any? { parent.is_a?(_1) }
      return !GIVES.include?(parent.name) if parent.is_a?(Prism::CallNode)

      return true if compare_only_arg?(node, place)

      left = around.reverse.drop_while { |one| [Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode].any? { one.is_a?(_1) } }
      return asked?(left[1]) if left[0].is_a?(Prism::ArgumentsNode)
      return false unless parent.is_a?(Prism::ArrayNode) && (call = around[-2]).is_a?(Prism::CallNode) && call.receiver.equal?(parent)

      ASKS.include?(call.name) || (RUNS.include?(call.name) && call.arguments.nil? && called_on?(call.block))
    end

    # Whether node is a direct positional argument to Active Support's
    # rescue_from or a proven compare-only library class method.
    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Place) -> bool
    def compare_only_arg?(node, place)
      around = place.around
      args_node = around.last
      call = around[-2]
      return false unless args_node.is_a?(Prism::ArgumentsNode) && call.is_a?(Prism::CallNode)

      # Direct positional argument only (not inside KeywordHashNode / AssocNode / ArrayNode / SplatNode).
      idx = args_node.arguments.index { _1.equal?(node) }
      return false if idx.nil?

      host_full = place.nesting.empty? ? place.host : place.nesting.join("::")
      if (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && place.itself && host_full
        return true if call.name == :rescue_from && @rescue_from_owners.include?(host_full)
      end

      entries = @compare_only[call.name.to_s]
      return false unless entries

      target_ancestors = if call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)
                           return false unless place.itself && host_full

                           [host_full, *(@superclasses[host_full] || [])]
                         else
                           recv = resolve_receiver(call.receiver, place.nesting)
                           return false unless recv

                           [recv, *(@superclasses[recv] || [])]
                         end
      entries.any? { |entry| entry[:index] == idx && target_ancestors.include?(entry[:owner]) }
    end

    # Resolves a constant receiver without matching a shadowed outer name.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> String?
    def resolve_receiver(node, nesting)
      return node.name.to_s if node.is_a?(Prism::ConstantPathNode) && node.parent.nil?

      full = CompareOnlyClasses.resolve_const(node, [])
      return nil unless full

      if node.is_a?(Prism::ConstantReadNode)
        nesting.size.downto(1) do |depth|
          candidate = (nesting.take(depth) + [full]).join("::")
          return candidate if @superclasses.key?(candidate) || @written.include?(node.name.to_s) && candidate != full
        end
      end
      full
    end

    # @rbs call: Prism::Node?
    #: (Prism::Node?) -> bool
    def asked?(call) = call.is_a?(Prism::CallNode) && (ASKS.include?(call.name) || call.name.match?(CHECKS))

    # Whether a block with one parameter does no more with it than call its
    # methods.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def called_on?(block)
      return false unless block.is_a?(Prism::BlockNode)

      name = case (taken = block.parameters)
      when Prism::ItParametersNode then nil
      when Prism::NumberedParametersNode then taken.maximum == 1 ? :_1 : (return false)
      when Prism::BlockParametersNode
        first = taken.parameters&.requireds || [] #: Array[Prism::Node]
        only = first.first
        return false unless taken.locals.empty? && first.size == 1 && taken.parameters&.compact_child_nodes&.size == 1 && only.is_a?(Prism::RequiredParameterNode)

        only.name
      else return false
      end
      left = [[block.body, nil]] #: Array[[Prism::Node?, Prism::Node?]]
      while (node, parent = left.pop)
        next if node.nil?

        read = node.is_a?(Prism::ItLocalVariableReadNode) || (node.is_a?(Prism::LocalVariableReadNode) && node.name == name)
        return false if read && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !GIVES.include?(parent.name))

        node.compact_child_nodes.each { left << [_1, node] }
      end
      true
    end
  end
end
