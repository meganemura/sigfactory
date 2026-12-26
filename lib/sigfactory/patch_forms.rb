# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Only the expression that supplies a new untyped result is eligible.
  # Another call in the same method may be unrelated to that result.
  module PatchForms
    # @rbs definition: PatchedSignatures::Def
    # @rbs added: Set[Integer]
    #: (PatchedSignatures::Def, Set[Integer], PatchedSignatures::signatures, ?ordinary: Set[String]) -> String?
    def self.rewrite(definition, added, signatures, ordinary: Set.new)
      body = definition.node.body
      return unless body.is_a?(Prism::StatementsNode)

      call = body.body.last
      return unless call.is_a?(Prism::CallNode) && added.include?(call.location.start_line)
      return unless call.location.start_line == call.location.end_line

      at = "#{definition.path}:#{call.location.start_line}"
      if definition.path.start_with?("app/controllers/") && definition.owner.end_with?("Controller") && call.slice == "params[:q]"
        return %(#{at}: `params[:q]` has no known result type. For a text query where a missing value means an empty string, write `"\#{params[:q]}"`. Interpolation calls `to_s` and makes the String result explicit.)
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

      # A case still leaves the result untyped when the receiver has
      # no class or either branch returns an unknown value.
      # An override can handle the name without calling either method.
      return if signatures.keys.any? { |_, name| name == "public_send" }
      method = signatures[[definition.owner, definition.name]]
      return unless method && method.overloads.one?
      function = method.overloads.fetch(0).method_type.type
      return unless function.is_a?(RBS::Types::Function)
      param = function.required_positionals.find { _1.name.to_s == receiver }
      return unless param && param.type.is_a?(RBS::Types::ClassInstance)
      owner = "::#{param.type.name.to_s.delete_prefix("::")}"
      return unless ordinary.include?(owner)
      return unless choices.captures.all? do |name|
        target = signatures[[owner, "mark_as_#{name}"]]
        next false unless target && target.visibility != :private && target.overloads.one?

        variant = target.overloads.fetch(0).method_type
        branch = variant.type
        branch.is_a?(RBS::Types::Function) && branch.required_positionals.empty? &&
          branch.trailing_positionals.empty? && branch.required_keywords.empty? && !variant.block&.required &&
          !branch.return_type.to_s.match?(/\b(?:untyped|void|top)\b/)
      end

      lines = choices.captures.map { |name| "when \"#{name}\" then #{receiver}.mark_as_#{name}" }
      ["#{at}: The computed name hides both calls. Replace `#{call.slice}` with", "case #{key}", *lines, "else raise ArgumentError", "end"].join("\n")
    end
  end
end
