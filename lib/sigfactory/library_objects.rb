# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "self_arguments"

module Sigfactory
  # The calls of `new` written on a class of a library that the checker holds
  # untyped, as Jbuilder's handler writes `JbuilderTemplate.new(self)` at the
  # head of each template. Such a call builds an object of the library's class
  # and runs no initialize of the app, so what it passes says nothing of the
  # parameters of one. It is pure: the names of such classes, which the booted
  # app gives, and the app's texts in, the class that each call builds out. It
  # knows Prism and nothing of the checker or files.
  #
  # A name counts only where the texts leave it alone: none writes a constant
  # of the name, or one by a name that it computes, and none that speaks of the
  # class defines a `new`.
  module LibraryObjects
    # What writes a constant, or answers for one, by a name that need not
    # stand in the text as a constant.
    WRITERS = /\b(?:const_set|remove_const|const_missing|stub_const|autoload)\b/ #: Regexp

    # @rbs names: Array[String] -- classes of libraries, as the booted app holds them
    # @rbs texts: Hash[String, String] -- the texts that the checker reads
    # @rbs others: Hash[String, String] -- the app's other texts
    #: (Array[String], Hash[String, String], Hash[String, String]) -> Hash[[String, Integer], String]
    def self.built(names, texts, others)
      return {} if names.empty? || [texts, others].any? { |all| all.each_value.any? { _1.b.match?(WRITERS) } }

      kept = names.select { |name| [texts, others].all? { |all| all.each_value.none? { changes?(_1.b, name) } } }
      kept.empty? ? {} : texts.reduce({}) { |found, (path, text)| found.merge(calls(path, text, kept)) }
    end

    # Whether a text may give the name another class, or the class another
    # `new`, by a def or by a module that goes into the class itself.
    # @rbs text: String
    # @rbs name: String
    #: (String, String) -> bool
    def self.changes?(text, name)
      last = Regexp.escape(name.split("::").fetch(-1))
      return false unless text.match?(/\b#{last}\b/)

      text.match?(/\b#{last}\s*(?:,|(?:\|\||&&)?=(?![=~>]))/) || text.match?(/\bdef\s+(?:\w+\s*\.\s*)?new\b|:new\b|["']new["']|\bextend\b|singleton_class/)
    end
    private_class_method :changes?

    # The lines of a text where each `new` on a constant is one on a class of
    # these.
    # @rbs path: String
    # @rbs text: String
    # @rbs names: Array[String]
    #: (String, String, Array[String]) -> Hash[[String, Integer], String]
    def self.calls(path, text, names)
      return {} unless names.any? { text.include?(_1.split("::").fetch(-1)) }

      found = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[Integer, Set[String?]]
      queue = [Prism.parse(text).value] #: Array[Prism::node]
      while (node = queue.pop)
        if node.is_a?(Prism::CallNode) && node.name == :new && (constant = node.receiver) && (constant.is_a?(Prism::ConstantReadNode) || constant.is_a?(Prism::ConstantPathNode))
          written = constant.slice.delete_prefix("::")
          [node.location.start_line, node.message_loc&.start_line].compact.uniq.each { found[_1] << (names.include?(written) ? written : nil) }
        end
        queue.concat(node.compact_child_nodes)
      end
      found.filter_map { |line, all| [[path, line], "singleton(::#{all.first})"] if all.one? && all.first }.to_h
    end
    private_class_method :calls

    # The call with the class that it builds, where it is one of those found.
    # @rbs call: Parameters::Call
    # @rbs built: Hash[[String, Integer], String]
    #: (Parameters::Call, Hash[[String, Integer], String]) -> Parameters::Call
    def self.building(call, built)
      type = built[[call.path, call.line]]
      type && call.name == "new" && call.receiver == "const" && call.kind != "typed" ? call.with(receiver_type: type) : call
    end
  end
end
