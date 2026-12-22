# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"

module Sigfactory
  # Which of the app's private methods and initializes a file that the
  # checker does not read may call: an initializer, a Rake task, a script,
  # or a template whose Ruby is not known. Such a call hands a parameter a
  # value that no call the checker answered with shows. It is pure: the
  # texts of those files in, the reason a method stays open out. It knows
  # Prism and no checker, no file, and no Rails.
  #
  # A text cannot say what a receiver is, so the name alone counts. A text
  # that calls a private method spells its name, whatever way it takes, and
  # one that builds an object spells its class. Where a call takes the name
  # or the class from a value, the text spells neither, and every method
  # that the call may reach stays open.
  class Elsewhere
    # A word that may name a method, a class, or a module.
    WORD = /[a-zA-Z_][a-zA-Z0-9_]*[?!]?/ #: Regexp

    # The calls that take the name of a method from a value, and the ones
    # among them that reach a public method alone, as `new` is.
    PUBLIC = %i[public_send public_method public_instance_method try try!].to_set.freeze #: Set[Symbol]
    NAMED = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, *PUBLIC, :define_method, :alias_method].to_set.freeze #: Set[Symbol]

    # Code in a template, and the forms above in a text that Prism does not
    # parse: a call that takes a name or a string as code, with an argument
    # that is no literal, and a `new` on what is no constant.
    TAG = /<%(.*?)%>/m #: Regexp
    VALUE = /(?![\w:=?!])(?>\s*\(?\s*)(?!\)|\z|\{|do\b|:[a-z_]\w*[?!]?|"[\w?!]*"|'[\w?!]*')/ #: Regexp
    SENT = /(?<![\w:"'-])(?:#{Regexp.union([*(NAMED - PUBLIC), *ClosedWorld::STRING_EVALS].map(&:to_s).sort_by { -_1.size })})#{VALUE}/ #: Regexp
    SENT_PUBLIC = /(?<![\w:"'-])(?:#{Regexp.union(PUBLIC.map(&:to_s).sort_by { -_1.size })})#{VALUE}/ #: Regexp
    BUILT = /(?:[)\]}?!]|(?<![\w:])[a-z_@$][\w@]*)\s*(?:&?\.|::)\s*new\b|&\s*:new\b|\(\s*:new\b/ #: Regexp

    # @rbs @words: Hash[String, String]
    # @rbs @private_calls: String?
    # @rbs @public_calls: String?
    # @rbs @builds: String?

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @words = {} #: Hash[String, String]
      texts.each do |path, text|
        text.scan(WORD) { |word| @words[word.to_s] ||= path }
        # A shell script says what it runs in its own words alone.
        next if text.start_with?("#!") && !text.lines.first.to_s.match?(/ruby|rails|rake/)

        parsed = Prism.parse(text)
        parsed.success? ? read(path, parsed.value) : skim(path, text)
      end
    end

    # Why a file the checker does not read may call the method, nil when
    # none may. built says that the method is an initialize, and names holds
    # the classes and modules whose objects run it.
    # @rbs name: String
    # @rbs names: Array[String]
    # @rbs built: bool
    #: (String, Array[String], built: bool) -> String?
    def reason(name, names, built:)
      if built
        spelled = names.filter_map { |type| type.split("::").last }.find { @words.key?(_1) }
        return "#{@words.fetch(spelled)} names #{spelled}, and the check does not read that file" if spelled

        place = @builds || @public_calls || @private_calls
        return place && "#{place} may build any class, and the check does not read that file"
      end
      return "#{@words.fetch(name)} names it, and the check does not read that file" if @words.key?(name)

      @private_calls && "#{@private_calls} takes the name of what it calls from a value, and the check does not read that file"
    end

    private

    # @rbs path: String
    # @rbs root: Prism::Node
    #: (String, Prism::Node) -> void
    def read(path, root)
      left = [root] #: Array[Prism::Node]
      while (node = left.pop)
        left.concat(node.compact_child_nodes)
        @builds ||= "#{path}:#{node.location.start_line}" if builds?(node)
        next unless node.is_a?(Prism::CallNode) && computed?(node)

        place = "#{path}:#{node.location.start_line}"
        PUBLIC.include?(node.name) ? @public_calls ||= place : @private_calls ||= place
      end
    end

    # Whether the call takes the name of a method, or code, from a value
    # that the text does not spell. A string's own words are among the
    # words of the text.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def computed?(node)
      return false unless NAMED.include?(node.name) || ClosedWorld::STRING_EVALS.include?(node.name)

      first = node.arguments&.arguments&.first
      # With no argument, instance_eval runs its block, and `method` is a
      # method of the app's or a local.
      !first.nil? && !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode)
    end

    # Whether the node builds an object of a class that the text need not
    # spell: a new on what is no constant, or `new` handed on as a name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def builds?(node)
      case node
      when Prism::CallNode
        return true if NAMED.include?(node.name) && node.arguments&.arguments&.first.then { _1.is_a?(Prism::SymbolNode) && _1.unescaped == "new" }

        receiver = node.receiver
        node.name == :new && !receiver.nil? && !spelled?(receiver)
      when Prism::BlockArgumentNode then node.expression.then { _1.is_a?(Prism::SymbolNode) && _1.unescaped == "new" }
      else false
      end
    end

    # Whether the value is a class that the text spells: a constant, a choice
    # between constants, or a class made on the spot from constants.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def spelled?(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then true
      when Prism::ParenthesesNode then node.body.then { |body| body.is_a?(Prism::StatementsNode) && body.body.size == 1 && spelled?(body.body.first) }
      when Prism::IfNode
        [node, node.subsequent].all? do |branch|
          statements = branch.is_a?(Prism::IfNode) || branch.is_a?(Prism::ElseNode) ? branch.statements : nil
          !statements.nil? && statements.body.size == 1 && spelled?(statements.body.first)
        end
      when Prism::CallNode
        node.block.nil? && %i[new include].include?(node.name) && (node.arguments&.arguments || []).all? { spelled?(_1) } &&
          node.receiver.then { |receiver| receiver.is_a?(Prism::ConstantReadNode) ? receiver.name == :Class : receiver.is_a?(Prism::CallNode) && spelled?(receiver) }
      else false
      end
    end

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> void
    def skim(path, text)
      code = text.include?("<%") ? text.scan(TAG).join("\n") : text
      @builds ||= path if code.match?(BUILT)
      @private_calls ||= path if code.match?(SENT)
      @public_calls ||= path if code.match?(SENT_PUBLIC)
    end
  end
end
