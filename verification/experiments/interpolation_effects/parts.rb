# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# Test translation only. Preserve explicit effects before the string result.
class WithParts < Sigfactory::Semantics::Translator
  private

  def translate_node(node, nesting)
    return super unless Prism::InterpolatedStringNode === node

    parts = node.parts.map { |part| translate_node(part, nesting) }
    parts << Sigfactory::Semantics::Lit.new(ty: :str)
    Sigfactory::Semantics::Seq.new(exprs: parts)
  end
end
