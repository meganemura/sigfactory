# frozen_string_literal: true

require "minitest/autorun"
require_relative "columns"

class ColumnsTest < Minitest::Test
  SCHEMA = <<~CODE
    ActiveRecord::Schema[8.1].define(version: 1) do
      create_table "elsewhere" do |t|
        t.string "path"
      end
      create_table "doc_methods" do |t|
        t.string "path"
      end
      create_table "users" do |t|
        t.string "github"
      end
    end
  CODE

  def test_projection
    assert_equal ["⟨.string, none⟩"] * 2, Columns.declarations(SCHEMA)
    ['t.integer "github"', 't.string "github", array: true', 't.string "github", null: false',
     't.string "github"; t.string "github"', 't.string field'].each do |replacement|
      assert_raises(Columns::Unsupported) { Columns.declarations(SCHEMA.sub('t.string "github"', replacement)) }
    end
    assert_raises(Columns::Unsupported) { Columns.declarations(SCHEMA.sub('"doc_methods"', '"other"')) }
    assert_raises(Columns::Unsupported) { Columns.declarations(SCHEMA.sub('    t.string "github"', '    t.remove "github"')) }
  end

  def test_sql_and_readers
    Constructor.verify(<<~LEAN, models: Constructor::MODELS + %w[Fields Lifetime Branch Show Columns])
      import Columns
      open Columns
      def rows : List Row := [⟨2, .varchar "a"⟩, ⟨3, .null⟩]
      #guard (select rows none).isNone
      #guard (select rows (some 4)).isNone
      #guard (select rows (some 3)).map Row.value == some .null
      #guard (select rows (some 2)).map Row.value == some (.varchar "a")
      #guard Columns.read .null == some none
      #guard Columns.read (.varchar "") == some (some "")
      #guard Columns.read (.integer 1) == none
      example : ¬ conforms (compile ⟨.string, some false⟩) .null := by simp [conforms, compile]
      example : ¬ conforms (compile ⟨.string, none⟩) (.integer 1) := by simp [conforms, compile]
    LEAN
  end
end
