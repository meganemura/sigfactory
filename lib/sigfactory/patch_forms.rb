# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Only the expression that supplies a new untyped result is eligible.
  # Another call in the same method may be unrelated to that result.
  module PatchForms
    # @rbs definition: PatchedSignatures::Def
    # @rbs added: Set[Integer]
    #: (PatchedSignatures::Def, Set[Integer]) -> String?
    def self.rewrite(definition, added)
      body = definition.node.body
      return unless body.is_a?(Prism::StatementsNode)

      call = body.body.last
      return unless call.is_a?(Prism::CallNode) && added.include?(call.location.start_line)
      return unless call.location.start_line == call.location.end_line

      at = "#{definition.path}:#{call.location.start_line}"
      if definition.path.start_with?("app/controllers/") && definition.owner.end_with?("Controller") && call.slice == "params[:q]"
        return "#{at}: `params[:q]` has no known result type. For a text query where a missing value means an empty string, write `params[:q].to_s`."
      end

      # A literal pair gives every branch without guessing names from the
      # receiver. A free string could name a method we cannot see.
      return unless call.name == :public_send && call.block.nil? && call.arguments&.arguments&.one?
      return unless (match = /\A([a-z_]\w*)\.public_send\("mark_as_#\{([a-z_]\w*)\}"\)\z/.match(call.slice))
      receiver, key = match.captures
      return unless body.body.size == 2 && (assignment = body.body.first).is_a?(Prism::LocalVariableWriteNode)
      return unless assignment.name.to_s == key && call.receiver.is_a?(Prism::LocalVariableReadNode)
      return unless (choices = /\A\w+\?? \? "([a-z_]\w*)" : "([a-z_]\w*)"\z/.match(assignment.value.slice))
      return if choices[1] == choices[2]

      lines = choices.captures.map { |name| "when \"#{name}\" then #{receiver}.mark_as_#{name}" }
      ["#{at}: The computed name hides both calls. Replace `#{call.slice}` with", "case #{key}", *lines, "else raise ArgumentError", "end"].join("\n")
    end
  end
end
