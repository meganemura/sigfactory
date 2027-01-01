# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../request_values"
require_relative "../trees"

module Sigfactory
  # A call of a String's method on a value of a request, as
  # `params[:position].to_i`. Anyone can send `?position[]=1`, the value is
  # then an Array with no `to_i`, and the action answers with a 500 in place
  # of a 400 or a page. The checker reads the value as untyped, since a type
  # would refuse every call on it.
  #
  # Only the methods of NAMES count: what a String has, and neither an Array
  # nor ActionController::Parameters. `require(:order).permit(:note)`, which
  # fails the same way where a text comes in place of the hash, is left out:
  # nearly every controller has it, and RuboCop's
  # Rails/StrongParametersExpect names it.
  #
  # Anything that may keep an Array away from the call ends the finding, by
  # the key and wherever it stands: a test of a class, a question such as
  # `LIST.include?(params[:sort])`, `expect`, a path that may hold the key, a
  # rescue. So a miss is likelier than a wrong finding.
  #
  # Pure: the texts in, the places out. The caller says which keys a text, a
  # route, or a library may write (Workspace#request_writes), and which names
  # an Array answers in the app. It knows Prism and nothing of files, Rails,
  # or the checker.
  module RequestCalls
    # A test holds these to the classes of Rails itself. `split` and
    # `inquiry` are not here, since Active Support gives an Array both.
    NAMES = %i[
      to_i to_f to_sym to_d to_date to_time to_datetime
      strip lstrip rstrip squish chomp chop chars bytes lines
      downcase upcase capitalize swapcase gsub sub tr tr_s squeeze
      match match? scan start_with? end_with? delete_prefix delete_suffix casecmp casecmp?
      camelize underscore dasherize classify constantize safe_constantize humanize titleize parameterize truncate
      unicode_normalize encode force_encoding valid_encoding? unpack unpack1 bytesize hex
    ].to_set.freeze #: Set[Symbol]

    # A text with one of these, which also reads the key, may look at what
    # came first.
    LOOKS = /\b(?:is_a|kind_of|instance_of|respond_to)\?|\b(?:String|Array|Hash|Parameters)\s*===|\b(?:when|in)\s+(?:::)?(?:String|Array|Hash|ActionController)\b|\(\s*(?:::)?(?:String|Array|Hash)\s*\)/ #: Regexp

    # A question that tells an Array from a String, of a value with any name.
    TELLS = /\b(?:is_a|kind_of|instance_of)\?\s*\(?\s*(?:::)?(?:String|Array|Hash|Enumerable|ActionController)\b|\brespond_to\?|\b(?:String|Array|Hash|Parameters)\s*===|\b(?:when|in)\s+(?:::)?(?:String|Array|Hash|ActionController)\b|\(\s*(?:::)?(?:String|Array|Hash)\s*\)/ #: Regexp

    # The parameters of a request by any name.
    READS = /\bparams\b|\b(?:query|request)_parameters\b|\bQUERY_STRING\b/ #: Regexp

    # What an Array answers as a String does, so neither keeps it away.
    OPEN = %i[present? blank? nil? presence ! !~].to_set.freeze #: Set[Symbol]

    # The calls on the parameters that reach the keys written there alone.
    KEYED = %i[[] []= fetch dig key? has_key? include? member? require permit expect expect! delete slice except values_at].to_set.freeze #: Set[Symbol]

    # What takes an error of a missing method.
    BROAD = %w[NoMethodError NameError StandardError Exception].freeze #: Array[String]

    # A class of jobs or of mails.
    APART = /(?:Job|Mailer)\z|\A(?:::)?(?:ActiveJob|ActionMailer)::Base\z/ #: Regexp

    Found = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :key, #: String
      :name, #: Symbol
      :read #: Integer
    )
    class Found
      #: () -> Diagnostic
      def diagnostic
        Diagnostic.new(path: path, line: line, column: column, severity: "error", id: "Sigfactory::RequestValue",
                       message: "params[:#{key}] is an Array where a request sends #{key}[]=1, and an Array has no #{name}, so the action fails with a 500. " \
                                "Write params[:#{key}].to_s, or params.expect(:#{key}), which answers with a 400.",
                       model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
      end
    end

    # The calls of a text that no rescue around them takes.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[Found]
    def self.of(path, text)
      return [] unless text.match?(/\bparams\b/)

      found = [] #: Array[Found]
      waiting = [[Trees.parse(text).value, false]] #: Array[[Prism::Node, bool]]
      while (node, rescued = waiting.pop)
        rescued ||= node.is_a?(Prism::RescueModifierNode) || (node.is_a?(Prism::BeginNode) && !node.rescue_clause.nil?)
        node.compact_child_nodes.each { waiting << [_1, rescued] }
        next if rescued || !node.is_a?(Prism::CallNode) || !NAMES.include?(node.name)

        receiver = node.receiver or next
        value = RequestValues.value_of(receiver) or next
        at = node.message_loc || node.location
        found << Found.new(path: path, line: at.start_line, column: at.start_character_column, key: value.key, name: node.name, read: value.line)
      end
      found.sort_by { [_1.line, _1.column] }
    end

    # The keys among some that a text may keep to a String, and nil where a
    # text may take the error for every action.
    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    #: (Hash[String, String], Set[String]) -> Set[String]?
    def self.looked_at(texts, keys)
      return if handed?(texts)

      kept = Set.new #: Set[String]
      # A page runs after the action, and a script such as bin/bundle never
      # runs around one.
      texts.each do |path, text|
        next unless path.end_with?(".rb")
        return if text.match?(/\brescue_from\b|\byield\b/) && takes?(text)
        return if text.match?(READS) && text.match?(TELLS) && whole?(text)
        next unless text.match?(/\bparams\b/)

        spelled = keys.select { text.match?(/(?<!\w)#{Regexp.escape(_1)}(?!\w)/) }
        next if spelled.empty?

        kept.merge(spelled) if text.match?(LOOKS)
        kept.merge(spelled & asked(text))
        next unless text.match?(/\bexpect\b/)

        Trees.nodes(Trees.parse(text).value).each do |node|
          next unless node.is_a?(Prism::CallNode) && %i[expect expect!].include?(node.name)

          words = Trees.nodes(node).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          kept.merge(spelled & words)
        end
      end
      kept
    end

    # The keys whose value a text does more with than ask whether it is there
    # and call a method of NAMES on it. `LIST.include?(params[:sort])` lets no
    # Array through, and so may a method or a local that gets the value.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.asked(text)
      keys = [] #: Array[String]
      Trees.nodes(Trees.parse(text).value).each do |node|
        node.compact_child_nodes.each do |child|
          if child.is_a?(Prism::CallNode) && child.receiver && RequestValues.params?(child.receiver) && child.name != :[]
            keys.concat((child.arguments&.arguments || []).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }) unless %i[key? has_key? include? member?].include?(child.name)
          end
          value = RequestValues.value_of(child) or next
          keys << value.key unless open?(node, child)
        end
      end
      keys.uniq
    end

    # Whether the node around a value lets an Array on: a call of NAMES or
    # OPEN on it, or a condition that asks only whether it is there.
    # @rbs around: Prism::Node
    # @rbs value: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def self.open?(around, value)
      case around
      when Prism::CallNode then around.receiver.equal?(value) && (NAMES.include?(around.name) || OPEN.include?(around.name))
      when Prism::IfNode, Prism::UnlessNode then around.predicate.equal?(value)
      when Prism::AndNode then around.left.equal?(value)
      else false
      end
    end

    # Whether a text reads the parameters in another way than by a key that
    # it writes there, as `params.each` or `params[name]` does.
    # @rbs text: String
    #: (String) -> bool
    def self.whole?(text)
      return true if text.match?(/\b(?:query|request)_parameters\b|\bQUERY_STRING\b|\.\s*params\b/)

      waiting = [[Trees.parse(text).value, nil, false]] #: Array[[Prism::Node, Prism::Node?, bool]]
      while (node, around, given = waiting.pop)
        given = node.parameters&.slice.to_s.match?(/\bparams\b/) if node.is_a?(Prism::DefNode)
        node.compact_child_nodes.each { waiting << [_1, node, given] }
        next unless RequestValues.params?(node) || (given && node.is_a?(Prism::LocalVariableReadNode) && node.name == :params)
        return true unless around.is_a?(Prism::CallNode) && around.receiver.equal?(node) && KEYED.include?(around.name)
        return true unless (around.arguments&.arguments || []).all? { written?(_1) }
      end
      false
    end

    # Whether an argument shows the keys it names.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.written?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::NilNode, Prism::IntegerNode then true
      when Prism::KeywordHashNode, Prism::HashNode, Prism::ArrayNode, Prism::AssocNode then node.compact_child_nodes.all? { written?(_1) }
      else false
      end
    end

    # Whether a text hands all the parameters to a method, or to a `new`, of
    # a text that tells an Array from a String.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.handed?(texts)
      telling = texts.select { |path, text| path.end_with?(".rb") && text.match?(TELLS) }.values
      return false if telling.empty?

      texts.any? do |path, text|
        next false unless path.end_with?(".rb") && text.match?(/\bparams\b/)

        Trees.nodes(Trees.parse(text).value).any? do |node|
          next false unless node.is_a?(Prism::CallNode) && (node.arguments&.arguments || []).any? { RequestValues.params?(_1) }

          on = node.receiver
          made = node.name == :new && (on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)) ? on.slice[/\w+\z/] : nil
          sought = made ? /\b#{Regexp.escape(made)}\b/ : /\bdef\s+(?:self\.)?#{Regexp.escape(node.name.to_s)}(?!\w)/
          telling.any? { _1.match?(sought) }
        end
      end
    end

    # Whether a text has a `rescue_from` of an error of a missing method, or
    # a def that yields and rescues one, as an around_action does. What a
    # job or a mailer does with its own errors reaches no action.
    # @rbs text: String
    #: (String) -> bool
    def self.takes?(text)
      tree = Trees.parse(text).value
      apart = Trees.nodes(tree).select { _1.is_a?(Prism::ClassNode) && _1.superclass&.slice&.match?(APART) }.map { _1.location.start_offset..._1.location.end_offset }
      Trees.nodes(tree).any? do |node|
        next false if apart.any? { _1.cover?(node.location.start_offset) } && !(node.is_a?(Prism::CallNode) && node.receiver && !node.receiver&.slice&.match?(APART))

        case node
        when Prism::CallNode
          node.name == :rescue_from && (node.arguments&.arguments || []).any? { broad?(_1) || !(_1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) || _1.is_a?(Prism::KeywordHashNode)) }
        when Prism::DefNode
          inside = Trees.nodes(node)
          inside.any?(Prism::YieldNode) && inside.any? { _1.is_a?(Prism::RescueModifierNode) || (_1.is_a?(Prism::RescueNode) && (_1.exceptions.empty? || _1.exceptions.any? { |one| broad?(one) })) }
        else false
        end
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.broad?(node) = BROAD.include?(node.slice.delete_prefix("::"))

    # The keys among some that a path may hold: the ones that `resources`
    # makes, and the ones that a file of routes spells.
    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    #: (Hash[String, String], Set[String]) -> Set[String]
    def self.routed(texts, keys)
      drawn = texts.select { |path, text| path.start_with?("config/routes") || text.match?(/\broutes\s*\.\s*(?:draw|append|prepend)\b/) }.values
      keys.select { |key| key == "id" || key.end_with?("_id") || drawn.any? { |text| text.match?(/(?<!\w)#{Regexp.escape(key)}(?!\w)/) } }.to_set
    end
  end
end
