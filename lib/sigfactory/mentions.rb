# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "ruby_calls"

module Sigfactory
  # Where the texts of the app spell a name: each call, symbol, alias, word of
  # a string of code, and read of an instance variable, with the def and the
  # class around it. It is pure: the texts in, the places out. It knows Prism
  # and nothing of the checker, files, or Rails.
  #
  # Stored asks it who may run a method again and who else may read a
  # variable. A list of the ways to do so is never whole (an alias, a def in
  # a block, a string of code), so it goes by the places: one that is not
  # known to be harmless counts.
  class Mentions
    # What stands around a place: the class or module whose body the text
    # writes it in, whether that is a module, and the def, by its file and
    # offset, where the def stands in that body itself. A def in a block, on
    # one object, or in another def has no such owner, since the text does
    # not say on what objects it runs (loose).
    Around = Data.define(
      :owner, #: String?
      :module, #: bool
      :spot, #: [String, Integer]?
      :name, #: Symbol?
      :loose #: bool
    )

    # Calls that run a block, or a text, on another object.
    ELSEWHERE = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec eval].to_set.freeze #: Set[Symbol]

    # Calls that name an attribute or a method and run nothing.
    ATTRIBUTES = %i[attr attr_reader private protected public].to_set.freeze #: Set[Symbol]

    # Calls that make a method of the name they are given first.
    DEFINERS = %i[define_method define_singleton_method alias_method].to_set.freeze #: Set[Symbol]

    # Calls that take a method away from who may call it.
    HIDERS = %i[private protected private_class_method undef_method remove_method].to_set.freeze #: Set[Symbol]

    attr_reader :calls #: Hash[Symbol, Array[Around]] -- the places that call a name or spell it, but on a class of the app
    attr_reader :bare #: Hash[Symbol, Array[Around]] -- those that call it on self, with no argument
    attr_reader :reads #: Hash[Symbol, Array[Around]] -- the reads of an instance variable
    attr_reader :outside #: Set[Symbol] -- the names in the symbols and strings that stand in no def
    attr_reader :variables #: Set[Symbol] -- the instance variables that a symbol, a string, or a string of code spells
    attr_reader :coded #: Set[Symbol] -- the words of the strings of code
    attr_reader :made #: Set[Symbol] -- the methods that something else than a def in the body of a class makes
    attr_reader :hidden #: Hash[String, Set[Symbol]] -- what a class makes private or takes away by name
    attr_reader :above #: Hash[String, Set[String]] -- the last names of the superclasses of a class, by its own
    attr_reader :delegating #: Set[String] -- the classes that delegate to a name which the text does not write there

    attr_reader :modules #: Set[String] -- the modules that the texts open

    # @rbs @classes: Set[String]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @calls = Hash.new { |hash, key| hash[key] = [] }
      @bare = Hash.new { |hash, key| hash[key] = [] }
      @reads = Hash.new { |hash, key| hash[key] = [] }
      @outside = Set.new
      @variables = Set.new
      @coded = Set.new
      @made = Set.new
      @hidden = Hash.new { |hash, key| hash[key] = Set.new }
      @above = Hash.new { |hash, key| hash[key] = Set.new }
      @delegating = Set.new
      @modules = Set.new
      trees = texts.transform_values { Prism.parse(_1).value }
      @classes = Set.new
      trees.each_value { |tree| classes_in(tree) }
      top = Around.new(owner: nil, module: false, spot: nil, name: nil, loose: false)
      trees.each { |path, tree| walk(tree, path, top, true) }
    end

    # The classes of the app that are, or may be, below one of the given ones
    # or are one of them, by the last parts of their names.
    #: (Enumerable[String] owners) -> Set[String]
    def kin(owners)
      found = owners.to_set { last(_1) }
      loop do
        more = @above.select { |name, supers| !found.include?(name) && supers.intersect?(found) }.keys
        return found if more.empty?

        found.merge(more)
      end
    end

    #: (String name) -> String
    def last(name) = name[/\w+\z/].to_s

    # Whether a receiver is a class or a module that the app defines, which is
    # no object that keeps a parameter.
    #: (Prism::node? node) -> bool
    def a_class?(node) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && @classes.include?(node.name.to_s)

    private

    #: (Prism::node tree) -> void
    def classes_in(tree)
      queue = [tree] #: Array[Prism::node]
      while (node = queue.pop)
        case node
        when Prism::ClassNode
          @classes << node.name.to_s
          above = node.superclass
          @above[node.name.to_s] << last(above.slice) if above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)
        when Prism::ModuleNode then @classes << node.name.to_s
        end
        queue.concat(node.compact_child_nodes)
      end
    end

    # static says that the node stands in the body of a class itself, where a
    # def makes a method of that class.
    #: (Prism::node node, String path, Around around, bool static) -> void
    def walk(node, path, around, static)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        owner = name.start_with?("::") || around.owner.nil? ? name.delete_prefix("::") : "#{around.owner}::#{name}"
        @modules << owner if node.is_a?(Prism::ModuleNode)
        inside = Around.new(owner:, module: node.is_a?(Prism::ModuleNode), spot: nil, name: nil, loose: false)
        node.compact_child_nodes.each { walk(_1, path, _1.equal?(node.body) ? inside : around, true) }
        return
      when Prism::SingletonClassNode
        walk(node.expression, path, around, static)
        own = static && node.expression.is_a?(Prism::SelfNode)
        node.body&.compact_child_nodes&.each { walk(_1, path, own ? around : around.with(loose: true), own) }
        return
      when Prism::DefNode
        own = static && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && !around.owner.nil?
        @made << node.name unless own
        inside = around.with(spot: [path, node.location.start_offset], name: node.name, loose: !own)
        node.compact_child_nodes.each { walk(_1, path, inside, false) }
        return
      when Prism::InstanceVariableReadNode then @reads[node.name] << around
      when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then @reads[node.name] << around
      when Prism::AliasMethodNode then aliased(node)
      when Prism::SymbolNode then spell(node.unescaped, around)
      when Prism::AssocNode
        # The key of a hash names no method that someone runs by the name, as
        # `task report: :environment` shows. It may still be read as one.
        key = node.key
        if key.is_a?(Prism::SymbolNode)
          @calls[key.unescaped.scrub.to_sym] << around
          walk(node.value, path, around, static)
          return
        end
      when Prism::StringNode, Prism::InterpolatedStringNode then text(node, around)
      when Prism::UndefNode then node.names.each { |each| @hidden[last(around.owner.to_s)] << each.unescaped.scrub.to_sym if each.is_a?(Prism::SymbolNode) }
      when Prism::CallTargetNode then @calls[node.name] << around
      when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then [node.read_name, node.write_name].each { @calls[_1] << around }
      when Prism::CallNode
        call(node, around)
        return if ATTRIBUTES.include?(node.name) && node.receiver.nil? && !holds_def?(node)

        if ELSEWHERE.include?(node.name)
          node.compact_child_nodes.each { walk(_1, path, _1.is_a?(Prism::BlockNode) ? around.with(loose: true, spot: nil, name: nil) : around, false) }
          return
        end
      when Prism::BlockNode, Prism::LambdaNode then static = false
      end
      node.compact_child_nodes.each { walk(_1, path, around, static) }
    end

    # Whether an argument is a def, as in `private def total`.
    #: (Prism::CallNode node) -> bool
    def holds_def?(node) = (node.arguments&.arguments || []).any? { !_1.is_a?(Prism::SymbolNode) && !_1.is_a?(Prism::StringNode) }

    #: (Prism::CallNode node, Around around) -> void
    def call(node, around)
      receiver = node.receiver
      arguments = node.arguments&.arguments || [] #: Array[Prism::node]
      words = arguments.flat_map { |each| each.is_a?(Prism::ArrayNode) ? each.elements : [each] }.filter_map { |each| each.unescaped.scrub.to_sym if each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) }
      @made << words.fetch(0) if DEFINERS.include?(node.name) && !words.empty?
      @hidden[last(around.owner.to_s)].merge(words) if HIDERS.include?(node.name)
      @delegating << last(around.owner.to_s) if node.name.to_s.include?("deleg") && constant_in?(arguments)
      @calls[node.name] << around unless a_class?(receiver)
      @bare[node.name] << around if (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && arguments.empty?
    end

    # Whether an argument, or the value of a keyword, is no literal.
    #: (Array[Prism::node] arguments) -> bool
    def constant_in?(arguments)
      arguments.flat_map { |each| each.is_a?(Prism::KeywordHashNode) ? each.elements.map { |pair| pair.is_a?(Prism::AssocNode) ? pair.value : pair } : [each] }
               .any? { |each| [Prism::SymbolNode, Prism::StringNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode].none? { |kind| each.is_a?(kind) } && !words_alone?(each) }
    end

    # Whether a node is a list of words, or a splat of one.
    #: (Prism::node node) -> bool
    def words_alone?(node)
      node = node.expression if node.is_a?(Prism::SplatNode)
      node.is_a?(Prism::ArrayNode) && node.elements.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
    end

    #: (Prism::AliasMethodNode node) -> void
    def aliased(node)
      made = node.new_name
      @made << made.unescaped.scrub.to_sym if made.is_a?(Prism::SymbolNode)
    end

    # A symbol, or a string that may be a name.
    #: (String word, Around around) -> void
    def spell(word, around)
      word = word.scrub
      name = word.to_sym
      @variables << name if word.start_with?("@")
      @calls[name] << around
      @outside << name if around.spot.nil?
    end

    # A string that defines a method, or names a variable, is code to someone.
    # What `"#{@x}"` reads is a part of the code around it.
    #: (Prism::StringNode | Prism::InterpolatedStringNode node, Around around) -> void
    def text(node, around)
      spell(node.unescaped, around) if node.is_a?(Prism::StringNode)
      plain = (node.is_a?(Prism::StringNode) ? node.unescaped : node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : " " }.join).scrub
      code = plain.match?(/\bdef\b/)
      return unless code || plain.match?(/@[a-z_]/)

      (code && node.is_a?(Prism::InterpolatedStringNode) ? "#{plain} #{node.parts.map(&:slice).join.scrub}" : plain).scan(/@?[[:alpha:]_]\w*[?!]?/) do |word|
        word = word.to_s
        @variables << word.to_sym if word.start_with?("@")
        @coded << word.to_sym if code
      end
    end
  end
end
