# A fourth set: ordinary ways to make the object that `present` is given, each
# as code that works and, where a control stands beside it, with a name the
# object lacks. FORMS=1 runs these alone.

wrap = "class Wrap < SimpleDelegator; def label2 = 1; end\nclass E < Grape::Entity; expose :id, :label2, :status; end"
row = "class Row; attr_reader :id, :size2; def initialize(o) = (@id = o.id; @size2 = 2); end\nclass E < Grape::Entity; expose :id, :size2; end"
row_lacks = row.sub("expose :id, :size2", "expose :id, :size3")
order = "class E < Grape::Entity; expose :id, :status, :line_items; end"
order_lacks = "class E < Grape::Entity; expose :id, :statsu; end"
both = ->(name, call, source, lacks = nil) { [[name, source, "", call], *([["control: #{name}", lacks, "", call]] if lacks)] }

FORM_CASES = [
  # A block or a method makes the object
  *both.("map to a delegator", "present Order.all.map { |o| Wrap.new(o) }, with: E", wrap),
  *both.("map to a delegator, do end in parentheses", "present(Order.all.map do |o|\n  Wrap.new(o)\nend, with: E)", wrap),
  *both.("map to a plain object", "present Order.all.map { |o| Row.new(o) }, with: E", row, row_lacks),
  *both.("map by a method", "present Order.all.map(&Row.method(:new)), with: E", row, row_lacks),
  *both.("filter_map", "present Order.all.filter_map { |o| Row.new(o) if o.id }, with: E", row, row_lacks),
  *both.("flat_map to a list", "present Order.all.flat_map { |o| [Row.new(o)] }, with: E", row, row_lacks),
  *both.("each_with_index.map", "present Order.all.each_with_index.map { |o, _| Row.new(o) }, with: E", row, row_lacks),
  *both.("map, then sort", "present Order.all.map { |o| Row.new(o) }.sort_by(&:size2).first(5), with: E", row, row_lacks),
  *both.("then", "present Order.all.to_a.fetch(0).then { |o| Row.new(o) }, with: E", row, row_lacks),
  *both.("then, a delegator", "present Order.all.to_a.fetch(0).then { |o| Wrap.new(o) }, with: E", wrap),
  *both.("tap", "present Order.all.to_a.fetch(0).tap { |o| o.note = 'x' }, with: E", order, order_lacks),
  *both.("yield_self of a list", "rows = Order.all.map { |o| Row.new(o) }\npresent rows, with: E", row, row_lacks),
  *both.("a helper with a block", "present [1].each_with_object([]) { |_, all| all << Row.new(Order.first) }, with: E", row),
  *both.("inject", "present Order.all.inject([]) { |all, o| all + [Row.new(o)] }, with: E", row),
  *both.("Array.new with a block", "present Array.new(2) { Row.new(Order.first) }, with: E", row, row_lacks),
  *both.("group_by, one group", "present Order.all.group_by(&:status).values.first, with: E", order, order_lacks),
  *both.("group_by, transform to rows", "present Order.all.group_by(&:status).map { |_, all| Row.new(all.first) }, with: E", row, row_lacks),
  *both.("index_by values", "present Order.all.index_by(&:id).values, with: E", order, order_lacks),
  *both.("partition", "present Order.all.partition { |o| o.id }.first, with: E", order, order_lacks),
  *both.("a lambda", "make = ->(o) { Row.new(o) }\npresent make.(Order.first), with: E", row),
  *both.("a hash of each", "present Order.all.map { |o| { id: o.id, size2: 1 } }, with: E", row),
  *both.("a hash or an object of each", "present Order.all.map { |o| o.id ? { id: 1, size2: 1 } : Row.new(o) }, with: E", row),
  *both.("a list of lists of a block", "present Order.all.map { |o| Row.new(o) }.each_slice(2).to_a.flatten, with: E", row),

  # The object is chosen
  *both.("a ternary", "present (params[:x] ? Order.new : Order.first), with: E", order, order_lacks),
  *both.("an or", "present (Order.find_by(id: 0) || Order.first), with: E", order, order_lacks),
  *both.("an if as the argument", "order = if params[:x] then Order.new else Order.first end\npresent order, with: E", order, order_lacks),
  *both.("safe navigation", "present Customer.first&.orders, with: E", order, order_lacks),
  *both.("an instance variable", "@order = Order.first\npresent @order, with: E", order, order_lacks),
  *both.("a memo", "present (@order ||= Order.first), with: E", order, order_lacks),
  *both.("a memo of a delegator", "present (@wrapped ||= Wrap.new(Order.first)), with: E", wrap),
  *both.("a begin", "present begin; Order.find(1); rescue ActiveRecord::RecordNotFound; nil; end, with: E", order, order_lacks),
  *both.("a case", "present (case params[:x] when nil then Order.first else Order.new end), with: E", order, order_lacks),
  *both.("a splat of two lists", "present [*Order.all, *Order.where(status: 'paid')], with: E", order, order_lacks),
  *both.("two lists joined", "present Order.all.to_a + [Order.first], with: E", order, order_lacks),
  *both.("a plain object or a record", "present (params[:x] ? Order.first : Row.new(Order.first)), with: E", "#{row}\nclass E; unexpose :size2; end"),
  *both.("Array of one", "present Array(Order.first), with: E", order, order_lacks),
  *both.("Array.wrap", "present Array.wrap(Order.first), with: E", order, order_lacks),
  *both.("compact", "present [Order.first, nil].compact, with: E", order, order_lacks),

  # Records after a query or a write
  *both.("create!", "present Order.create!(customer: Customer.first, status: 'paid'), with: E", order, order_lacks),
  *both.("find_or_create_by", "present Order.find_or_create_by!(customer: Customer.first), with: E", order, order_lacks),
  *both.("includes, order, limit", "present Order.includes(:line_items).order(id: :desc).limit(3).offset(0), with: E", order, order_lacks),
  *both.("find_each", "present Order.find_each.to_a, with: E", order, order_lacks),
  *both.("in_batches", "present Order.in_batches.flat_map(&:to_a), with: E", order, order_lacks),
  *both.("find by many", "present Order.where(id: [1]).to_a, with: E", order, order_lacks),
  *both.("a transaction", "present Order.transaction { Order.first }, with: E", order, order_lacks),
  *both.("a transaction, a delegator", "present Order.transaction { Wrap.new(Order.first) }, with: E", wrap),
  *both.("a cache", "present Rails.cache.fetch('x') { Order.first }, with: E", order),
  *both.("a scope chain in a local", "scope = Order.all\nscope = scope.where(status: 'paid') if params[:x]\npresent scope, with: E", order, order_lacks),
  *both.("a reload", "present Order.all.to_a.fetch(0).reload, with: E", order, order_lacks),
  *both.("max_by", "present Order.all.max_by(&:id), with: E", order, order_lacks),
  *both.("sort_by reverse", "present Order.all.sort_by(&:id).reverse, with: E", order, order_lacks),
  *both.("a key and a map", "present :rows, Order.all.map { |o| Wrap.new(o) }, with: E", wrap),
  *both.("a key and a plain map", "present :rows, Order.all.map { |o| Row.new(o) }, with: E", row, row_lacks),
  *both.("an entity not known, a map", "e = E\npresent Order.all.map { |o| Row.new(o) }, with: e", row),
  *both.("only: and a map", "present Order.all.map { |o| Row.new(o) }, with: E, only: [:id]", row)
].freeze
