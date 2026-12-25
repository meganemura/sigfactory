# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "class_named"
require_relative "names/elsewhere"
require_relative "names/ruby_calls"
require_relative "trees"

module Sigfactory
  # The copies in the app's texts (`leafable.dup`) that copy no class: of what
  # an association of the record around them gives, or of what a private method
  # of such a record takes where the texts show every call that hands it one.
  # ClassNamed asks, since a copy of a class takes another name.
  #
  # A name alone says nothing: a Struct has a member of any name, and
  # method_missing answers any. So the class around the copy counts, and the
  # caller says which ones hold the association.
  #
  # Pure: texts in, places out. It knows Prism and nothing of files, Rails,
  # or Steep.
  module ValueCopies
    # Where each copy that copies no class starts, by path. values has, for
    # each association, the full names of the classes that hold it and of the
    # modules that only such classes take. An object that runs a def of one of
    # those holds the association, wherever the call of the def stands. The
    # block says whether the booted app holds each method of a name as a
    # private one.
    # @rbs texts: Hash[String, String]
    # @rbs values: Hash[String, Set[String]]
    #: (Hash[String, String], Hash[String, Set[String]]) { (String) -> bool } -> Hash[String, Set[Integer]]
    def self.scan(texts, values)
      found = {} #: Hash[String, Set[Integer]]
      return found if values.empty?

      texts.each do |path, text|
        next unless ClassNamed::COPIES.any? { text.include?(_1) }

        owners = owners_in(text)
        own_copies(text, owners, values).each { (found[path] ||= Set.new) << _1 }
        taken_copies(text).each do |definition, index, offset|
          name = definition.name.to_s
          owner = owners.fetch(definition.location.start_offset, nil) or next
          held = values.select { |_, holders| holders.include?(owner) }.keys.to_set #: Set[String]
          next if held.empty?

          count = definition.parameters&.requireds&.size.to_i
          next if RubyCalls.may_run?(name, ["req"] * count) || !yield(name)

          # What is left of the name, once the calls that hand on such a value
          # are out, may hand it anything.
          left = texts.to_h { |at, each| [at, each.include?(name) ? without_calls(each, name, index, held, at == path ? definition.name_loc.start_offset : nil) : each] }
          next if Elsewhere.new(left).reason(name, [], built: false) { |given| !given.is_a?(Integer) || given == count }

          (found[path] ||= Set.new) << offset
        end
      end
      found
    end

    # The class or module that takes each def of a text, by where the def
    # starts: the defs in the body of a class or a module, or handed to a call
    # there as `private def` does. A def in a block may be another class's.
    # @rbs text: String
    #: (String) -> Hash[Integer, String]
    def self.owners_in(text)
      found = {} #: Hash[Integer, String]
      queue = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
      queue.each do |node, around|
        case node
        when Prism::ClassNode, Prism::ModuleNode
          written = node.constant_path.slice
          name = written.start_with?("::") || around.nil? ? written.delete_prefix("::") : "#{around}::#{written}"
          queue << [node.body, name] if node.body
        when Prism::DefNode then found[node.location.start_offset] = around if around && node.receiver.nil?
        when Prism::ProgramNode, Prism::StatementsNode, Prism::ArgumentsNode, Prism::CallNode
          node.compact_child_nodes.each { queue << [_1, around] }
        end
      end
      found
    end
    private_class_method :owners_in

    # Each copy of what an association gives, in a def of a class that holds it
    # and in no block, which may run on another object.
    # @rbs text: String
    # @rbs owners: Hash[Integer, String]
    # @rbs values: Hash[String, Set[String]]
    #: (String, Hash[Integer, String], Hash[String, Set[String]]) -> Array[Integer]
    def self.own_copies(text, owners, values)
      found = [] #: Array[Integer]
      queue = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
      queue.each do |node, owner|
        case node
        when Prism::DefNode then owner = owners.fetch(node.location.start_offset, nil)
        when Prism::BlockNode, Prism::LambdaNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then owner = nil
        when Prism::CallNode
          on = node.receiver
          if owner && ClassNamed::COPIES.include?(node.name.to_s) && on.is_a?(Prism::CallNode) && on.receiver.nil? && on.arguments.nil? && on.block.nil? &&
             values.fetch(on.name.to_s, nil)&.include?(owner)
            found << node.location.start_offset
          end
        end
        node.compact_child_nodes.each { queue << [_1, owner] }
      end
      found
    end
    private_class_method :own_copies

    # Each copy of a parameter that nothing in its def writes again: the def,
    # which takes no other kind of parameter, the place of the parameter, and
    # where the copy starts.
    # @rbs text: String
    #: (String) -> Array[[Prism::DefNode, Integer, Integer]]
    def self.taken_copies(text)
      found = [] #: Array[[Prism::DefNode, Integer, Integer]]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) && node.receiver.nil?

        parameters = node.parameters
        body = node.body
        next unless parameters && body && parameters.compact_child_nodes.all?(Prism::RequiredParameterNode)

        names = parameters.requireds.map { _1.is_a?(Prism::RequiredParameterNode) ? _1.name : nil }
        inside = [body] #: Array[Prism::Node]
        inside.each { |each| inside.concat(each.compact_child_nodes) }
        # A def, a parameter of a block, or a write may give the name another value.
        next if inside.any?(Prism::DefNode)

        written = inside.filter_map do |each|
          case each
          when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
               Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
               Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode then each.name
          end
        end
        inside.each do |each|
          next unless each.is_a?(Prism::CallNode) && ClassNamed::COPIES.include?(each.name.to_s)

          on = each.receiver
          index = on.is_a?(Prism::LocalVariableReadNode) && !written.include?(on.name) ? names.index(on.name) : nil
          found << [node, index, each.location.start_offset] if index
        end
      end
      found
    end
    private_class_method :taken_copies

    # A text without the name of a method where it is defined, and where a call
    # on self hands it a value at the place.
    # @rbs text: String
    # @rbs name: String
    # @rbs index: Integer
    # @rbs values: Set[String]
    # @rbs defined: Integer?
    #: (String, String, Integer, Set[String], Integer?) -> String
    def self.without_calls(text, name, index, values, defined)
      starts = [defined].compact
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name.to_s == name && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

        passed = node.arguments&.arguments || []
        given = passed[index]
        next if passed.any?(Prism::SplatNode) || !given.is_a?(Prism::CallNode)

        at = node.message_loc
        starts << at.start_offset if at && given.receiver.nil? && given.arguments.nil? && given.block.nil? && values.include?(given.name.to_s)
      end
      bytes = text.b
      starts.each { |start| bytes[start, name.bytesize] = "x" * name.bytesize }
      bytes.force_encoding(text.encoding)
    end
    private_class_method :without_calls
  end
end
