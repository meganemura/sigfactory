# More calls of `present`, for the built rule alone: they need a booted app.
# Each is [name, Ruby, signatures, the call], as in cases.rb. With no
# signatures, the object has the ones that `sigfactory rbs` writes.

E_IT = "class E < Grape::Entity; expose :id; expose :total; end"
E_EXTRA = "class E < Grape::Entity; expose :id; expose :extra; end"

APP_CASES = [
  # Objects the app defines, with no signature of its own
  ["plain: a class of the app", "class Row; def id = 1; def total = 2; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["control: plain, a name it lacks", "class Row; def id = 1; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: attr_reader", "class Row; attr_reader :id, :total; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: Struct.new", "Row = Struct.new(:id, :total)\n#{E_IT}", "", "present Row.new(1, 2), with: E"],
  ["plain: a class of Struct.new", "class Row < Struct.new(:id, :total); end\n#{E_IT}", "", "present Row.new(1, 2), with: E"],
  ["plain: Struct.new in a list", "Row = Struct.new(:id, :total)\n#{E_IT}", "", "present [Row.new(1, 2)], with: E"],
  ["plain: Data.define", "Row = Data.define(:id, :total)\n#{E_IT}", "", "present Row.new(id: 1, total: 2), with: E"],
  ["plain: delegate", "class In; def total = 2; end\nclass Row; def id = 1; delegate :total, to: :inner; def inner = In.new; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: def_delegators", "class In; def total = 2; end\nclass Row; extend Forwardable; def id = 1; def_delegators :inner, :total; def inner = In.new; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: delegate_missing_to", "class In; def total = 2; end\nclass Row; def id = 1; delegate_missing_to :inner; def inner = In.new; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: SimpleDelegator", "class In; def id = 1; def total = 2; end\nclass Row < SimpleDelegator; end\n#{E_IT}", "", "present Row.new(In.new), with: E"],
  ["plain: DelegateClass", "class In; def id = 1; def total = 2; end\nclass Row < DelegateClass(In); end\n#{E_IT}", "", "present Row.new(In.new), with: E"],
  ["plain: method_missing", "class Row; def id = 1; def method_missing(n, *) = n == :total ? 2 : super; def respond_to_missing?(n, *) = n == :total || super; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: define_method in a loop", "class Row; %i[id total].each { |n| define_method(n) { 1 } }; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: ActiveModel::Attributes", "class Row; include ActiveModel::Model; include ActiveModel::Attributes; attribute :id, :integer; attribute :total, :integer; end\n#{E_IT}", "", "present Row.new(id: 1), with: E"],
  ["plain: a module of the app", "module Priced; def total = 2; end\nclass Row; include Priced; def id = 1; end\n#{E_IT}", "", "present Row.new, with: E"],
  ["plain: extended with a module", "module Priced; def total = 2; end\nclass Row; def id = 1; end\n#{E_IT}", "", "present Row.new.extend(Priced), with: E"],
  ["plain: OrderedOptions", "#{E_IT}\ndef self.row = ActiveSupport::OrderedOptions.new.merge!(id: 1, total: 2)", "", "present MOD.row, with: E"],
  ["plain: InheritableOptions", E_IT, "", "present ActiveSupport::InheritableOptions.new(id: 1, total: 2), with: E"],
  ["plain: a hash with indifferent access", E_IT, "", "present({ id: 1, total: 2 }.with_indifferent_access, with: E)"],
  ["plain: params", E_IT, "", "present params, with: E"],
  ["plain: a Set", "Row = Struct.new(:id, :total)\n#{E_IT}", "", "present Set[Row.new(1, 2)], with: E"],
  ["plain: an enumerator", "Row = Struct.new(:id, :total)\n#{E_IT}", "", "present [Row.new(1, 2)].each, with: E"],
  ["plain: a lazy list", "Row = Struct.new(:id, :total)\n#{E_IT}", "", "present [Row.new(1, 2)].lazy, with: E"],

  # Records
  ["record: one", "class E < Grape::Entity; expose :id, :status, :note, :summary; end", "", "present Order.first, with: E"],
  ["record: a relation", "class E < Grape::Entity; expose :id, :status; end", "", "present Order.where(status: 'paid'), with: E"],
  ["record: find", "class E < Grape::Entity; expose :id, :status; end", "", "present Order.find(Order.first.id), with: E"],
  ["control: record, a misspelled column", "class E < Grape::Entity; expose :id, :statsu; end", "", "present Order.first, with: E"],
  ["control: relation, a misspelled column", "class E < Grape::Entity; expose :id, :statsu; end", "", "present Order.all, with: E"],
  ["record: an association under using:", "class L < Grape::Entity; expose :sku; end\nclass E < Grape::Entity; expose :line_items, using: L; end", "", "present Order.first, with: E"],
  ["control: association, a misspelled column", "class L < Grape::Entity; expose :skuu; end\nclass E < Grape::Entity; expose :line_items, using: L; end", "", "present Order.first, with: E"],
  ["record: a computed column", E_EXTRA, "", "present Order.select('orders.*, 3 AS extra'), with: E"],
  ["record: a computed column of one", E_EXTRA, "", "present Order.select('orders.*, 3 AS extra').first, with: E"],
  ["record: find_by_sql", E_EXTRA, "", "present Order.find_by_sql('select *, 3 AS extra from orders'), with: E"],
  ["record: a column of a join", "class E < Grape::Entity; expose :id, :sku; end", "", "present Order.joins(:line_items).select('orders.*, line_items.sku'), with: E"],
  ["record: map to hashes", "class E < Grape::Entity; expose :id, :n; end", "", "present Order.all.map { |o| { id: o.id, n: 1 } }, with: E"],
  ["record: flat_map of relations", "class L < Grape::Entity; expose :sku; end", "", "present Order.all.flat_map(&:line_items), with: L"],
  ["record: map to relations", "class L < Grape::Entity; expose :sku; end", "", "present Order.all.map(&:line_items), with: L"],
  ["record: group_by", "class E < Grape::Entity; expose :id; end", "", "present Order.all.group_by(&:status), with: E"],
  ["record: each with an index", "class E < Grape::Entity; expose :id; end", "", "present Order.all.to_a.first(2), with: E"],
  ["record: a scope of the app", "class E < Grape::Entity; expose :id, :status; end", "", "present Order.placed, with: E"],
  ["record: an alias of a column", "class E < Grape::Entity; expose :id, :remark, :gift_wrap; end", "", "present Order.first, with: E"],
  ["record: an enum's question", "class E < Grape::Entity; expose :paid?, as: :paid; end", "", "present Order.first, with: E"],
  ["record: a singleton method", "class E < Grape::Entity; expose :id, :extra; end", "", "o = Order.first; def o.extra = 1; present o, with: E"],
  ["record: a documented id of a class of the app", "class E < Grape::Entity; expose :id, documentation: { type: Integer }; end", "", "present Order.first, with: E"],
  ["record: a documented money", "class E < Grape::Entity; expose :total, documentation: { type: Integer }; end", "", "present Order.first, with: E"],
  ["record: a documented time as String", "class E < Grape::Entity; expose :created_at, documentation: { type: String }; end", "", "present Order.first, with: E"],
  ["record: a documented time as DateTime", "class E < Grape::Entity; expose :created_at, documentation: { type: DateTime }; end", "", "present Order.first, with: E"],
  ["control: documented, a String as Integer", "class E < Grape::Entity; expose :status, documentation: { type: Integer }; end", "", "present Order.first, with: E"],
  ["record: documented, a Json", "class E < Grape::Entity; expose :preferences, documentation: { type: 'Hash' }; end", "", "present Customer.first, with: E"],
  ["record: documented as an entity by name", "class E < Grape::Entity; expose :line_items, documentation: { type: 'LineItem', is_array: true }; end", "", "present Order.first, with: E"],

  # How the entity is named
  ["name: using: by its name", "class In; def mail = 1; end\nclass CE < Grape::Entity; expose :mail; end\nclass Row; def cust = In.new; end\nclass E < Grape::Entity; expose :cust, using: 'MOD::CE'; end", "", "present Row.new, with: E"],
  ["name: a constant that is an alias", "class Row; def id = 1; def total = 2; end\n#{E_IT}\nAlias = E", "", "present Row.new, with: Alias"],
  ["name: a constant that is another entity", "class Row; def id = 1; end\nclass Small < Grape::Entity; expose :id; end\nclass Outer; #{E_IT}; end\nE = Small", "", "present Row.new, with: E"],
  ["name: one constant found in the class first", "class Row; def id = 1; end\n#{E_IT}\nclass Api < Grape::API; class E < Grape::Entity; expose :id; end; end", "", "present Row.new, with: E"],
  ["name: an absolute one", "class Row; def id = 1; def total = 2; end\n#{E_IT}", "", "present Row.new, with: ::MOD::E"],
  ["name: over two lines", "class Row; def id = 1; end\n#{E_IT}", "", "present Row.new, only: [:id],\n  with: E"],
  ["name: two calls on a line", "class Row; def id = 1; end\nclass Small < Grape::Entity; expose :id; end\n#{E_IT}", "", "present(:a, Row.new, with: Small); present :b, Row.new, with: Small"],
  ["name: the entity's own names, Entity in the class", "class Row\n  def id = 1\n  class Entity < Grape::Entity; expose :id; end\nend", "", "present Row.new"],
  ["name: entity's own presenter by the class", "class Row\n  def id = 1\n  class Entity < Grape::Entity; expose :id; end\nend", "", "present [Row.new]"],
  ["name: narrowed by a test", "class Row; def id = 1; end\nclass Other; def id = 1; def total = 2; end\n#{E_IT}\ndef self.row = Other.new", "class Row\nend\nclass Other\n  def id: () -> Integer\n  def total: () -> Integer\nend\ndef self.row: () -> (Row | Other)", "r = MOD.row; r.is_a?(Other) ? present(r, with: E) : nil"],
  ["name: narrowed by respond_to?", "class Row; def id = 1; end\nclass Other; def id = 1; def total = 2; end\n#{E_IT}\ndef self.row = Row.new", "class Row\n  def id: () -> Integer\nend\nclass Other\n  def id: () -> Integer\n  def total: () -> Integer\nend\ndef self.row: () -> (Row | Other)", "r = MOD.row; r.respond_to?(:total) ? present(r, with: E) : nil"],
  ["name: with a default from the exposure", "class Row; def id = 1; end\nclass E < Grape::Entity; expose :id; expose :total, default: 3; end", "", "present Row.new, with: E"],
  ["name: a merge of the entity", "class Row; def id = 1; def more = { a: 1 }; end\nclass E < Grape::Entity; expose :id; expose :more, merge: true; end", "", "present Row.new, with: E"],
  ["name: expose of a hash's key by a block", "class Row; def id = 1; end\nclass E < Grape::Entity; expose :id; expose(:total) { |r, _| r.id }; end", "", "present Row.new, with: E"],
  ["name: a method of the entity", "class Row; def id = 1; end\nclass E < Grape::Entity; expose :id, :label; def label = object.id.to_s; end", "", "present Row.new, with: E"],
  ["name: a method of a module the entity includes", "class Row; def id = 1; end\nmodule Lab; def label = 1; end\nclass E < Grape::Entity; include Lab; expose :id, :label; end", "", "present Row.new, with: E"],
  ["name: attr_reader made late", "class Row; def id = 1; end\nclass E < Grape::Entity; expose :id, :label; end\nclass Row; define_method(:label) { 1 }; end", "", "present Row.new, with: E"],

  # The call itself, written another way
  ["call: on self, an entity not known", "class Row; def id = 1; end\nclass Small < Grape::Entity; expose :id; end\n#{E_IT}", "", "e = params[:x] ? E : Small; self.present Row.new, with: e"],
  ["call: on self, a splat", "class Row; def id = 1; end\n#{E_IT}", "", "opts = { only: [:id] }; self.present Row.new, with: E, **opts"],
  ["control: on self, a name it lacks", "class Row; def id = 1; end\n#{E_IT}", "", "self.present Row.new, with: E"],
  ["call: a hash in braces", "class Row; def id = 1; def total = 2; end\n#{E_IT}", "", "present(Row.new, { with: E })"],
  ["call: a class of another kind, named as an outer entity", "class Row; def id = 1; end\n#{E_IT}\nclass Api < Grape::API; class E; def self.represent(o, **) = { id: o.id }; end; end", "", "present Row.new, with: E"],
  ["call: a helper of the API", "class Row; def id = 1; def total = 2; end\n#{E_IT}", "", "r = Row.new; r && present(r, with: E)"],

  # Lists of lists: C6
  ["lists: two in a list", "class Row; def id = 1; def total = 2; end\n#{E_IT}", "", "present [[Row.new], [Row.new]], with: E"],
  ["lists: flat_map of a method's lists", "class Row; def id = 1; def total = 2; end\n#{E_IT}\nclass Page; def rows = [Row.new]; end", "class Row\n  def id: () -> Integer\n  def total: () -> Integer\nend\nclass Page\n  def rows: () -> Array[Row]\nend", "present [Page.new].flat_map(&:rows), with: E"],
  ["control: lists, a name it lacks", "class Row; def id = 1; end\n#{E_IT}", "", "present [[Row.new]], with: E"]
].freeze
