# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Whether a def that stands in front of a library's method hands on what it
  # was given and leaves the arguments of a job alone, as a gem that watches
  # jobs does:
  #
  #     def deserialize(job_data)
  #       super
  #       self.trace = job_data["trace"]
  #     end
  #
  # It calls `super` with no list of its own. It uses a parameter only to read
  # or write one entry under a key that is written out, or to ask a plain
  # question of it. And no word in it holds "argument" but the name of a
  # parameter, which each way to a job's arguments has: `arguments`,
  # `@arguments`, and `job_data["arguments"]`.
  # What the methods that it calls on self do is not read.
  #
  # A library may also read an entry under a constant (`keeps`), and keep the
  # parameter in a variable of the job, as a gem that measures the size of a
  # job's data does. That gives no more than the job gives itself: who holds
  # the job can call `arguments` on it.
  #
  # Unlike FirstSuper, it lets code run ahead of `super`.
  #
  # Knows Prism and nothing of Rails, files, or Steep: a text and the line a
  # def starts on in, a yes or no out.
  module HandsOn
    # @rbs text: String
    # @rbs name: String
    # @rbs line: Integer
    # @rbs keeps: bool
    #: (String, String, Integer, ?keeps: bool) -> bool
    def self.on?(text, name, line, keeps: false)
      result = Trees.parse(text)
      return false unless result.success?

      found = every(result.value).grep(Prism::DefNode).select { _1.name.to_s == name && _1.location.start_line == line }
      found.size == 1 && found.all? { hands_on?(_1, keeps) }
    end

    # Code in a string, or a local written by its name, is not seen.
    UNSEEN = %i[eval instance_eval class_eval module_eval binding].freeze #: Array[Symbol]

    # The calls on a parameter that take a key, and the ones that ask it
    # something and give nothing of it that code could change.
    KEYED = %i[[] []= fetch dig key? has_key? include? delete].freeze #: Array[Symbol]
    ASKED = %i[nil? present? blank? empty? any? size length to_s inspect is_a? frozen?].freeze #: Array[Symbol]

    # @rbs node: Prism::DefNode
    # @rbs keeps: bool
    #: (Prism::DefNode, bool) -> bool
    def self.hands_on?(node, keeps)
      parts = every(node)
      return false if parts.any? { _1.is_a?(Prism::SuperNode) || (_1.is_a?(Prism::CallNode) && UNSEEN.include?(_1.name)) }

      given = every(node.parameters).filter_map { _1.name if _1.respond_to?(:name) } #: Array[Symbol]
      words = node.slice.scan(/@*\w*argument\w*/i)
      return false unless (words - given.map(&:to_s)).empty? && parts.none? { _1.is_a?(Prism::CallNode) && _1.name.match?(/argument/i) }
      return false if parts.any? { |part| WRITES.any? { part.is_a?(_1) } && given.include?(part.name) }

      reads = parts.select { _1.is_a?(Prism::LocalVariableReadNode) && given.include?(_1.name) }
      plain = parts.grep(Prism::CallNode).select { plain?(_1, keeps) }.map(&:receiver)
      plain += parts.grep(Prism::StatementsNode).flat_map(&:body).grep(Prism::InstanceVariableWriteNode).map(&:value) if keeps
      reads.all? { |read| plain.any? { read.equal?(_1) } } && parts.any?(Prism::ForwardingSuperNode)
    end
    private_class_method :hands_on?

    # @rbs call: Prism::CallNode
    # @rbs keeps: bool
    #: (Prism::CallNode, bool) -> bool
    def self.plain?(call, keeps)
      return true if ASKED.include?(call.name) && call.block.nil?

      key = call.arguments&.arguments&.first
      return true if KEYED.include?(call.name) && (key.is_a?(Prism::StringNode) || key.is_a?(Prism::SymbolNode))

      keeps && %i[[] fetch key?].include?(call.name) && key.is_a?(Prism::ConstantReadNode)
    end
    private_class_method :plain?

    WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
              Prism::LocalVariableOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[untyped]
    def self.every(node)
      found = [node].compact #: Array[untyped]
      index = 0
      while (each = found[index])
        found.concat(each.compact_child_nodes)
        index += 1
      end
      found
    end
    private_class_method :every
  end
end
