# frozen_string_literal: true

require_relative "show"
require_relative "reader_audit"

module Columns
  module_function

  Unsupported = Lifetime::Unsupported
  TARGETS = { "users" => "github", "doc_methods" => "path" }.freeze

  def declarations(text, targets: TARGETS)
    parsed = Prism.parse(text)
    top = parsed.value.statements.body
    root = top.first
    unless parsed.success? && top.one? && root.is_a?(Prism::CallNode) && root.name == :define &&
           root.receiver&.slice == "ActiveRecord::Schema[8.1]" && root.block.is_a?(Prism::BlockNode)
      raise Unsupported, "expected Rails 8.1 schema"
    end
    tables = {}
    root.block.body.body.each do |stmt|
      raise Unsupported, "dynamic schema" unless stmt.is_a?(Prism::CallNode) && !stmt.receiver
      next if %i[enable_extension add_foreign_key].include?(stmt.name) && !stmt.block
      name = stmt.arguments&.arguments&.first
      unless stmt.name == :create_table && name.is_a?(Prism::StringNode) &&
             stmt.block.is_a?(Prism::BlockNode) && !tables.key?(name.unescaped)
        raise Unsupported, "unsupported table operation"
      end
      tables[name.unescaped] = stmt.block
    end
    targets.map do |table, column|
      block = tables[table]
      raise Unsupported, "missing table" unless block && block.parameters&.slice == "|t|"
      matches = block.body.body.select do |stmt|
        unless stmt.is_a?(Prism::CallNode) && stmt.receiver.is_a?(Prism::LocalVariableReadNode) &&
               stmt.receiver.name == :t && !stmt.block
          raise Unsupported, "dynamic column definition"
        end
        next false if stmt.name == :index
        key = stmt.arguments&.arguments&.first
        unless %i[string text boolean integer datetime time bigint].include?(stmt.name) && key.is_a?(Prism::StringNode)
          raise Unsupported, "unsupported column operation"
        end
        key.unescaped == column
      end
      call = matches.first
      unless matches.one? && call.name == :string && call.arguments.arguments.size == 1
        raise Unsupported, "expected one plain nullable string for #{table}.#{column}"
      end
      "⟨.string, none⟩"
    end
  end

  def report(root, destructive: false)
    issues = ReaderAudit.issues(root)
    raise Unsupported, issues.inspect unless issues.empty?
    users, docs = declarations(File.read(File.join(root, "db/schema.rb")))
    proof, user, path = ShowCall.certificate(root)
    proof = "import Columns\n" + proof + <<~LEAN
      def checkedColumns := Columns.database_to_branch stable#{user} stable#{path}
        (by decide) #{users} #{docs} rfl rfl
      #print axioms checkedColumns
    LEAN
    models = Constructor::MODELS + %w[Fields Lifetime Branch Show Columns]
    if destructive
      models.concat(%w[Substitution Bang])
      proof = "import Bang\n" + proof + <<~LEAN
        def checkedChange := Bang.verified_change stable#{user} stable#{path}
          (by decide) #{users} #{docs} rfl rfl
        #print axioms checkedChange
        #print axioms Bang.receiver_effect
      LEAN
    end
    Constructor.verify(proof, models: models)
    { columns: TARGETS, readers: ["User#github", "DocMethod#path"], assignment: "@branch",
      result: "::String", status: "conditional" }
  end
end

puts JSON.pretty_generate(Columns.report(ARGV.fetch(0))) if $PROGRAM_NAME == __FILE__
