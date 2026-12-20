# frozen_string_literal: true

require "minitest/autorun"
require_relative "constructor_source"

class ConstructorSourceTest < Minitest::Test
  CONTROLLER = <<~RUBY
    class DocMethodsController
      def show
        @doc = DocMethod.where(id: 1).select(:id, :path).includes(:repo).first!
        @comment = nil
        @repo = @doc.repo
        @username = current_user.present? ? current_user.github : "<your name>"
        @branch = GitBranchnameGenerator.new(username: @username, doc_path: @doc.path).branchname
      end
    end
  RUBY

  def test_projection_and_both_branches_are_required
    ConstructorSource.controller(CONTROLLER)
    { ":id, :path" => ":id", "current_user.github" => "current_user.id",
      '"<your name>"' => "42", "@doc.path" => "@doc.id" }.each do |from, to|
      assert_raises(RuntimeError) { ConstructorSource.controller(CONTROLLER.sub(from, to)) }
    end
  end

  def check_column(declaration, changes = {})
    schema = ConstructorSource.parse(<<~RUBY)
      ActiveRecord::Schema[8.1].define do
        create_table "users" do |t|
          #{declaration}
        end
      end
    RUBY
    attribute = { "name" => "github", "type" => "ActiveModel::Type::String",
                  "reads" => "::String", "null" => true }.merge(changes)
    models = [{ "name" => "User", "table" => "users", "attributes" => [attribute] }]
    ConstructorSource.column(schema, models, "users", "User", "github")
  end

  def test_schema_and_reflection_must_agree
    declaration = 't.string "github"'
    check_column(declaration)
    assert_raises(RuntimeError) { check_column('t.integer "github"') }
    assert_raises(RuntimeError) { check_column(declaration + ", null: false") }
    assert_raises(RuntimeError) { check_column(declaration, "null" => false) }
    assert_raises(RuntimeError) { check_column(declaration, "reads" => "::Integer") }
  end
end
