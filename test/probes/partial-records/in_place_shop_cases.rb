# A relation that the code gives other columns in place. It stays the same
# object under every name, so no line shows which reads come after it. One
# form takes the types of the columns away from the whole app, so the
# controls are those of select_shop_cases.rb. The values are what Active
# Record 8.1 gives at run time for one order in SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def s0
        rows = Order.all
        rows.reselect!(:status)
        rows.first!.id
      end
      def s1
        rows = Order.all
        other = rows
        other.reselect!(:status)
        rows.first!.id
      end
      def s2 = Order.all.tap { |rows| rows._select!(:status) }.first!.id
      def s3 = Order.all.tap { |rows| rows.select_values = [:status] }.first!.id
      def s4 = Order.all.tap { |rows| rows.merge!(Order.select(:status)) }.first!.id
      def s5 = Order.all.tap { |rows| rows.merge!(select: [:status]) }.first!.id
      def s6 = Order.all.tap { |rows| rows.public_send(:reselect!, :status) }.first!.id
      def s7 = Order.all.tap { |rows| rows.from!("(SELECT 1 AS other) orders") }.first!.id
      def s8 = Order.all.tap { |rows| rows.reselect!(:id) }.first!.status_was

    RUBY
  ]
}.freeze
CASES = [
  ["s0 reselect!", nil, "nil", "Customer#s0"],
  ["s1 reselect! by another name", nil, "nil", "Customer#s1"],
  ["s2 _select!", nil, "nil", "Customer#s2"],
  ["s3 select_values=", nil, "nil", "Customer#s3"],
  ["s4 merge! of a select", nil, "nil", "Customer#s4"],
  ["s5 merge! of a hash", nil, "nil", "Customer#s5"],
  ["s6 a send of the name", nil, "nil", "Customer#s6"],
  ["s7 from!", nil, "nil", "Customer#s7"],
  ["s8 status_was of a column left out", nil, "Object.new", "Customer#s8"]
].freeze
