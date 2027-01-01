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
  # the key and wherever it stands: a test of a class, `expect`, a path that
  # may hold the key, a rescue. So a miss is likelier than a wrong finding.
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
    LOOKS = /\b(?:is_a|kind_of|instance_of|respond_to)\?|\b(?:String|Array|Hash|Parameters)\s*===|\b(?:when|in)\s+(?:::)?(?:String|Array|Hash|ActionController)\b/ #: Regexp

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
      kept = Set.new #: Set[String]
      texts.each_value do |text|
        return if text.match?(/\brescue_from\b|\byield\b/) && takes?(text)
        next unless text.match?(/\bparams\b/)

        spelled = keys.select { text.match?(/(?<!\w)#{Regexp.escape(_1)}(?!\w)/) }
        next if spelled.empty?

        kept.merge(spelled) if text.match?(LOOKS)
        next unless text.match?(/\bexpect\b/)

        Trees.nodes(Trees.parse(text).value).each do |node|
          next unless node.is_a?(Prism::CallNode) && %i[expect expect!].include?(node.name)

          words = Trees.nodes(node).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          kept.merge(spelled & words)
        end
      end
      kept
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
