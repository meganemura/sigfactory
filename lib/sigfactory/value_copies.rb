# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "class_named"
require_relative "elsewhere"
require_relative "ruby_calls"

module Sigfactory
  # The copies in the app's texts (`leafable.dup`) that copy no class,
  # because the copied value is what a private method takes and the texts show
  # every call that hands it one. ClassNamed asks, since a copy of a class
  # takes another name.
  #
  # Pure: texts in, places out. It knows Prism and nothing of files, Rails,
  # or Steep.
  module ValueCopies
    # The copies of what a private method takes (`leafable.dup`), where every
    # way into the method hands it what a method of values gives, so that no
    # class comes in: by path, where each copy starts. The block says whether
    # the booted app holds each method of a name as a private one.
    # @rbs texts: Hash[String, String]
    # @rbs values: Set[String]
    #: (Hash[String, String], Set[String]) { (String) -> bool } -> Hash[String, Set[Integer]]
    def self.scan(texts, values)
      found = {} #: Hash[String, Set[Integer]]
      return found if values.empty?

      texts.each do |path, text|
        next unless ClassNamed::COPIES.any? { text.include?(_1) }

        taken_copies(text).each do |definition, index, offset|
          name = definition.name.to_s
          count = definition.parameters&.requireds&.size.to_i
          next if RubyCalls.may_run?(name, ["req"] * count) || !yield(name)

          # What is left of the name, once the calls that hand on such a value
          # are out, may hand it anything.
          left = texts.to_h { |at, each| [at, each.include?(name) ? without_calls(each, name, index, values, at == path ? definition.name_loc.start_offset : nil) : each] }
          next if Elsewhere.new(left).reason(name, [], built: false) { |given| !given.is_a?(Integer) || given == count }

          (found[path] ||= Set.new) << offset
        end
      end
      found
    end

    # Each copy of a parameter that nothing in its def writes again: the def,
    # which takes no other kind of parameter, the place of the parameter, and
    # where the copy starts.
    # @rbs text: String
    #: (String) -> Array[[Prism::DefNode, Integer, Integer]]
    def self.taken_copies(text)
      found = [] #: Array[[Prism::DefNode, Integer, Integer]]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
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
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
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
