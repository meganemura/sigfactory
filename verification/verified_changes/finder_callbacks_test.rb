# frozen_string_literal: true

require "minitest/autorun"
require_relative "finder_callbacks"

class FinderCallbacksTest < Minitest::Test
  Rules = VerifiedChanges::FinderCallbacks

  def project(rhs)
    ast = Prism.parse("def load; @record = #{rhs}; end")
    assert ast.success?
    Rules.project(ast.value.statements.body.first)
  end

  def test_templates
    rows = ["Note.find(params[:id])", "Team::Note.find_by(id: 1)", "notes.find_by!(id: 2)"].map { project(_1) }
    assert_equal [[:find, :constant, :parameter], [:find_by, :path, :conditions],
                  [:find_by!, :relation_candidate, :conditions]], rows
    assert_equal [:find, :constant, :literal], project("Note.find(7)")
    Rules.check(rows)
  end

  def test_exclusions
    ["Note.find([1])", "Note.find(*ids)", "Note.find(1,2)", "Note.find(params[key])",
     "Note.find(1) {}", "Note&.find(1)", "Note.find_by(**opts)", "Note.find(1); reset",
     "Note.first", "Note.find(1) rescue nil"].each { assert_nil project(_1), _1 }
  end
end
