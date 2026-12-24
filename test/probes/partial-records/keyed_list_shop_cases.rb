# A relation of `select(:id, ...)` whose own list of columns code changes.
# Each gives nil where the columns say an id or a status.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      def p1 = Order.select(:id, :status).tap { |all| all.select_values.shift }.first!.id
      def p2 = Order.select(:id, :status).tap { |all| all.select_values << Arel.sql("NULL AS status") }.first!.status
      def p3
        all = Order.select(:id, :status)
        all.select_values.delete(:id)
        all.first!.id
      end
      def p4 = Order.select(:id).tap { |all| all.select_values.concat(["NULL AS id"]) }.first!.id
      def p5 = Order.select(:id).tap { |all| all.select_values.replace([:status]) }.first!.id
      def p6 = Order.select(:id, :status).tap { |all| all.public_send(:select_values).shift }.first!.id
      def p7 = Order.select(:id, :status).tap { |all| all.select_values.tap(&:shift) }.first!.id

    RUBY
  ]
}.freeze
CASES = (1..7).map { ["p#{_1} the list changed in place", nil, "nil", "Customer#p#{_1}"] }.freeze
