# frozen_string_literal: true

# Changes, saves, and reloads a record on a table of its own in memory, and
# counts its rows in SQL. It hands the contract the class each call gave. It
# loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("changes_and_counts", application: false, plan: :required) do |check|
  require "active_record"

  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define { create_table(:sigfactory_changed_rows) { |t| t.string :label } }
  row = Class.new(ActiveRecord::Base) do
    def self.name = "SigfactoryChangedRow"
    self.table_name = "sigfactory_changed_rows"
  end
  kind = lambda do |value|
    { ActiveSupport::HashWithIndifferentAccess => "tracked", Hash => "plain", Integer => "integer" }.fetch(value.class, "other")
  end

  check.observing do
    held = row.new(label: "a")
    classes = { "changes_of_a_new_record" => held.changes, "previous_changes_of_a_new_record" => held.previous_changes }
    held.save!
    classes.merge!("changes_of_a_saved_record" => held.changes, "previous_changes_after_a_save" => held.previous_changes, "saved_changes_after_a_save" => held.saved_changes)
    check.holds("the changes of the last save name the column") { held.saved_changes["label"] == [nil, "a"] && held.previous_changes == held.saved_changes }
    classes["saved_changes_after_a_reload"] = held.reload.saved_changes
    table = "sigfactory_changed_rows"
    classes.merge!("count_by_sql" => row.count_by_sql(["SELECT COUNT(*) FROM #{table} WHERE label = ?", "a"]), "count_by_sql_of_a_text" => row.count_by_sql("SELECT label FROM #{table}"),
      "count_by_sql_of_no_row" => row.count_by_sql("SELECT id FROM #{table} WHERE label = 'b'"))
    check.saw(classes: classes.transform_values(&kind))
    check.holds("the count is the number of rows, and 0 for a text or no row") { classes.values_at("count_by_sql", "count_by_sql_of_a_text", "count_by_sql_of_no_row") == [1, 0, 0] }
  end
end
