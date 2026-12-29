# frozen_string_literal: true

# Runs insert_all and upsert_all on a table of its own in memory that holds
# two rows, with rows that are new, with rows whose key is there, with a
# name that is no column, and with rows of other names, and hands the
# contract the rows of each result and the table after it.

require_relative "../../../conformance"

module SigfactoryBulkInserts; end

Contracts::Conformance.run("bulk_inserts", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_bulk_rows, primary_key: :code) { |t| t.integer :label }
  model = SigfactoryBulkInserts.const_set(:Row, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_bulk_rows" })
  check.table(:sigfactory_indexed_rows, primary_key: :code) { |t| t.integer :label, index: { unique: true } }
  indexed = SigfactoryBulkInserts.const_set(:Indexed, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_indexed_rows" })
  check.table(:sigfactory_timed_rows, primary_key: :code) { |t| t.integer :label; t.timestamps }
  timed = SigfactoryBulkInserts.const_set(:Timed, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_timed_rows" })
  given = {
    "nothing" => [], "new" => [{ code: 3, label: 5 }, { code: 4, label: 6 }], "one is there" => [{ code: 2, label: 5 }, { code: 3, label: 6 }],
    "both are there" => [{ code: 1, label: 5 }, { code: 2, label: 6 }], "no such column" => [{ code: 3, colour: 5 }],
    "other names in the second" => [{ code: 3, label: 5 }, { code: 4 }]
  }
  fill = lambda do
    model.delete_all
    model.insert_all!([{ code: 1, label: 9 }, { code: 2, label: 9 }])
  end

  results = check.observing do
    check.holds("a call that writes gives a Result with the key of each row, and one that asks for no rows gives a Result too") do
      fill.()
      written, silent = model.insert_all([{ code: 3, label: 1 }]), model.insert_all([{ code: 4, label: 1 }], returning: false)
      [written, silent].all?(ActiveRecord::Result) && written.columns == ["code"] && silent.rows == []
    end
    check.holds("upsert_all of the key alone leaves a key out that is there, and with returning: false it gives no row") do
      fill.()
      [model.upsert_all([{ code: 1 }, { code: 3 }]).rows, model.upsert_all([{ code: 1, label: 5 }], returning: false).rows, model.find(1).label] == [[[3]], [], 5]
    end
    check.holds("with another unique index, insert_all leaves a row out that conflicts there, and upsert_all raises") do
      indexed.insert_all!([{ code: 1, label: 9 }])
      indexed.insert_all([{ code: 2, label: 9 }]).rows == [] && begin
        indexed.upsert_all([{ code: 2, label: 9 }])
        false
      rescue ActiveRecord::RecordNotUnique
        true
      end
    end
    check.holds("one row may give a timestamp and the next may not") do
      at = Time.utc(2030, 1, 2)
      timed.insert_all([{ code: 1, label: 5 }, { code: 2, label: 6, created_at: at }]).rows == [[1], [2]] &&
        timed.upsert_all([{ code: 1, label: 7, created_at: at }, { code: 2, label: 8 }]).rows == [[1], [2]] && timed.order(:code).pluck(:label) == [7, 8]
    end
    check.holds("an unknown name in a later row alone raises as other columns do") do
      [{ code: 4, colour: 6 }, { code: 4, label: 6, colour: 6 }].product(%i[insert_all upsert_all]).all? do |second, method|
        model.public_send(method, [{ code: 3, label: 5 }, second])
        false
      rescue ArgumentError
        true
      end
    end
    check.holds("a relation takes both, and hands on what its where says") do
      fill.()
      model.where(label: 7).insert_all([{ code: 3 }]).instance_of?(ActiveRecord::Result) && model.find(3).label == 7
    end
    check.holds("update_all with a name that is no attribute raises another error than these two do") do
      model.update_all(colour: 5)
      false
    rescue ActiveRecord::StatementInvalid
      true
    end
    %w[insert_all upsert_all].to_h do |method|
      rows = given.transform_values do |attributes|
        fill.()
        result = begin
          made = model.public_send(method, attributes)
          made.instance_of?(ActiveRecord::Result) ? made.rows.flatten.sort : made.class.name
        rescue ActiveModel::UnknownAttributeError
          "noColumn"
        rescue ArgumentError
          "uneven"
        end
        [result, model.order(:code).pluck(:code, :label)]
      end
      [method, rows]
    end
  end
  check.saw(results:)
end
