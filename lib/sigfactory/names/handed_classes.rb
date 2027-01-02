# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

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
    # What asks about a class, or raises it, and keeps none. Ruby and the test
    # libraries give each of these names one meaning.
    ASKS = %i[
      is_a? kind_of? instance_of? === == != equal? eql? <= < >= > <=> include? raise fail include extend prepend
      be_a be_an be_kind_of be_instance_of be_an_instance_of raise_error describe context expect allow
      allow_any_instance_of expect_any_instance_of instance_double class_double
    ].to_set.freeze #: Set[Symbol]

    # The checks of Minitest and Active Support, by the start of the name.
    CHECKS = /\A(?:assert|refute)(?:_|\z)/ #: Regexp

    # The calls on a class that give it back or something that holds it, and
    # `extend`, whose module may build one by `new`.
    GIVES = %i[itself tap then yield_self freeze dup clone extend method public_method to_proc presence with_options in? to_enum enum_for singleton_class allocate].to_set.freeze #: Set[Symbol]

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
      :itself #: bool
    )

    # @rbs @found: Hash[String, String]
    # @rbs @written: Set[String]
    # @rbs @unnamed: Array[[String, String?]]
    # @rbs @kept_offsets: Set[[String, Integer]]

    # The place each class is handed on at first, by its last name.
    attr_reader :found #: Hash[String, String]

    # @rbs texts: Hash[String, String] -- by path, a template as the Ruby its handler wrote
    # @rbs kept_offsets: Set[[String, Integer]] -- `[path, start_offset]` pairs known not to escape
    #: (Hash[String, String], ?kept_offsets: Set[[String, Integer]]) -> void
    def initialize(texts, kept_offsets: Set.new)
      @found = {}
      @written = Set.new
      @unnamed = []
      @kept_offsets = kept_offsets
      texts.each { |path, text| read(path, Trees.parse(text).value, Place.new(around: [], host: nil, itself: false)) if text.scrub.match?(/[A-Z]|\bself\b|class\b/) }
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
        @found[name] ||= "#{path}:#{node.location.start_line}" unless kept?(node, place.around) || @kept_offsets.include?([path, node.location.start_offset])
      elsif node.is_a?(Prism::CallNode) && CLASSES.include?(node.name) && !spelled?(place.around) && !kept?(node, place.around)
        @unnamed << ["#{path}:#{node.location.start_line}", root(node)]
      end
      inside = place.with(around: place.around + [node])
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inside = inside.with(host: node.name.to_s, itself: true)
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
    # @rbs around: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> bool
    def kept?(node, around)
      parent = around.last
      return true if NAMES.any? { parent.is_a?(_1) }
      return !GIVES.include?(parent.name) if parent.is_a?(Prism::CallNode)

      left = around.reverse.drop_while { |one| [Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode].any? { one.is_a?(_1) } }
      return asked?(left[1]) if left[0].is_a?(Prism::ArgumentsNode)
      return false unless parent.is_a?(Prism::ArrayNode) && (call = around[-2]).is_a?(Prism::CallNode) && call.receiver.equal?(parent)

      ASKS.include?(call.name) || (RUNS.include?(call.name) && call.arguments.nil? && called_on?(call.block))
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
