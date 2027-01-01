# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "../trees"

module Sigfactory
  # An enum checks a string on assignment but can keep that very string.
  # Its reader and the pairs kept for dirty tracking can expose it again.
  # Follow direct reads and local aliases in either direction within a method.
  # A computed name or a value passed through another method can escape this walk.
  module MutableEnums
    KEY = "mutable enum " #: String
    WRITES = %i[replace clear concat << prepend insert setbyte []= append_as_bytes].freeze #: Array[Symbol]

    #: (Hash[String, String], Array[Facts::Model]) -> Hash[String, String]
    def self.found(texts, models)
      names = models.flat_map { |model| model.enums.map(&:attribute) }.uniq
      found = {} #: Hash[String, String]
      return found if names.empty?

      texts.each do |path, text|
        next unless names.any? { text.include?(_1) }

        tree = Trees.of(text).value
        parts = [tree, *Trees.nodes(tree).select { _1.is_a?(Prism::DefNode) }]
        parts.each do |part|
          nodes = part.compact_child_nodes
          nodes.each { nodes.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::DefNode) }
          collect(nodes, names, path, found)
        end
      end
      found
    end

    #: (Array[Prism::Node], Array[String], String, Hash[String, String]) -> void
    def self.collect(nodes, names, path, found)
      calls = nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }
      writes = calls.select { WRITES.include?(_1.name) || _1.name.end_with?("!") }
      return if writes.empty?

      names.each do |name|
        reads = [name, "#{name}_change", "#{name}_change_to_be_saved", "#{name}_previous_change", "saved_change_to_#{name}"]
        held = Set.new #: Set[Symbol]
        calls.each do |call|
          value = call.arguments&.arguments&.first
          if call.name == :[]= && key?(value, name)
            value = call.arguments&.arguments&.last
          elsif call.name.to_s != "#{name}="
            next
          end
          held << value.name if value.is_a?(Prism::LocalVariableReadNode)
        end
        calls.each do |call|
          next unless %i[new build create create! update update! assign_attributes attributes=].include?(call.name)

          options = call.arguments&.arguments&.last
          next unless options.is_a?(Prism::KeywordHashNode) || options.is_a?(Prism::HashNode)

          options.elements.each do |node|
            next unless node.is_a?(Prism::AssocNode) && key?(node.key, name)

            value = node.value
            held << value.name if value.is_a?(Prism::LocalVariableReadNode)
          end
        end
        loop do
          before = held.size
          nodes.each do |write|
            next unless write.is_a?(Prism::LocalVariableWriteNode)

            held << write.name if exposes?(write.value, reads, held)
            value = write.value
            held << value.name if held.include?(write.name) && value.is_a?(Prism::LocalVariableReadNode)
          end
          break if held.size == before
        end
        found[KEY + name] ||= path if writes.any? { exposes?(_1.receiver, reads, held) }
      end
    end

    #: (Prism::Node?, String) -> bool
    def self.key?(node, name)
      (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == name
    end

    #: (Prism::Node?, Array[String], Set[Symbol]) -> bool
    def self.exposes?(node, reads, held)
      case node
      when Prism::LocalVariableReadNode then held.include?(node.name)
      when Prism::CallNode
        return true if reads.include?(node.name.to_s)

        column = reads.fetch(0)
        if %i[[] fetch read_attribute _read_attribute pick].include?(node.name)
          return true if key?(node.arguments&.arguments&.first, column)
        end
        return false unless %i[first last [] fetch at itself].include?(node.name)

        source = node.receiver
        # A slice of the label is a copy. A slot of a change pair can
        # still be the string that the record holds.
        return false if source.is_a?(Prism::CallNode) && source.name.to_s == column && node.name != :itself

        # Changing the array itself does not change a string inside it.
        if source.is_a?(Prism::CallNode) && source.name == :pluck && node.name != :itself
          return key?(source.arguments&.arguments&.first, column)
        end
        exposes?(source, reads, held)
      else false
      end
    end
  end
end
