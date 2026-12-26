# A class method of a model that runs inside a relation of chosen columns,
# and reads the model through other code: an object's method, the block of
# the call, or a scope that the text writes another way. The values are what
# Active Record 8.1 gives at run time for one order in SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/projection.rb" => <<~RUBY,
      class Projection
        def full = Order.first!.id
        def deeper = Halfway.new.full

        def object = Order.select(:status).read_value
        def two_objects = Order.select(:status).read_deeper
      end
    RUBY
    "app/models/halfway.rb" => "class Halfway\n  def full = Order.first!.id\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "  belongs_to :customer", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.read_value = Projection.new.full
      def self.read_deeper = Projection.new.deeper
    RUBY
  ]
}.freeze
CASES = [
  ["an object that reads the model", nil, "nil", "Order.read_value"],
  ["an object that hands on to another", nil, "nil", "Order.read_deeper"],
  ["the object's method itself", nil, "nil", "Projection#full"]
].freeze
