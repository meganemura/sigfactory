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
  # RequestGuards says where something may keep an Array away from the call or
  # take its error, and no finding stands there. So a miss is likelier than a
  # wrong finding.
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
                                "Write params[:#{key}].to_s, or params.expect(:#{key}) from Rails 8 on, which answers with a 400.",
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
  end
end
