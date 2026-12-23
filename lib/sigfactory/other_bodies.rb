# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "outline"
require_relative "redefined"

module Sigfactory
  # Pure: the texts of a project and the definitions in them (Redefined) in,
  # the defs that a method of another body may answer for out, each with the
  # reason, where the text that brings the two together names neither class:
  #
  # - A module that code mixes in while it runs, as `kind.include(Extra)` in
  #   a def does. Its methods stand ahead of those that the class inherits,
  #   and any class may be in `kind`. The caller says which modules
  #   (ReplacedCalls#given). A module that the texts name only where they mix
  #   it into a class they name (`Crate.prepend(Extra)`) is Redefined's.
  # - A class or module opened again under another constant: after
  #   `Other = M`, a def in `module Other` is one of M. A def there counts
  #   for the class that the constant was given, and for any where the text
  #   does not say which one. A const_set under a computed name may give a
  #   class the name of any header.
  #
  # The name of the method decides, on either side of a class. It knows Prism
  # and nothing of Steep, files, or Rails.
  module OtherBodies
    # The calls that make a class of their own, which no other def is on.
    NEW = /\A(?:::)?(?:Class|Module|Struct|Data)\.(?:new|define)\b/ #: Regexp

    ANY = "*" #: String

    # The calls that mix the modules they are given into their receiver.
    MIXES = %i[include prepend extend].freeze #: Array[Symbol]

    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs mixed: Set[String]? -- the last names of the modules mixed in late, nil for any
    # @rbs modules: Set[String] -- the full names of the modules
    #: (Hash[String, String], Array[Redefined::Definition], Set[String]?, Set[String]) -> Hash[[String, Integer], String]
    def self.reasons(texts, definitions, mixed, modules)
      given, any = given(texts)
      placed = placed(texts, given.keys, any) #: Set[String]
      ahead = {} #: Hash[String, Array[[Redefined::Definition, Set[String]?, String]]]
      definitions.each do |each|
        owners = (each.owners || []).map { _1.delete_prefix("::") }
        why = nil #: String?
        on = nil #: Set[String]?
        if each.singleton != true && owners.any? { |owner| modules.include?(owner) && (mixed.nil? || mixed.include?(last(owner))) && !placed.include?(last(owner)) }
          why = "in a module that code mixes in while it runs"
        elsif (name = owners.find { |owner| owner.split("::").any? { given.key?(_1) } })
          why = "under another name of its class"
          # A namespace under another name has each class in it under one.
          on = given.fetch(last(name), Set[ANY])
        elsif any && !owners.empty?
          why = "under a name that a const_set computes"
          on = any
        end
        next unless why

        (each.names || []).each { |name| (ahead[name] ||= []) << [each, on, why] if name.is_a?(String) }
      end
      return {} if ahead.empty?

      found = {} #: Hash[[String, Integer], String]
      definitions.each do |mine|
        next unless mine.def && (name = mine.names&.first).is_a?(String)

        owners = (mine.owners || []).to_set { _1.delete_prefix("::") }
        other, _, why = (ahead[name] || []).find do |each, on, _|
          (each.owners || []).none? { owners.include?(_1.delete_prefix("::")) } && (on.nil? || on.include?(ANY) || owners.any? { on.include?(last(_1)) })
        end
        found[[mine.path, mine.line]] ||= "#{other.label} at #{other.path}:#{other.line}, #{why}, may answer for it" if other
      end
      found
    end

    # The last names of the modules that the texts read only to mix them into
    # a class that stands there: one written before the call, by a name that
    # no text gives another class, or the one whose body holds the call. The
    # call is a statement of that body, or of the top of a text: one in a def
    # runs after the signatures are read.
    # @rbs texts: Hash[String, String]
    # @rbs renamed: Array[String]
    # @rbs any: Set[String]?
    #: (Hash[String, String], Array[String], Set[String]?) -> Set[String]
    def self.placed(texts, renamed, any)
      found = Set.new #: Set[String]
      elsewhere = Set.new #: Set[String]
      texts.each_value do |text|
        pending = [[Prism.parse(text).value, :top, false]] #: Array[[Prism::Node, Symbol?, bool]]
        while (row = pending.pop)
          node, place, mixed = row
          if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
            (mixed ? found : elsewhere) << node.name.to_s
          elsif node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            pending << [node.superclass, nil, false] if node.is_a?(Prism::ClassNode) && node.superclass
            pending << [node.body, :body, false] if node.body
            next
          end
          here = node.is_a?(Prism::CallNode) && MIXES.include?(node.name) && stands?(node.receiver, place, renamed, any)
          inside = node.is_a?(Prism::StatementsNode) || node.is_a?(Prism::ProgramNode) ? place : nil
          node.compact_child_nodes.each do |child|
            pending << [child, inside, node.is_a?(Prism::ArgumentsNode) ? mixed : here && child.is_a?(Prism::ArgumentsNode)]
          end
        end
      end
      found - elsewhere
    end

    # @rbs receiver: Prism::Node?
    # @rbs place: Symbol?
    # @rbs renamed: Array[String]
    # @rbs any: Set[String]?
    #: (Prism::Node?, Symbol?, Array[String], Set[String]?) -> bool
    def self.stands?(receiver, place, renamed, any)
      return false if place.nil?
      return place == :body if receiver.nil? || receiver.is_a?(Prism::SelfNode)

      any.nil? && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && !renamed.include?(receiver.name.to_s)
    end

    # The last names of the constants that a text gives a class, each with
    # the last names of what it may be given, or ANY, and what a const_set under a computed name gives
    # one: nil where no text holds such a call.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Hash[String, Set[String]], Set[String]?]
    def self.given(texts)
      found = {} #: Hash[String, Set[String]]
      any = nil #: Set[String]?
      texts.each_value do |text|
        next unless text.match?(/[A-Z]\w*\s*(?:\|\|)?=|const_set|[A-Z]\w*\s*,/)

        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode then give(found, node.name.to_s, node.value)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then give(found, node.target.name.to_s, node.value)
          when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found[node.name.to_s] = Set[ANY]
          when Prism::CallNode
            next unless node.name == :const_set || Outline.literal_name(node.arguments&.arguments&.first) == "const_set"

            name, value = (node.arguments&.arguments || []).last(2)
            next if value.nil?

            if (written = Outline.literal_name(name)) then give(found, written, value)
            elsif (held = held(value)) then any = (any || Set.new) | held
            end
          end
        end
      end
      [found, any]
    end

    # @rbs found: Hash[String, Set[String]]
    # @rbs name: String
    # @rbs value: Prism::Node
    #: (Hash[String, Set[String]], String, Prism::Node) -> void
    def self.give(found, name, value)
      held = held(value) or return

      found[name] = found.fetch(name, Set.new) | held
    end

    # The last name of the constant that a value names, ANY for a value
    # that may be any class, and nil for one that is none of the project's.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> Set[String]?
    def self.held(value)
      return Set[value.name.to_s] if value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode)

      Set[ANY] if value.is_a?(Prism::LocalVariableReadNode) || value.is_a?(Prism::InstanceVariableReadNode) || (value.is_a?(Prism::CallNode) && !value.slice.match?(NEW))
    end

    # @rbs name: String
    #: (String) -> String
    def self.last(name) = name.split("::").last.to_s

    private_class_method :given, :placed, :stands?, :give, :held, :last
  end
end
