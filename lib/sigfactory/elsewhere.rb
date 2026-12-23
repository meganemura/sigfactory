# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "computed_names"
require_relative "folds"
require_relative "given_names"
require_relative "literal"
require_relative "loaded_files"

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
  #
  # Ruby runs a private method for a call on self alone, so of a file that is
  # surely Ruby only the names count that its tree calls so, or gives as a
  # symbol, in a string, or in a def: `SecureRandom.token(4)` and a comment
  # call no private `token`.
  class Elsewhere
    # A word that may name a method, a class, or a module.
    WORD = /[a-zA-Z_][a-zA-Z0-9_]*[?!]?/ #: Regexp

    # The calls that take the name of a method from a value, and the ones
    # among them that reach a public method alone, as `new` is.
    PUBLIC = %i[public_send public_method public_instance_method try try!].to_set.freeze #: Set[Symbol]
    NAMED = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, *PUBLIC, :define_method, :alias_method].to_set.freeze #: Set[Symbol]

    # The calls above, and the ones that run a string as code. One of them
    # handed on as a name takes its own name from the arguments after it.
    HANDED = (NAMED + ClosedWorld::STRING_EVALS + Folds::NAMES + [:to_proc]).freeze #: Set[Symbol]

    # Code in a template, and the forms above in a text that Prism does not
    # parse: a call that takes a name or a string as code, with an argument
    # that is no literal alone, one of these calls handed on as a name, and
    # a `new` on what is no constant.
    TAG = /<%(.*?)%>/m #: Regexp
    ALONE = /(?=\s*(?:[,)\]};\n]|\z|(?:do|if|unless|and|or)\b))/ #: Regexp
    VALUE = /(?![\w:=?!])(?>\s*\(?\s*)(?!\)|\z|\{|do\b|(?::[a-z_]\w*[?!]?|"[\w?!]*"|'[\w?!]*')#{ALONE})/ #: Regexp
    SENT = /(?<![\w:"'-])(?:#{Regexp.union([*(HANDED - Folds::NAMES - [:to_proc])].map(&:to_s).sort_by { -_1.size })})#{VALUE}|(?<![\w:]):["']?(?:#{Regexp.union((HANDED - %i[method]).map(&:to_s).sort_by { -_1.size })})(?![\w?!:])|\(\s*["':]+(?:method|#{Regexp.union((HANDED - %i[method]).map(&:to_s))})\b/ #: Regexp
    BUILT = /(?:[)\]}?!]|(?<![\w:])[a-z_@$][\w@]*)\s*(?:&?\.|::)\s*new\b|&\s*:new\b|\(\s*:new\b/ #: Regexp

    # @rbs @words: Hash[String, String]
    # @rbs @called: Hash[String, String]
    # @rbs @published: bool
    # @rbs @known: Hash[String, Hash[Integer, Array[String]]]
    # @rbs @private_calls: Hash[Integer?, String]
    # @rbs @public_calls: String?
    # @rbs @builds: String?

    # settled holds the names that a computed send can take, by the path and
    # the offset of the read that gives it one (SettledSends).
    # @rbs texts: Hash[String, String]
    # @rbs settled: Hash[String, Hash[Integer, Array[String]]]
    #: (Hash[String, String], ?settled: Hash[String, Hash[Integer, Array[String]]]) -> void
    def initialize(texts, settled: {})
      @words = {} #: Hash[String, String]
      @called = {} #: Hash[String, String]
      @published = false
      # The first call by a value that may reach a private method, by how many
      # arguments it passes, nil where the text does not say.
      @private_calls = {} #: Hash[Integer?, String]
      texts.each do |path, text|
        text.scan(WORD) { |word| @words[word.to_s] ||= path }
        trees = Elsewhere.trees(path, text)
        text.scan(WORD) { |word| @called[word.to_s] ||= path } if trees.empty? || !Elsewhere.ruby?(path, text)
        next if LoadedFiles.foreign?(text)

        known = GivenNames.names_in(path, text).merge(settled[path] || Hash.new)
        trees.empty? ? skim(path, text) : trees.each { read(path, _1, known) }
      end
    end

    # What Ruby reads in a file: the text as it stands, as the Ruby of a
    # compiled template does, and the tags of a text that holds some. A text
    # that both ways can be read may be either. None where neither can.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[Prism::Node]
    def self.trees(path, text)
      return [] if LoadedFiles.foreign?(text)

      read = [text] #: Array[String]
      read << ruby_of(text) if text.include?("<%")
      read.map { Prism.parse(_1) }.select(&:success?).map(&:value)
    end

    # The files whose name or first line says that they hold Ruby. A template
    # of another language can parse as Ruby too, with its calls in what Ruby
    # takes for comments, and one line of ERB can start with a sign alone.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def self.ruby?(path, text)
      return !text.match?(/^\s*%/) if path.end_with?(".erb")

      path.end_with?(".rb", ".rake", ".ru", ".gemspec", ".jbuilder") || %w[Rakefile Gemfile].include?(File.basename(path)) || text.match?(/\A#!.*\bruby\b/)
    end

    # The Ruby of an ERB template, with each tag on its own line, as the body
    # of a method, since a layout yields. What stands between the tags is text
    # of the page.
    # @rbs text: String
    #: (String) -> String
    def self.ruby_of(text)
      at = 0
      code = +"def page;"
      text.scan(/<%(%|#|=|-)?(.*?)-?%>/m) do
        found = Regexp.last_match #: MatchData
        code << "\n" * found.pre_match[at..].to_s.count("\n") << ";"
        code << (%w[% #].include?(found[1].to_s) ? "\n" * found[2].to_s.count("\n") : found[2].to_s) << ";"
        at = found.end(0).to_i
      end
      code << "\nend"
    end

    # Why a file the checker does not read may call the method, nil when
    # none may. built says that the method is an initialize, and names holds
    # the classes and modules whose objects run it.
    # @rbs name: String
    # @rbs names: Array[String]
    # @rbs built: bool
    # The block says whether a call with so many arguments can run it.
    # @rbs spelled: bool -- whether a call by a computed name is taken not to reach it
    #: (String, Array[String], built: bool, ?spelled: bool) ?{ (Integer?) -> bool } -> String?
    def reason(name, names, built:, spelled: false)
      if built
        named = names.filter_map { |type| type.split("::").last }.find { @words.key?(_1) }
        return "#{@words.fetch(named)} names #{named}, and the check does not read that file" if named

        place = @builds || @public_calls || @private_calls.values.first
        return place && "#{place} may build any class, and the check does not read that file"
      end
      # `self.price = 1` calls `price=`, and no word of it holds the sign.
      word = name.chomp("=")
      spelling = @published || spelled ? @words : @called
      return "#{spelling.fetch(word)} names it, and the check does not read that file" if spelling.key?(word)

      return nil if spelled

      _, place = @private_calls.find { |count, _| !block_given? || yield(count) }
      place && "#{place} takes the name of what it calls from a value, and the check does not read that file"
    end

    private

    # Known are the names that a local holds, where every caller shows them,
    # by the offset of its read.
    # @rbs path: String
    # @rbs root: Prism::Node
    # @rbs known: Hash[Integer, Array[String]]
    #: (String, Prism::Node, ?Hash[Integer, Array[String]]) -> void
    def read(path, root, known = {})
      # A block, a fold, an enumerator, or a second name that runs a method
      # by a name the text does not give.
      by_value = ComputedNames.new(Set.new, Set.new).places(root).first
      @private_calls[nil] ||= "#{path}:#{by_value.first.location.start_line}" if by_value
      left = [root] #: Array[Prism::Node]
      while (node = left.pop)
        left.concat(node.compact_child_nodes)
        place = "#{path}:#{node.location.start_line}"
        @builds ||= place if builds?(node)
        called(node) { @called[_1] ||= path }
        next unless node.is_a?(Prism::CallNode)

        @published ||= publishes?(node)
        arguments = node.arguments&.arguments || []
        first = arguments.first
        names = known[first.location.start_offset] if first.is_a?(Prism::LocalVariableReadNode)
        if names && names.none? { HANDED.include?(Literal.symbol(_1)) }
          names.each { |name| [@words, @called].each { _1[name] ||= path } }
          next
        end
        case reach(node.name, arguments)
        when :private then @private_calls[passes(node)] ||= place
        when :public then @public_calls ||= place
        end
        code = arguments.first
        read(path, Prism.parse(code.unescaped).value) if ClosedWorld::STRING_EVALS.include?(node.name) && code.is_a?(Prism::StringNode)
      end
    end

    # The names by which a node may call a private method: the one of a call
    # on self, and each that a def, a symbol, or a string spells.
    # @rbs node: Prism::Node
    #: (Prism::Node) { (String) -> void } -> void
    def called(node)
      case node
      when Prism::CallNode then yield node.name.to_s.chomp("=") if node.receiver.nil? || own?(node.receiver)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then yield node.read_name.to_s
      when Prism::CallTargetNode, Prism::DefNode then yield node.name.to_s.chomp("=")
      when Prism::SymbolNode, Prism::StringNode then node.unescaped.scrub.scan(WORD) { yield _1.to_s }
      end
    end

    # Whether the receiver is self, in parentheses or not.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def own?(node)
      return true if node.is_a?(Prism::SelfNode)

      node.is_a?(Prism::ParenthesesNode) && (node.body.nil? || node.body.compact_child_nodes.any? { own?(_1) })
    end

    # Whether the call may make a method public whose name the text does not
    # give. Any call of that name can then reach it.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def publishes?(node)
      given = node.arguments&.arguments || []
      return given.any? { %i[public protected].include?(spelt(_1)) } unless %i[public protected].include?(node.name)

      given.any? { !(spelt(_1) || _1.is_a?(Prism::DefNode)) }
    end

    # How many arguments a send hands the method it names, nil where the
    # text does not say.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Integer?
    def passes(node)
      first, *rest = node.arguments&.arguments || []
      return nil if !ClosedWorld::SENDS.include?(node.name) || first.nil? || spelt(first)
      return nil if [first, *rest].any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      rest.size
    end

    # Which methods the call may reach by a name, or code, that it takes
    # from a value the text does not spell: any one, a public one alone, or
    # none (nil). A string's own words are among the words of the text.
    # @rbs name: Symbol
    # @rbs arguments: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Symbol?
    def reach(name, arguments)
      return nil unless HANDED.include?(name)

      first, *rest = arguments
      # With no argument, instance_eval runs its block, and `method` is a
      # method of the app's or a local.
      return nil if first.nil?
      # ComputedNames reads a fold, but not one that another call runs.
      return (:private unless arguments.all? { spelt(_1) }) if name == :alias_method

      sent = spelt(first)
      if sent
        return nil if ClosedWorld::STRING_EVALS.include?(name) || !HANDED.include?(sent)
        # The object runs the call it names wherever it goes, and the block
        # of a symbol runs the method of any name.
        return :private if ClosedWorld::METHOD_OBJECTS.include?(name) || sent == :to_proc
        return reach(sent, rest) unless Folds::NAMES.include?(sent)

        return rest.all? { spelt(_1) } ? nil : :private
      end
      return nil if Folds::NAMES.include?(name) || name == :to_proc
      return :private if !PUBLIC.include?(name) || ClosedWorld::METHOD_OBJECTS.include?(name) || first.is_a?(Prism::SplatNode)

      # The name may be `send`, which then takes its own from the next one.
      rest.all? { spelt(_1) } ? :public : :private
    end

    # The name a symbol or a string spells, nil for another value.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def spelt(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? Literal.symbol(node.unescaped) : nil

    # Whether the node builds an object of a class that the text need not
    # spell: a new on what is no constant, or `new` handed on as a name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def builds?(node)
      case node
      when Prism::CallNode
        return true if HANDED.include?(node.name) && (node.arguments&.arguments || []).any? { spelt(_1) == :new }

        receiver = node.receiver
        return true if node.name == :to_proc && receiver && spelt(receiver) == :new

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
      @private_calls[nil] ||= path if code.match?(SENT)
    end
  end
end
