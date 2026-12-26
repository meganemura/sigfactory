# A record of `select` whose first column is the primary key has its id,
# and a reader of a column that is left out raises, so such a query gives
# the model's relation. The values are what Active Record 8.1 gives at run
# time for one paid order in SQLite; a case whose expression raises there
# is written with a value of the type its reader has.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      def k0 = Order.select(:id, :status).first!.status
      def k1 = Order.where(status: "paid").select(:id, :status).order(:id).map(&:status)
      def k2 = orders.select(:id, :note).first!.note
      def k3 = Order.keyed.first!.note
      def k4 = Order.select(:id).count
      def k10 = Order.select(:status, :id).first!.id
      def k11 = Order.select("id", :status).first!.id
      def k12 = Order.select(:id, "NULL AS created_at").first!.created_at
      def k13 = Order.select(:id).reselect(:status).first!.id
      def k14 = Order.select(:id, :status).dup.first!.status
      def k15 = Order.select(:id).first!.dup.status
      def k16 = Order.select(:id).first!.dup.customer
      def k17(names) = Order.select(*names).first!.id
      def k18 = Order.select([:id, :status]).first!.status
      def k19 = Order.select(:id).merge(Order.select(:status)).first!.note
      def k20 = Order.select(:id, :status).extending(OddRows).first!
      def k21 = Order.select(:id).first!.becomes(Order).id.class

    RUBY
    ["app/models/order.rb", "  belongs_to :customer", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.keyed = where(status: "paid").select(:id, :note)
    RUBY
  ],
  "write" => { "app/models/odd_rows.rb" => "module OddRows\n  def first! = :odd\nend\n" }
}.freeze
CASES = [
  ["k0 the key and a column", nil, "\"paid\"", "Customer#k0"],
  ["k1 in a chain", nil, "[\"paid\"]", "Customer#k1"],
  ["k2 on an association", nil, "\"y\"", "Customer#k2"],
  ["k3 a class method", nil, "\"y\"", "Customer#k3"],
  ["k4 count", nil, "1", "Customer#k4"],
  ["k10 the key is not first", nil, "Object.new", "Customer#k10"],
  ["k11 the key as a String", nil, "Object.new", "Customer#k11"],
  ["k12 SQL beside the key", nil, "nil", "Customer#k12"],
  ["k13 reselect without the key", nil, "nil", "Customer#k13"],
  ["k14 a copy of the relation", nil, "\"paid\"", "Customer#k14"],
  ["k15 a copy of the record", nil, "nil", "Customer#k15"],
  ["k16 a copy of the record has no customer", nil, "nil", "Customer#k16"],
  ["k17 names the text does not show", nil, "nil", "Customer#k17"],
  ["k18 a list of names", nil, "\"paid\"", "Customer#k18"],
  ["k19 merge", nil, "\"y\"", "Customer#k19"],
  ["k20 a module on the relation", nil, ":odd", "Customer#k20"],
  ["k21 becomes", nil, "Object", "Customer#k21"]
].freeze
