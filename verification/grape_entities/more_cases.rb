# A third set, for C7 and C8 of the built rule: objects that answer more than
# their class shows, one step inside the object, and names that a query gives.
# The names that queries give are collected over the whole app, so each case
# here has a name of its own, and MORE=1 runs these cases alone.

entity = ->(*names) { "class E < Grape::Entity; expose #{names.map { ":#{_1}" }.join(", ")}; end" }
under = ->(name, *names) { "class I < Grape::Entity; expose #{names.map { ":#{_1}" }.join(", ")}; end\nclass E < Grape::Entity; expose :#{name}, using: I; end" }
big = ->(line) { "class Big < Order; self.table_name = 'orders'; #{line}; end" }

MORE_CASES = [
  # C8: a name from a query that no text spells as a word of it
  ["query: another table's star", entity.(:id, :email), "", "present Order.joins(:customer).select('orders.*, customers.*'), with: E"],
  ["query: a bare star over a join", entity.(:id, :carrier), "", "present Order.joins('CROSS JOIN tracking_shipments').select('*'), with: E"],
  ["query: find_by_sql with a star", entity.(:id, :place), "", "present Order.find_by_sql('select * from orders cross join tracking_scans'), with: E"],
  ["query: an interpolated name", entity.(:id, :paid_count), "", "present Order.select('orders.*', *%w[paid].map { |s| \"3 AS \#{s}_count\" }), with: E"],
  ["query: a name in a method", "#{entity.(:id, :extra_a)}\ndef self.name_it(n) = Order.select(\"orders.*, 3 AS \#{n}\")", "", "present MOD.name_it(:extra_a), with: E"],
  ["query: a constant list without AS", "#{entity.(:id, :extra_b)}\nCOLS = ['orders.*', '3 extra_b'].freeze", "", "present Order.select(*COLS), with: E"],
  ["query: arel's as", entity.(:id, :extra_c), "", "present Order.select(Order.arel_table[:id], Order.arel_table[:id].as('extra_c')), with: E"],
  ["query: a hash with an alias", entity.(:id, :extra_d), "", "present Order.select(:id, status: :extra_d), with: E"],
  ["query: a subquery in from", entity.(:id, :extra_e), "", "present Order.from('(select *, 3 extra_e from orders) orders'), with: E"],
  ["query: a list with nil of it", entity.(:id, :extra_f), "", "present [Order.select('orders.*, 3 AS extra_f').first, nil], with: E"],
  ["query: groups of it", entity.(:id, :extra_g), "", "present Order.select('orders.*, 3 AS extra_g').group_by(&:status).values, with: E"],
  ["query: one of two classes", "class Row; def id = 1; def extra_h = 2; end\n#{entity.(:id, :extra_h)}", "", "present (params[:x] ? Row.new : Order.select('orders.*, 3 AS extra_h').first), with: E"],
  ["query: inside a plain object", "class Row; def list = Order.select('orders.*, 3 AS extra_i').to_a; end\n#{under.(:list, :id, :extra_i)}", "class Row\n  def list: () -> Array[::Order]\nend", "present Row.new, with: E"],
  ["query: inside a method of a record", "#{big.("def list = Order.select('orders.*, 3 AS extra_j').to_a")}\n#{under.(:list, :id, :extra_j)}", "class Big\n  def list: () -> Array[::Order]\nend", "present Big.first, with: E"],
  ["control: a star, a name of no table", entity.(:id, :emial), "", "present Order.joins(:customer).select('orders.*, customers.*'), with: E"],

  # C7: one step inside
  ["inside: a SimpleDelegator from a plain object", "class In; def extra_k = 1; end\nclass Wrap < SimpleDelegator; end\nclass Row; def owner = Wrap.new(In.new); end\n#{under.(:owner, :extra_k)}", "", "present Row.new, with: E"],
  ["inside: the same, with a signature", "class In; def extra_k = 1; end\nclass Wrap < SimpleDelegator; end\nclass Row; def owner = Wrap.new(In.new); end\n#{under.(:owner, :extra_k)}", "class Row\n  def owner: () -> Wrap\nend", "present Row.new, with: E"],
  ["inside: from a method of a record", "class Wrap < SimpleDelegator; def note2 = 1; end\n#{big.("def wrapped = Wrap.new(self)")}\n#{under.(:wrapped, :id, :note2, :total)}", "class Big\n  def wrapped: () -> Wrap\nend", "present Big.first, with: E"],
  ["inside: a list of them", "class In; def extra_k = 1; end\nclass Wrap < SimpleDelegator; end\nclass Row; def owners = [Wrap.new(In.new)]; end\n#{under.(:owners, :extra_k)}", "class Row\n  def owners: () -> Array[Wrap]\nend", "present [Row.new, nil], with: E"],
  ["answering: a list with nil of them", "class In; def extra_k = 1; end\nclass Wrap < SimpleDelegator; end\n#{entity.(:extra_k)}", "", "present [Wrap.new(In.new), nil], with: E"],
  ["answering: map to them", "class Wrap < SimpleDelegator; def note3 = 1; end\n#{entity.(:id, :note3, :total)}", "", "present Order.all.map { |o| Wrap.new(o) }, with: E"],
  ["answering: map, one of two", "class Wrap < SimpleDelegator; end\n#{entity.(:id, :total)}", "", "present Order.all.map { |o| o.total > 0 ? Wrap.new(o) : o }, with: E"],
  ["answering: a child of the declared class", "class Base; def id = 1; end\nclass Kid < Base; def method_missing(n, *) = n == :extra_l ? 1 : super; def respond_to_missing?(*) = true; end\n#{entity.(:id, :extra_l)}\ndef self.row = Kid.new", "class Base\n  def id: () -> Integer\nend\nclass Kid < Base\nend\ndef self.row: () -> Base", "present MOD.row, with: E"],
  ["answering: a child that has the method", "class Base; def id = 1; end\nclass Kid < Base; def extra_m = 1; end\n#{entity.(:id, :extra_m)}\ndef self.row = Kid.new", "class Base\n  def id: () -> Integer\nend\nclass Kid < Base\n  def extra_m: () -> Integer\nend\ndef self.row: () -> Base", "present MOD.row, with: E"],

  # What Active Record gives a model
  ["model: changes of a column", entity.(:note_was, :note_changed?, :note_in_database, :note_before_type_cast, :saved_change_to_note?, :note_previously_changed?), "", "present Order.first, with: E"],
  ["model: what associations give", entity.(:line_item_ids, :customer_id, :reload_customer, :customer_changed?), "", "present Order.first, with: E"],
  ["model: what every record gives", entity.(:cache_key, :to_param, :persisted?, :attribute_names, :errors, :model_name, :to_gid_param), "", "present Order.first, with: E"],
  ["model: attribute", "#{big.("attribute :extra_n, :integer")}\n#{entity.(:id, :extra_n)}", "", "present Big.first, with: E"],
  ["model: attr_accessor", "#{big.("attr_accessor :extra_o")}\n#{entity.(:id, :extra_o)}", "", "present Big.first, with: E"],
  ["model: store_accessor", "class Cust < Customer; self.table_name = 'customers'; store_accessor :preferences, :extra_p; end\n#{entity.(:id, :extra_p)}", "", "Cust.create!(name: 'x'); present Cust.first, with: E"],
  ["model: alias_attribute", "#{big.("alias_attribute :extra_q, :note")}\n#{entity.(:id, :extra_q)}", "", "present Big.first, with: E"],
  ["model: delegate with a prefix", "#{big.("delegate :email, to: :customer, prefix: true")}\n#{entity.(:id, :customer_email)}", "", "present Big.first, with: E"],
  ["model: a class_attribute", "#{big.("class_attribute :extra_r, default: 1")}\n#{entity.(:id, :extra_r)}", "", "present Big.first, with: E"],
  ["model: a predicate of a query method", "#{big.("scope :big, -> { where('total > 0') }")}\n#{entity.(:id, :total?, :note?)}", "", "present Big.big, with: E"],
  ["model: a module mixed in at boot", "module Extra; def extra_s = 1; end\n#{big.("include Extra")}\n#{entity.(:id, :extra_s)}", "", "present Big.first, with: E"],
  ["model: a row of a child table class", "#{big.("def extra_t = 1")}\n#{entity.(:id, :extra_t)}", "", "present Order.first.becomes(Big), with: E"],
  ["model: the class itself", entity.(:table_name, :primary_key), "", "present Order, with: E"],
  ["control: a model, a name it lacks", "#{big.("attr_accessor :extra_u")}\n#{entity.(:id, :extra_v)}", "", "present Big.first, with: E"],

  # Objects of Ruby and of libraries
  ["library: an exception", entity.(:message, :backtrace, :full_message, :detailed_message), "", "present ArgumentError.new('x'), with: E"],
  ["library: a URI", entity.(:host, :port, :path, :scheme, :request_uri), "", "present URI.parse('http://a.example/b'), with: E"],
  ["library: a date with Active Support", entity.(:year, :beginning_of_month, :to_fs, :iso8601), "", "present Date.today, with: E"],
  ["library: a time in a zone", entity.(:year, :zone, :utc_offset, :beginning_of_day), "", "present Time.current, with: E"],
  ["library: a duration", entity.(:value, :parts, :in_minutes, :iso8601), "", "present 1.day, with: E"],
  ["library: errors of a record", entity.(:full_messages, :messages, :count), "", "present Order.new.tap(&:valid?).errors, with: E"],
  ["library: an error of a record", entity.(:attribute, :type, :full_message), "", "present Order.new.tap(&:valid?).errors.first, with: E"],
  ["library: a column", entity.(:name, :sql_type, :default, :null), "", "present Order.columns.first, with: E"],
  ["library: the request", entity.(:ip, :request_method, :path_info, :user_agent), "", "present request, with: E"],
  ["library: a Rational", entity.(:numerator, :denominator), "", "present Rational(1, 2), with: E"],
  ["library: a match", entity.(:pre_match, :post_match, :names), "", "present 'abc'.match(/b/), with: E"],
  ["library: a file's stat", entity.(:size, :mtime, :mode, :size?), "", "present File.stat('Gemfile'), with: E"],
  ["library: a class of the app over a library's", "class Fail < StandardError; def code = 1; end\n#{entity.(:message, :code)}", "", "present Fail.new('x'), with: E"],
  ["library: a rescued error", "class Fail2 < StandardError; def code2 = 1; end\n#{entity.(:message, :code2)}", "", "begin; raise Fail2, 'x'; rescue Fail2 => e; present e, with: E; end"],
  ["control: library, a name it lacks", entity.(:message, :codee), "", "present ArgumentError.new('x'), with: E"]
].freeze
