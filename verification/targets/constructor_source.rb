# frozen_string_literal: true

require "json"
require "prism"

# Check the premises of the pinned Lean model independently of the
# checker's call record. The enclosing inventory pins the controller text.
module ConstructorSource
  module_function

  def parse(text)
    result = Prism.parse(text)
    raise "invalid Ruby source" unless result.success?

    result.value.statements.body.first
  end

  def controller(text)
    klass = parse(text)
    action = klass.body.body.first
    raise "unexpected caller" unless klass.name == :DocMethodsController && action.name == :show

    prefix = action.body.body.take(5)
    unless prefix.all? { _1.is_a?(Prism::InstanceVariableWriteNode) } &&
           prefix.map(&:name) == %i[@doc @comment @repo @username @branch]
      raise "unexpected assignments"
    end
    query = prefix.first.value
    unless query.name == :first! && query.receiver.name == :includes &&
           query.receiver.receiver.name == :select &&
           query.receiver.receiver.receiver.name == :where &&
           query.receiver.receiver.receiver.receiver.slice == "DocMethod" &&
           query.receiver.receiver.arguments.arguments.any? { _1.slice == ":path" }
      raise "path not projected"
    end
    raise "username branch" unless prefix[3].value.slice == 'current_user.present? ? current_user.github : "<your name>"'
    unless prefix[4].value.receiver.slice == "GitBranchnameGenerator.new(username: @username, doc_path: @doc.path)"
      raise "constructor inputs changed"
    end
  end

  def column(schema, models, table, owner, field)
    tables = schema.block.body.body.select do |node|
      node.name == :create_table && node.arguments.arguments.first.slice == table.inspect
    end
    raise "table #{table}" unless tables.one? && tables.first.block.parameters.slice == "|t|"

    columns = tables.first.block.body.body.select do |node|
      node.arguments&.arguments&.first&.slice == field.inspect
    end
    raise "column #{table}.#{field}" unless columns.one? && columns.first.slice == "t.string #{field.inspect}"

    found = models.select { _1.fetch("name") == owner }
    raise "model #{owner}" unless found.one? && found.first.fetch("table") == table

    rows = found.first.fetch("attributes").select { _1.fetch("name") == field }
    unless rows.one? && rows.first.values_at("type", "reads", "null") == ["ActiveModel::Type::String", "::String", true]
      raise "reader facts #{owner}##{field}"
    end
  end

  def check(root)
    controller(File.read(File.join(root, "app/controllers/doc_methods_controller.rb")))
    schema = parse(File.read(File.join(root, "db/schema.rb")))
    models = JSON.load_file(File.join(root, ".sigfactory/facts.json")).fetch("models")
    column(schema, models, "users", "User", "github")
    column(schema, models, "doc_methods", "DocMethod", "path")
  end
end
