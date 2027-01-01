# frozen_string_literal: true

# A loaded relation reads the mutated record. A fresh query still reads
# the pending status in the database. Saving before mutation stores paid.
SHOP = { "write" => {
  "Steepfile" => "target :app do\n  signature 'sig'\n  check 'app/models/enum_report.rb'\nend\n",
  "app/models/enum_report.rb" => <<~SRC
    class EnumReport
      def current
        row = Order.first!
        row.status = +"paid"
        row.status&.replace("other")
        row.status
      end
      def changed
        row = Order.first!
        current_on(row)
        row.status_change&.last
      end
      def pending
        row = Order.first!
        current_on(row)
        row.status_change_to_be_saved&.last
      end
      def previous
        row = Order.first!
        save_on(row)
        row.status_previous_change&.last
      end
      def saved
        row = Order.first!
        save_on(row)
        row.saved_change_to_status&.last
      end
      def save_on(row)
        value = +"paid"
        row.status = value
        row.save!
        value.replace("other")
      end
      def current_on(row)
        row.status = +"paid"
        row.status&.replace("other")
      end
      def list
        rows = Order.all.load
        current_on(rows.first!)
        rows.pluck(:status)
      end
      def one
        rows = Order.all.load
        current_on(rows.first!)
        rows.pick(:status)
      end
      def fresh = Order.pick(:status)
    end
  SRC
} }.freeze
CASES = %w[current changed pending previous saved list one fresh].map do |name|
  value = { "list" => '["other"]', "fresh" => '"pending"' }.fetch(name, '"other"')
  [name, nil, value, "EnumReport##{name}"]
end.freeze
