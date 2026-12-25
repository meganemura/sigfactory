# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../interfaces"
require_relative "../trees"

module Sigfactory
  # Says what a method needs of the value it is given, where the checker
  # refuses a call against what Interfaces wrote for a parameter: its own
  # words name an interface, which no one wrote, or a class with no word of
  # who takes it, or say that no overload fits. It is pure:
  # a diagnostic, the text of its file, and the decisions in, the diagnostic
  # in the words of the method out, or as it came where the text does not
  # show which method that is. It says what the method needs and never why
  # the checker refused the call, so it holds for a call that is refused for
  # another reason too. It knows no file and no checker.
  class Needed
    # The kind of such a diagnostic. Baseline shelves none that has one.
    KIND = "needs" #: String

    # The receiver of a call that no overload takes, as the checker prints it.
    RECEIVER = /\ACannot find compatible overloading of method `.+?` of type `(.+)`/ #: Regexp

    INTERFACE = /::#{Interfaces::NAMESPACE}::(#{Interfaces::PREFIX}\w+)/ #: Regexp

    # @rbs @decisions: Hash[String, Array[Interfaces::Decision]]
    # @rbs @names: Hash[Array[String], String]
    # @rbs @taken: bool

    # @rbs decisions: Array[Interfaces::Decision]
    # @rbs held: Hash[Array[String], String] -- see Interfaces.names
    #: (Array[Interfaces::Decision], ?Hash[Array[String], String]) -> void
    def initialize(decisions, held = {})
      @names = Interfaces.names(decisions, held)
      @taken = decisions.any? { |each| [each.asks, *each.given.map(&:asks)].any? { Interfaces.taken(_1).any? } }
      # Where one truth of a flag takes any value, it asks nothing.
      told = decisions.reject { _1.asks.empty? || Interfaces.top?(_1) }.map { |each| each.with(given: each.given.map { |given| given.asks.include?(Interfaces::TOP) ? given.with(asks: []) : given }) }
      @decisions = told.group_by { _1.method == "initialize" ? "new" : _1.method.delete_prefix("self.") }
    end

    # @rbs diagnostic: Diagnostic
    # @rbs &text: () -> String?
    #: (Diagnostic) { () -> String? } -> Diagnostic
    def rewrite(diagnostic, &text)
      if (refused = diagnostic.message.match(Interfaces::REFUSED)) && (refused[2].to_s.match?(INTERFACE) || @taken)
        found = calls(diagnostic, text.call).flat_map { @decisions.fetch(_1, []) }.uniq.select { wants?(_1, refused[2].to_s) }
        decision = found.first if found.one?
        return diagnostic unless decision

        said(diagnostic, "Cannot pass `#{Diagnosis.plain(refused[1].to_s)}` as `#{decision.parameter}`: #{method(decision)} needs #{needs(decision)}", decision)
      elsif (name = diagnostic.message[Interfaces::UNFIT, 1])
        type = diagnostic.message[RECEIVER, 1].to_s
        decisions = @decisions.fetch(name, []).select { on?(_1, type) }
        return diagnostic if decisions.empty?

        said(diagnostic, "#{method(decisions.fetch(0))} takes no such call: #{decisions.map { "`#{_1.parameter}` has to be #{needs(_1)}" }.join("; ")}", decisions.fetch(0))
      else diagnostic
      end
    end

    private

    # @rbs diagnostic: Diagnostic
    # @rbs message: String
    # @rbs decision: Interfaces::Decision
    #: (Diagnostic, String, Interfaces::Decision) -> Diagnostic
    def said(diagnostic, message, decision) = diagnostic.with(message:, kind: KIND, name: decision.parameter)

    # Whether a receiver of the type surely has the method from the class of
    # the decision. A class below it may have a method of its own, and the
    # line does not say, so only the class itself counts.
    # @rbs decision: Interfaces::Decision
    # @rbs type: String
    #: (Interfaces::Decision, String) -> bool
    def on?(decision, type)
      single = decision.method == "initialize" || decision.method.start_with?("self.")
      return type == "singleton(#{decision.owner})" if single

      type.delete_prefix("(").delete_suffix(")").split(" & ").first == decision.owner && !type.include?(" | ")
    end

    # @rbs decision: Interfaces::Decision
    # @rbs type: String -- of the parameter, as the checker prints it
    #: (Interfaces::Decision, String) -> bool
    def wants?(decision, type)
      [decision.asks, *decision.given.map(&:asks)].any? { !_1.empty? && type.match?(Interfaces.mark(_1, @names)) }
    end

    # @rbs decision: Interfaces::Decision
    #: (Interfaces::Decision) -> String
    def method(decision)
      single = decision.method.start_with?("self.")
      "`#{decision.owner.delete_prefix("::")}#{single ? "." : "#"}#{decision.method.delete_prefix("self.")}`"
    end

    # What a value has to answer: what every way asks, and then what one
    # truth of a flag asks for beside it.
    # @rbs decision: Interfaces::Decision
    #: (Interfaces::Decision) -> String
    def needs(decision)
      every = decision.given.empty? ? decision.asks : decision.given.map(&:asks).reduce(:&) || []
      classes = Interfaces.taken(every)
      methods = every - classes
      parts = methods.empty? ? [] : ["answers #{listed(methods)}"] #: Array[String]
      decision.given.each do |given|
        more = given.asks - every
        next if more.empty?

        own = Interfaces.taken(more)
        answers = more - own
        said = own.empty? ? [] : ["is #{of(own)}"] #: Array[String]
        # The first word of the list stands for the ones after it.
        said << "#{"answers " if parts.empty? || parts.last.to_s.start_with?("is ") || own.any?}#{listed(answers)}#{" too" unless methods.empty?}" unless answers.empty?
        parts << "#{said.join(" and ")} when `#{given.flag}` is #{given.truth == "true" ? "true" : "false or nil"}"
      end
      ["a value", (of(classes) unless classes.empty?), ("that #{parts.join(", and ")}" unless parts.empty?)].compact.join(" ")
    end

    # @rbs classes: Array[String]
    #: (Array[String]) -> String
    def of(classes)
      types, classes = classes.partition { Interfaces.wanted?(_1) }
      [("of class #{listed(classes.map { _1.delete_prefix("::") })}" unless classes.empty?),
       ("of type #{listed(types.map { Diagnosis.plain(_1.delete_prefix(Needs::WANTED)) })}" unless types.empty?)].compact.join(" and ")
    end

    # @rbs names: Array[String]
    #: (Array[String]) -> String
    def listed(names)
      quoted = names.map { "`#{_1}`" }
      quoted.size < 3 ? quoted.join(" and ") : "#{quoted[0...-1].to_a.join(", ")}, and #{quoted.last}"
    end

    # The names of the calls that take the value at the diagnostic's place
    # as an argument of their own.
    # @rbs diagnostic: Diagnostic
    # @rbs text: String?
    #: (Diagnostic, String?) -> Array[String]
    def calls(diagnostic, text)
      return [] if text.nil?

      place = [diagnostic.line, diagnostic.column]
      queue = [Trees.parse(text).value] #: Array[Prism::node]
      found = [] #: Array[String]
      while (node = queue.pop)
        if node.is_a?(Prism::CallNode)
          given = node.arguments&.arguments || [] #: Array[Prism::node]
          values = given.flat_map { |each| each.is_a?(Prism::KeywordHashNode) ? each.elements.flat_map { [_1, *_1.compact_child_nodes] } : [each] } #: Array[Prism::node]
          found << node.name.to_s if values.any? { [_1.location.start_line, _1.location.start_character_column] == place }
        end
        queue.concat(node.compact_child_nodes)
      end
      found.uniq
    end
  end
end
