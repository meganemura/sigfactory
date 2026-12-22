# Requests through `present x, with: Entity` that work, held against the
# interface that the names of the entity would give the object.
#
# Each case is [name, Ruby, signatures, the call, other]. `write.rb` runs the
# request for real and writes the same call for the checker. A case that works
# and that the checker refuses is a false finding. The controls call a name
# the object does not have.

ORDER = "class Order; def id = 1; def total = 2; end\nclass E < Grape::Entity; expose :id; expose :total; end"
ORDER_SIG = "class Order\n  def id: () -> Integer\n  def total: () -> Integer\nend"
LACKS = "class Order; def id = 1; end\nclass E < Grape::Entity; expose :id; expose :total; end"
LACKS_SIG = "class Order\n  def id: () -> Integer\nend"

CASES = [
  ["control: works", ORDER, ORDER_SIG, "present Order.new, with: E"],
  ["control: a name the object lacks", LACKS, LACKS_SIG, "present Order.new, with: E"],
  ["control: the same in an array", LACKS, LACKS_SIG, "present [Order.new], with: E"],
  ["control: the same under a key", LACKS, LACKS_SIG, "present :order, Order.new, with: E"],
  ["control: the same under using:",
   "class Cust; end\nclass Order; def cust = Cust.new; end\nclass CE < Grape::Entity; expose :mail; end\nclass E < Grape::Entity; expose :cust, using: CE; end",
   "class Cust\nend\nclass Order\n  def cust: () -> Cust\nend", "present Order.new, with: E"],

  # What an array holds
  ["array of hashes", ORDER, ORDER_SIG, "present [{ id: 1, total: 2 }], with: E"],
  ["array of an order and a hash", ORDER, ORDER_SIG, "present [Order.new, { id: 1 }], with: E"],
  ["array with a nil", ORDER, ORDER_SIG, "present [Order.new, nil], with: E"],
  ["array from filter over nils", "#{ORDER}\ndef self.rows = [Order.new, nil]", "#{ORDER_SIG}\ndef self.rows: () -> Array[Order?]", "present MOD.rows, with: E"],
  ["empty array", ORDER, ORDER_SIG, "present [], with: E"],
  ["array of OpenStructs", ORDER, ORDER_SIG, "present [OpenStruct.new(id: 1)], with: E"],
  ["one OpenStruct", ORDER, ORDER_SIG, "present OpenStruct.new(id: 1), with: E"],
  ["one hash", ORDER, ORDER_SIG, "present({ id: 1 }, with: E)"],
  ["using: over an array of hashes",
   "class Order; def rows = [{ mail: 1 }]; end\nclass CE < Grape::Entity; expose :mail; end\nclass E < Grape::Entity; expose :rows, using: CE; end",
   "class Order\n  def rows: () -> Array[Hash[Symbol, Integer]]\nend", "present Order.new, with: E"],
  ["using: over an OpenStruct",
   "class Order; def rows = OpenStruct.new(mail: 1); end\nclass CE < Grape::Entity; expose :mail; end\nclass E < Grape::Entity; expose :rows, using: CE; end",
   "class Order\n  def rows: () -> OpenStruct\nend", "present Order.new, with: E"],
  ["using: an entity of itself",
   "class Node; def initialize(kids) = @kids = kids; def kids = @kids; end\nclass E < Grape::Entity; expose :kids, using: self; end",
   "class Node\n  def initialize: (Array[Node]) -> void\n  def kids: () -> Array[Node]\nend", "present Node.new([Node.new([])]), with: E"],

  # How with: is given
  ["with: one of two", "#{ORDER}\nclass F < Grape::Entity; expose :id; end", ORDER_SIG, "present Order.new, with: (params[:x] ? E : F)"],
  ["with: a local", ORDER, ORDER_SIG, "e = E; present Order.new, with: e"],
  ["with: typed Class", "#{ORDER}\ndef self.entity = E", "#{ORDER_SIG}\ndef self.entity: () -> Class", "present Order.new, with: MOD.entity"],
  ["with: typed as the parent, a child that unexposes",
   "#{LACKS}\nclass Small < E; unexpose :total; end\ndef self.entity = Small", "#{LACKS_SIG}\ndef self.entity: () -> singleton(E)", "present Order.new, with: MOD.entity"],
  ["with: a child that unexposes", "#{LACKS}\nclass Small < E; unexpose :total; end", LACKS_SIG, "present Order.new, with: Small"],
  ["with: nil", ORDER, ORDER_SIG, "present 1, with: nil"],
  ["with: a representer of another kind", "#{LACKS}\nclass Rep; def self.represent(o, **) = { id: o.id }; end", "#{LACKS_SIG}", "present Order.new, with: Rep"],
  ["only: in a splat", LACKS, LACKS_SIG, "opts = { only: [:id] }; present Order.new, with: E, **opts"],
  ["with: in a splat", ORDER, ORDER_SIG, "opts = { with: E }; present Order.new, **opts"],
  ["arguments in a splat", ORDER, ORDER_SIG, "args = [:order, Order.new]; present(*args, with: E)"],
  ["only: nested", LACKS, LACKS_SIG, "present Order.new, with: E, only: [:id]"],
  ["root:", ORDER, ORDER_SIG, "present Order.new, with: E, root: 'order'"],
  ["a string and an object", ORDER, ORDER_SIG, "present Order.new, with: E, type: :full"],
  ["no with:, an option", ORDER, ORDER_SIG, "present({ a: 1 }, user: 1)"],
  ["no with:", ORDER, ORDER_SIG, "present :n, 1"],

  # Objects that answer more than their class says
  ["SimpleDelegator", "#{ORDER}\nclass Dec < SimpleDelegator; end", "#{ORDER_SIG}\nclass Dec < SimpleDelegator\nend", "present Dec.new(Order.new), with: E"],
  ["method_missing", "class Order; def method_missing(n, *) = n == :id ? 1 : super; def respond_to_missing?(n, *) = n == :id || super; end\nclass E < Grape::Entity; expose :id; end",
   "class Order\n  def method_missing: (*untyped) -> untyped\n  def respond_to_missing?: (*untyped) -> untyped\nend", "present Order.new, with: E"],
  ["a singleton method", "#{LACKS}\ndef self.row = Order.new.tap { |o| def o.total = 2 }", "#{LACKS_SIG}\ndef self.row: () -> Order", "present MOD.row, with: E"],
  ["a private method", "class Order; private def id = 1; end\nclass E < Grape::Entity; expose :id; end", "class Order\n  private def id: () -> Integer\nend", "present Order.new, with: E"],
  ["a protected method", "class Order; protected def id = 1; end\nclass E < Grape::Entity; expose :id; end", "class Order\n  def id: () -> Integer\nend", "present Order.new, with: E"],
  ["an optional argument", "class Order; def id(a = 1, b: 2) = a; end\nclass E < Grape::Entity; expose :id; end", "class Order\n  def id: (?Integer, ?b: Integer) -> Integer\nend", "present Order.new, with: E"],
  ["an optional block", "class Order; def id = block_given? ? 1 : 2; end\nclass E < Grape::Entity; expose :id; end", "class Order\n  def id: () ?{ (untyped) -> untyped } -> Integer\nend", "present Order.new, with: E"],
  ["a reader of two overloads", "class Order; def id(a = nil) = 1; end\nclass E < Grape::Entity; expose :id; end", "class Order\n  def id: (Integer) -> String\n        | () -> Integer\nend", "present Order.new, with: E"],
  ["an object typed as a union", "#{ORDER}\nclass Other; def id = 1; def total = 1; end", "#{ORDER_SIG}\nclass Other\n  def id: () -> Integer\n  def total: () -> Integer\nend", "present (params[:x] ? Order.new : Other.new), with: E"],
  ["one or many", ORDER, ORDER_SIG, "present (params[:x] ? Order.new : [Order.new]), with: E"],
  ["false", ORDER, ORDER_SIG, "present (params[:x] ? Order.new : nil), with: E"],
  ["a class as the object", "class Order; def self.id = 1; end\nclass E < Grape::Entity; expose :id; end", "class Order\n  def self.id: () -> Integer\nend", "present Order, with: E"],

  # Names that a working request does not read
  ["two nestings of one key, both read",
   "class Order; def id = 1; end\nclass E < Grape::Entity\n  expose(:a) { expose :total }\n  expose(:a) { expose :id }\nend", LACKS_SIG, "present Order.new, with: E"],
  ["nestings of one key dropped for a later plain name",
   "class Order; def id = 1; def a = 1; end\nclass E < Grape::Entity\n  expose(:a) { expose :total }\n  expose(:a) { expose :id }\n  expose :a\nend", "class Order\n  def id: () -> Integer\n  def a: () -> Integer\nend", "present Order.new, with: E"],
  ["a later key made by a proc",
   "class Order; def id = 1; def a = 1; end\nclass E < Grape::Entity\n  expose :total, as: :a\n  expose(:x) { expose :id }\n  expose(:x) { expose :a }\n  expose :id, as: ->(_, *) { :a }\nend", LACKS_SIG, "present Order.new, with: E"],
  ["override:", "class Order; def id = 1; end\nclass E < Grape::Entity; expose :total; expose(:total, override: true) { |_, _| 1 }; end", LACKS_SIG, "present Order.new, with: E"],
  ["if: on a nesting around", "class Order; def id = 1; end\nclass E < Grape::Entity; expose(:a, if: ->(_, _) { false }) { expose :total }; expose :id; end", LACKS_SIG, "present Order.new, with: E"],
  ["if: on the outer of two nestings", "class Order; def id = 1; end\nclass E < Grape::Entity; expose(:a, if: { x: 1 }) { expose(:b) { expose :total } }; expose :id; end", LACKS_SIG, "present Order.new, with: E"],
  ["to_json of the entity", "class Order; def id = 1; end\nclass E < Grape::Entity; expose :id; expose :total; def to_json(*) = { id: object.id }.to_json; end", LACKS_SIG, "present Order.new, with: E"],
  ["serializable_hash with only:", "class Order; def id = 1; end\nclass E < Grape::Entity; expose :id; expose :total; def serializable_hash(o = {}) = super({ only: [:id] }); end", LACKS_SIG, "present Order.new, with: E"],
  ["a module that wraps represent", "class Order; def id = 1; end\nmodule Thin; def represent(o, opts = {}) = super(o, opts.merge(only: [:id])); end\nclass E < Grape::Entity; extend Thin; expose :id; expose :total; end", LACKS_SIG, "present Order.new, with: E"],
  ["options= of the entity", "class Order; def id = 1; end\nclass E < Grape::Entity; expose :id; expose :total; def options = Grape::Entity::Options.new(only: [:id]); end", LACKS_SIG, "present Order.new, with: E"],
  ["object of the entity is another", "class Order; def id = 1; end\nclass E < Grape::Entity; expose :total; def delegator = Grape::Entity::Delegator.new({ total: 1 }); end", LACKS_SIG, "present Order.new, with: E"],
  ["a delegator of the app's own", "class Order; def id = 1; end\nclass E < Grape::Entity; expose :total; def initialize(o, *) = super({ total: 1 }); end", LACKS_SIG, "present Order.new, with: E"],
  ["the format is txt", LACKS, LACKS_SIG, "present Order.new, with: E", { head: "content_type :txt, 'text/plain'; format :txt" }],
  ["a formatter of the API", LACKS, LACKS_SIG, "present Order.new, with: E", { head: "formatter :json, ->(o, _) { o.object.id.to_s }" }],
  ["the body replaced after", LACKS, LACKS_SIG, "present Order.new, with: E; body({ ok: 1 })"],
  ["return_no_content after", LACKS, LACKS_SIG, "present Order.new, with: E; body false"],

  # Documented types
  *{ "String" => { "URI::Generic" => "URI('http://a.b')", "Pathname" => "Pathname('/a')", "IPAddr" => "IPAddr.new('1.1.1.1')", "Range" => "(1..2)", "Regexp" => "/a/", "Rational" => "Rational(1, 2)",
                   "StandardError" => "StandardError.new('x')", "Module" => "Comparable", "Integer" => "1" },
     "Integer" => { "ActiveSupport::Duration" => "5.minutes", "String" => "'1'", "Float" => "1.0" },
     "Float" => { "Integer" => "1", "BigDecimal" => "BigDecimal('1')" },
     "Time" => { "ActiveSupport::TimeWithZone" => "Time.now.in_time_zone('UTC')", "Date" => "Date.today", "Time" => "Time.now", "Integer" => "1" },
     "Date" => { "DateTime" => "DateTime.now" } }.flat_map { |type, values|
       values.map { |klass, value|
         ["documented #{type}, the value a #{klass} (#{%w[Integer String Float].include?(klass) ? "as JSON:" : "JSON"} see the body)",
          "class Order; def v = #{value}; end\nclass E < Grape::Entity; expose :v, documentation: { type: #{type} }; end",
          "class Order\n  def v: () -> #{klass}\nend", "present Order.new, with: E"] } }
].freeze
