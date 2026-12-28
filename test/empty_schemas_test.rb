# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/empty_schemas"

# The empty lists and hashes that strong parameters take as a shape.
class EmptySchemasTest < Minitest::Test
  # The place of the literal is marked with «».
  def asked?(marked, id: Sigfactory::EmptySchemas::ID)
    before = marked[/\A.*?(?=«)/m]
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: before.count("\n") + 1, column: before.lines.last.to_s.size, severity: "warning", id:,
                                     message: "Empty array doesn't have type annotation", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::EmptySchemas.asks?(row) { marked.delete("«»") }
  end

  def test_a_shape_of_strong_parameters_needs_no_type
    ["params.permit(:a, tags: «[]»)", "params.require(:order).permit(\n  :a,\n  { meta: «{}» }\n)", "params.expect(order: [:note, { tags: «[]» }])",
     "params.permit(\"é\", *KEYS, tags: «[]»).compact"].each { assert asked?(_1), _1 }
  end

  def test_any_other_empty_literal_does
    ["@seen = «[]»", "params.permit(shape(«[]»))", "params.permit(:a) { «[]» }", "params.fetch(:orders, «[]»).permit(:a)", "permit(«[]»)", "(rows = «[]»).permit(:a)",
     "params.permit(:a, tags: (seen = «[]»))"].each { refute asked?(_1), _1 }
    refute asked?("params.permit(tags: «[]»)", id: "Ruby::NoMethod")
  end
end
