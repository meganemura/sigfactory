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
  # method name the class that `self` is in every call of the name there, out.
  # In a module's def, in a def or a block that may run on another object, and
  # outside of a def, it says nothing.
  module SelfArguments
    # @rbs texts: Hash[String, String]
    # @rbs owners: Hash[[String, Integer], String] -- the type of self in a def of the app, by the def's file and where it starts
    # @rbs iterators: Array[String] -- the methods that run their block on the self around it
    #: (Hash[String, String], Hash[[String, Integer], String], Array[String]) -> Hash[[String, Integer, String], String?]
    def self.of(texts, owners, iterators)
      found = {} #: Hash[[String, Integer, String], String?]
      texts.each do |path, text|
        next unless text.include?("self")

        pending = [[Prism.parse(text).value, nil, true]] #: Array[[Prism::Node, String?, bool]]
        while (row = pending.pop)
          node, type, plain = row
          case node
          when Prism::DefNode
            # A def in a block belongs to whatever the block runs on.
            type = (owners[[path, node.location.start_offset]] if plain)
            pending << [node.body, type, false] if node.body
            next
          when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then type = nil
          when Prism::LambdaNode, Prism::BlockNode
            type = nil
            plain = false
          when Prism::CallNode
            key = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
            found[key] = found.key?(key) && found[key] != type ? nil : type
            block = node.block
            if block.is_a?(Prism::BlockNode) && iterators.include?(node.name.to_s)
              block.compact_child_nodes.each { pending << [_1, type, false] }
              node.compact_child_nodes.each { |child| pending << [child, type, plain] unless child.equal?(block) }
              next
            end
          end
          node.compact_child_nodes.each { pending << [_1, type, plain] }
        end
      end
      found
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
