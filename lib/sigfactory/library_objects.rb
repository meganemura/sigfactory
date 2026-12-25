# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "self_arguments"
require_relative "trees"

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
  # class defines a `new`. A constant that no text gives, as
  # `RuboCop::RakeTask`, is a library's too, whether the booted app holds it or
  # not. `Struct.new(:terms).new(1)` builds an object of a class made there.
  module LibraryObjects
    # What writes a constant, or answers for one, by a name that need not
    # stand in the text as a constant.
    WRITERS = /\b(?:const_set|remove_const|const_missing|stub_const|autoload)\b/ #: Regexp

    # Those of them that take the name of the constant as an argument.
    NAMED = %w[const_set remove_const stub_const autoload].freeze #: Array[String]

    # The classes of Ruby's own whose `new` gives a new class.
    MAKERS = %w[Struct].freeze #: Array[String]

    # What a text that is no Ruby, or a string, gives a constant: a class or a
    # module, or a value. The parse says it of Ruby (given).
    GIVEN = /\b(?:class|module)\s+((?:::)?[A-Z]\w*(?:::[A-Z]\w*)*)|\b([A-Z]\w*)\s*(?:,|(?:\|\||&&)?=(?![=~>]))/ #: Regexp

    # @rbs names: Array[String] -- classes of libraries, as the booted app holds them
    # @rbs texts: Hash[String, String] -- the texts that the checker reads
    # @rbs others: Hash[String, String] -- the app's other texts
    #: (Array[String], Hash[String, String], Hash[String, String]) -> Hash[[String, Integer], String]
    def self.built(names, texts, others)
      all = [texts, others].flat_map(&:to_a)
      written = all.filter_map { |path, text| named(path, text) if text.b.match?(WRITERS) }
      return {} if written.any?(&:empty?)

      owned = written.reduce(Set.new) { _1 | _2 } #: Set[String]
      all.each { |_, text| owned.merge(given(text).fetch(1)) }
      kept = (names + MAKERS).select { |name| !owned.include?(name.split("::").fetch(-1)) && all.none? { |_, text| changes?(text.b, name) } }
      all.each { |_, text| owned.merge(given(text).fetch(0)) }
      known = {} #: Hash[String, bool]
      texts.flat_map do |path, text|
        found = calls(path, text) do |name|
          next true if kept.include?(name)

          known.fetch(name) do
            ends = name.split("::").values_at(0, -1).map(&:to_s)
            known[name] = ends.none? { owned.include?(_1) } && all.none? { |_, each| changes?(each.b, name) }
          end
        end
        found.to_a
      end.to_h
    end

    # The last parts of the names that the texts give a value and no class, as
    # `Failure = StandardError` does. nil where one is computed.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.values(texts)
      found = computed(texts) or return
      texts.each_value { |text| found.merge(given(text).fetch(1)) }
      found
    end

    # The names that a text gives a class or a module, each part of them, and
    # those that it gives a value, by an assignment of any form: a target may
    # stand in a list, in a list of one, or in a `for`. A string may be code
    # that runs, so what it says counts too, with its escapes read.
    # @rbs text: String
    #: (String) -> [Set[String], Set[String]]
    def self.given(text)
      found = [Set.new, Set.new] #: [Set[String], Set[String]]
      scanned(text.b, found)
      return found unless text.valid_encoding? && text.match?(/[A-Z\\]/)

      queue = [Trees.of(text).value] #: Array[Prism::node]
      while (node = queue.pop)
        named = written(node)
        found.fetch(1) << named if named
        code = coded(node)
        if code&.match?(/[A-Z]/)
          scanned(code, found)
          queue << Trees.parse(code).value if code.match?(/[=,]|\bfor\b/)
        end
        found.fetch(0).merge(node.constant_path.slice.split("::")) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        queue.concat(node.compact_child_nodes)
      end
      found
    end
    private_class_method :given

    # @rbs text: String
    # @rbs found: [Set[String], Set[String]]
    #: (String, [Set[String], Set[String]]) -> void
    def self.scanned(text, found)
      text.scan(GIVEN) do |given, value|
        found.fetch(0).merge(given.to_s.split("::"))
        found.fetch(1).merge([value].compact)
      end
    end
    private_class_method :scanned

    # The last part of the constant that a node writes.
    # @rbs node: Prism::node
    #: (Prism::node) -> String?
    def self.written(node)
      case node
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then node.name.to_s
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then node.target.name.to_s
      end
    end
    private_class_method :written

    # The text of a string, whole where literals stand side by side.
    # @rbs node: Prism::node
    #: (Prism::node) -> String?
    def self.coded(node)
      case node
      when Prism::StringNode then node.unescaped.b
      when Prism::InterpolatedStringNode then node.parts.map { |part| part.is_a?(Prism::StringNode) ? part.unescaped.b : " " }.join
      end
    end
    private_class_method :coded

    # The last parts of the names that the texts give to `const_set` and its
    # like. nil where one is computed.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.computed(texts)
      written = texts.filter_map { |path, text| named(path, text) if text.b.match?(WRITERS) }
      return if written.any?(&:empty?)

      found = Set.new #: Set[String]
      written.each { found.merge(_1) }
      found
    end

    # The constants that a text writes by a name that it spells. Empty where
    # one stands in no plain sight.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Set[String]
    def self.named(path, text)
      # A lock file of another language says autoload, and Ruby runs none.
      return Set["autoload"] if path.end_with?(".lock", ".json", ".md", ".css", ".js")

      parsed = Trees.of(text)
      return Set.new unless parsed.success?

      found = Set.new #: Set[String]
      seen = 0
      queue = [parsed.value] #: Array[Prism::node]
      while (node = queue.pop)
        if node.is_a?(Prism::CallNode) && (rest = asked(node))
          # `stub_const(Cart, :LIMIT, 1)` has the name second.
          name = rest.first(2).find { spelled(_1) } or return Set.new
          found << spelled(name).to_s.split("::").last.to_s
          seen += 1
        end
        queue.concat(node.compact_child_nodes)
      end
      plain = text.dup
      parsed.comments.sort_by { -_1.location.start_offset }.each { |each| plain = plain.byteslice(0, each.location.start_offset).to_s + plain.byteslice(each.location.end_offset..).to_s }
      seen == plain.b.scan(WRITERS).size ? found : Set.new
    end
    private_class_method :named

    # The arguments of a call that writes a constant by name, itself or by a
    # send of its name, nil for another call.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::node]?
    def self.asked(node)
      given = node.arguments&.arguments || [] #: Array[Prism::node]
      return given if NAMED.include?(node.name.to_s)

      first = given.first
      given.drop(1) if %i[send __send__ public_send].include?(node.name) && first && NAMED.include?(spelled(first))
    end
    private_class_method :asked

    # @rbs node: Prism::node
    #: (Prism::node) -> String?
    def self.spelled(node) = (node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode))
    private_class_method :spelled

    # Whether a text may give the class another `new`, by a def or by a module
    # that goes into the class itself.
    # @rbs text: String
    # @rbs name: String
    #: (String, String) -> bool
    def self.changes?(text, name)
      last = Regexp.escape(name.split("::").fetch(-1))
      return false unless text.match?(/\b#{last}\b/)

      text.match?(/\bdef\s+(?:\w+\s*\.\s*)?new\b|:new\b|["']new["']|\bextend\b|singleton_class/)
    end
    private_class_method :changes?

    # The lines of a text where each `new` on a constant, or on what a `new`
    # gives, is one on a class of a library.
    # @rbs path: String
    # @rbs text: String
    # @rbs &library: (String) -> bool
    #: (String, String) { (String) -> bool } -> Hash[[String, Integer], String]
    def self.calls(path, text, &library)
      return {} unless text.include?("new")

      found = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[Integer, Set[String?]]
      queue = [Trees.of(text).value] #: Array[Prism::node]
      while (node = queue.pop)
        if node.is_a?(Prism::CallNode) && node.name == :new
          name = class_of(node.receiver)
          [node.location.start_line, node.message_loc&.start_line].compact.uniq.each { found[_1] << (name if name && library.call(name)) }
        end
        queue.concat(node.compact_child_nodes)
      end
      found.filter_map { |line, all| [[path, line], "singleton(::#{all.first})"] if all.one? && all.first }.to_h
    end
    private_class_method :calls

    # The class that a `new` on the value builds one of, or one below, as far
    # as the text says: a constant's, or one that `Struct.new` makes there.
    # @rbs node: Prism::node?
    #: (Prism::node?) -> String?
    def self.class_of(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.slice.delete_prefix("::")
      when Prism::CallNode
        made = node.receiver
        made.slice.delete_prefix("::") if node.name == :new && made && MAKERS.include?(made.slice.delete_prefix("::"))
      end
    end
    private_class_method :class_of

    # The call with the class that it builds, where it is one of those found.
    # @rbs call: Parameters::Call
    # @rbs built: Hash[[String, Integer], String]
    #: (Parameters::Call, Hash[[String, Integer], String]) -> Parameters::Call
    def self.building(call, built)
      type = built[[call.path, call.line]]
      type && call.name == "new" && call.kind != "typed" ? call.with(receiver: "const", receiver_type: type) : call
    end
  end
end
