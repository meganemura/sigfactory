# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "results"

module Sigfactory
  # The class of the `self` that a method passes on, as `Ledger.note(self)`
  # does in a method of Order. The checker says `self` there, which names the
  # caller's own object and is no type for the parameter it goes to. In a def
  # of a class that object is one of the class, or of a class below it.
  #
  # It is pure: the defs of the app's methods in, and for each file, line, and
  # method name the class that `self` is in every call of the name there, out,
  # with the iterators whose blocks stand around it. In a module's def, in a
  # def or a block that may run on another object, and outside of a def, it
  # says nothing.
  #
  # An iterator's name alone does not show that the block keeps its self: a
  # builder that answers any name runs `xml.count { ... }` on itself. So the
  # class holds only where the checker says that each of those calls reached a
  # method of Ruby or Rails (kept).
  module SelfArguments
    # The classes and modules, by the first part of the name, whose methods
    # of an iterator's name run the block on the self it was written with.
    # What the app defines of such a name is not among the iterators.
    KEEPERS = %w[Array Hash Enumerable Enumerator Range Struct Set Dir IO File String Integer Float Numeric NilClass
                 Object Kernel ActiveRecord ActiveSupport ActiveModel ActionController].freeze #: Array[String]

    Passed = Data.define(
      :type, #: String
      :through #: Array[[Integer, String]]
    )

    # @rbs texts: Hash[String, String]
    # @rbs owners: Hash[[String, Integer], String] -- the type of self in a def of the app, by the def's file and where it starts
    # @rbs iterators: Array[String] -- the methods that run their block on the self around it
    #: (Hash[String, String], Hash[[String, Integer], String], Array[String]) -> Hash[[String, Integer, String], Passed?]
    def self.of(texts, owners, iterators)
      found = {} #: Hash[[String, Integer, String], Passed?]
      texts.each do |path, text|
        next unless text.include?("self")

        pending = [[Prism.parse(text).value, nil, true]] #: Array[[Prism::Node, Passed?, bool]]
        while (row = pending.pop)
          node, type, plain = row
          case node
          when Prism::DefNode
            # A def in a block belongs to whatever the block runs on.
            owner = (owners[[path, node.location.start_offset]] if plain)
            inside = (Passed.new(type: owner, through: []) if owner)
            # A default value runs on the self of the method, as the body does.
            [node.parameters, node.body].compact.each { pending << [_1, inside, false] }
            # The object of `def order.close` is named on the self outside.
            pending << [node.receiver, type, plain] if node.receiver
            next
          when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then type = nil
          when Prism::LambdaNode, Prism::BlockNode
            type = nil
            plain = false
          when Prism::CallNode
            key = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
            found[key] = found.key?(key) ? both(found[key], type) : type
            block = node.block
            if block.is_a?(Prism::BlockNode) && iterators.include?(node.name.to_s)
              within = (type.with(through: type.through | [[node.location.start_line, node.name.to_s]]) if type)
              block.compact_child_nodes.each { pending << [_1, within, false] }
              node.compact_child_nodes.each { |child| pending << [child, type, plain] unless child.equal?(block) }
              next
            end
          end
          node.compact_child_nodes.each { pending << [_1, type, plain] }
        end
      end
      found
    end

    # What two calls of one name on a line both say.
    # @rbs one: Passed?
    # @rbs other: Passed?
    #: (Passed?, Passed?) -> Passed?
    def self.both(one, other)
      one.with(through: one.through | other.through) if one && other && one.type == other.type
    end
    private_class_method :both

    # The iterators, by file, line, and name, that the checker's calls show to
    # be methods of Ruby or Rails, whoever else is called so on the line. own
    # are the app's classes: what one of them answers here is Rails', given to
    # it.
    # @rbs calls: Array[Parameters::Call]
    # @rbs iterators: Array[String]
    # @rbs own: Set[String] -- the first parts of the names of the app's classes
    #: (Array[Parameters::Call], Array[String], Set[String]) -> Set[[String, Integer, String]]
    def self.kept(calls, iterators, own)
      names = iterators.to_set
      found = Hash.new #: Hash[[String, Integer, String], Array[Parameters::Call]]
      calls.each { |call| (found[[call.path, call.line, call.name]] ||= []) << call if names.include?(call.name) }
      found.filter_map do |at, there|
        at if there.all? { |call| (reached = Parameters.answered(call.reached, call.name, call.receiver_type)).any? && call.kind == "typed" && reached.all? { keeper?(_1, own) } }
      end.to_set
    end

    # @rbs reached: String
    # @rbs own: Set[String]
    #: (String, Set[String]) -> bool
    def self.keeper?(reached, own)
      first = reached[/\A(?:::)?([A-Z]\w*)/, 1]
      !first.nil? && (KEEPERS.include?(first) || own.include?(first))
    end
    private_class_method :keeper?

    # The class of self at a call, where each iterator around it is kept.
    # @rbs passed: Passed?
    # @rbs path: String
    # @rbs kept: Set[[String, Integer, String]]
    #: (Passed?, String, Set[[String, Integer, String]]) -> String?
    def self.type(passed, path, kept)
      passed.type if passed && passed.through.all? { |line, name| kept.include?([path, line, name]) }
    end

    # The call with the class in the place of each `self` that it passes.
    # @rbs call: Parameters::Call
    # @rbs type: String?
    #: (Parameters::Call, String?) -> Parameters::Call
    def self.named(call, type)
      return call unless type

      call.with(arguments: call.arguments.map { |node, given| [node, in_place(given, type)] }, keywords: call.keywords.transform_values { in_place(_1, type) })
    end

    # @rbs given: String
    # @rbs type: String
    #: (String, String) -> String
    def self.in_place(given, type)
      arms = Results.arms(given)
      arms.include?("self") ? Results.union(arms.map { _1 == "self" ? type : _1 }) : given
    end
    private_class_method :in_place
  end
end
