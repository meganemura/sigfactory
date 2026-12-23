# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "interfaces"

module Sigfactory
  # Says what a method needs of the value it is given, where the checker
  # refuses a call against an interface of Interfaces: its own words name the
  # interface, which no one wrote, or say that no overload fits. It is pure:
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

    # @rbs decisions: Array[Interfaces::Decision]
    #: (Array[Interfaces::Decision]) -> void
    def initialize(decisions)
      @names = Interfaces.names(decisions)
      @decisions = decisions.reject { _1.asks.empty? }.group_by { _1.method == "initialize" ? "new" : _1.method.delete_prefix("self.") }
    end

    # @rbs diagnostic: Diagnostic
    # @rbs &text: () -> String?
    #: (Diagnostic) { () -> String? } -> Diagnostic
    def rewrite(diagnostic, &text)
      if (refused = diagnostic.message.match(Interfaces::REFUSED)) && (interface = refused[2].to_s[INTERFACE, 1])
        found = calls(diagnostic, text.call).flat_map { @decisions.fetch(_1, []) }.uniq.select { wants?(_1, interface) }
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
    # @rbs interface: String
    #: (Interfaces::Decision, String) -> bool
    def wants?(decision, interface) = [decision.asks, *decision.given.map(&:asks)].any? { @names[_1] == interface }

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
      more = decision.given.filter_map do |given|
        asks = given.asks - every
        "#{listed(asks)}#{" too" unless every.empty?} when `#{given.flag}` is #{given.truth == "true" ? "true" : "false or nil"}" unless asks.empty?
      end
      parts = [(listed(every) unless every.empty?), *more].compact
      "a value that answers #{parts.join(", and ")}"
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
      queue = [Prism.parse(text).value] #: Array[Prism::node]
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
