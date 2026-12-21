# frozen_string_literal: true

require_relative "relation_first"
require_relative "reload_source"

# These are fixed fixture methods. Never evaluate source supplied to the CLI.
module RefreshBefore
  extend self
  def view(scope, held)
    result = begin
      scope.reset.first!
    rescue ActiveRecord::RecordNotFound
      nil
    end
    [result&.marker, held.marker, scope.first&.marker, held == result, held.equal?(result)]
  end
end

module RefreshAfter
  extend self
  def view(scope, held)
    result = begin
      held.reload
    rescue ActiveRecord::RecordNotFound
      nil
    end
    [result&.marker, held.marker, scope.first&.marker, held == result, held.equal?(result)]
  end
end

modules = [RefreshBefore, RefreshAfter]
asts = Prism.parse_file(__FILE__).value.statements.body.grep(Prism::ModuleNode)
sources = asts.map { |node| node.body.body.grep(Prism::DefNode).fetch(0).slice }
report = ReloadSource.compare(*sources)
raise unless report[:status] == :changed_return
FirstTrial.establish_connection(adapter: "sqlite3", database: ":memory:")
FirstTrial.connection.create_table(:first_trials) { |t| t.integer :marker, null: false }
report.fetch(:cases).each do |kind, diff|
  db = {missing: nil, same_marker: 5, different_marker: 6}.fetch(kind)
  before, after = modules.map do |mod|
    FirstTrial.delete_all
    FirstTrial.create!(marker: db) if db
    scope = FirstTrial.order(:id)
    held = nil
    FirstTrial.transaction do
      db ? scope.update_all(marker: 5) : scope.insert_all([{marker: 5}])
      held = scope.first!
      raise ActiveRecord::Rollback
    end
    mod.view(scope, held)
  end
  keys = ReloadSource::EXPRESSIONS.values
  changed = keys.each_index.filter_map { |i| keys[i] if before.fetch(i) != after.fetch(i) }
  raise unless changed == diff.fetch(:changed)
  puts "#{kind} changed #{changed.inspect}"
end
