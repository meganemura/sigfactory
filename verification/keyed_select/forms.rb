# Writes one shop a form for `select` with the primary key first: ruby forms.rb DIR
# RUN in a file gives the value of the form in a booted shop. Each stands beside a control on the same model.
require "fileutils"
@dir = ARGV.fetch(0)
FileUtils.mkdir_p(@dir)
SEED = "%w[comments line_items orders customers coupons].each { |table| ActiveRecord::Base.connection.execute(%(DELETE FROM \#{table})) }; c = Customer.create!(name: 'a', email: 'a@example.com', settings: { theme: 'x' }); o = Order.create!(customer: c, status: 'paid', note: 'y', total: 5, placed_at: Time.now); " \
       "LineItem.create!(order: o, sku: 's', quantity: 2, unit_price: 3); ActiveRecord::Base.connection.execute(%(INSERT INTO comments (commentable_type, commentable_id, body, created_at) SELECT 'Customer', min(id), 'b', '2026-01-01' FROM customers)); Customer.create!(name: 'b', email: 'b@example.com'); Coupon.create!(code: 'k', percent: 5); "
def form(name, body, before: "", files: {}, more: "", args: "")
  odd = "class PackOdd\n#{before}  def odd#{"(#{args[/\A\w+/]})" unless args.empty?}\n    #{body}\n  end\n#{more}end\n"
  control = "class PackControl\n  def order = Order.select(:id, :status).first!.status\n  def customer = Customer.select(:id, :name).first!.name\nend\n"
  shop = { "write" => { "app/models/pack_odd.rb" => odd, "app/models/pack_control.rb" => control }.merge(files) }
  call = "PackOdd.new.odd#{"(#{args[/ = (.*)/, 1]})" unless args.empty?}"
  rows = [["#{name} odd", nil, "Object.new", "PackOdd#odd"], ["#{name} control order", nil, "\"paid\"", "PackControl#order"], ["#{name} control customer", nil, "\"a\"", "PackControl#customer"]]
  File.write("#{@dir}/#{name}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nRUN = #{"(#{SEED}#{call})".inspect}\nCASES = #{rows.inspect}.freeze\n")
end
reopen = ->(model, text) { { "config/initializers/odd.rb" => "Rails.application.config.to_prepare do\n  #{model}.class_eval do\n    #{text}\n  end\nend\n" } }
form("status", "Order.select(:id, :status).first!.status")
# Associations of a record whose foreign key is left out.
form("left_out_customer", "Order.select(:id).first!.customer")
form("preload_customer", "Order.select(:id).preload(:customer).first!.customer")
form("includes_customer", "Order.select(:id).includes(:customer).first!.customer")
form("eager_customer", "Order.select(:id).eager_load(:customer).first!.customer")
form("preload_name", "Order.select(:id).preload(:customer).map { |one| one.customer.name }.first")
form("preload_items", "Order.select(:id).preload(:line_items).first!.line_items.first!.order")
form("own_customer", "Customer.first!.orders.select(:id).first!.customer")
form("inverse_order", "Order.first!.line_items.select(:id).first!.order")
form("commentable", "Comment.select(:id, :commentable_type).first!.commentable")
form("commentable_preload", "Comment.select(:id).preload(:commentable).first!.commentable")
form("owner_changed", "Order.select(:id).first!.customer_id_changed?")
# Readers that ask without raising.
form("tried", "Order.select(:id).first!.try(:status)")
form("read_attribute", "Order.select(:id).first!.read_attribute(:status)")
form("own_reader", "Order.select(:id).first!.kind_of_state", files: reopen["Order", "def kind_of_state = read_attribute(:status)"])
form("own_reader_file", "Order.select(:id).first!.kind", files: { "app/models/concerns/kinds.rb" => "module Kinds\n  def kind = read_attribute(:status)\nend\n" }.merge(reopen["Order", "include Kinds"]))
form("theme", "Customer.select(:id).first!.theme")
form("token", "Customer.select(:id).first!.invite_token")
form("coupon_type", "Coupon.select(:id).first!")
form("version", "Order.select(:id).first!.cache_version")
form("updated", "Order.select(:id).first!.tap { |one| one.update(note: \"z\") }.note")
form("write_other", "one = Order.select(:id, :status).first!\n    one.status = \"shipped\"\n    one.save!\n    one.updated_at")
form("reload", "Order.select(:id).first!.reload.status")
form("increment", "LineItem.select(:id).first!.increment(:quantity).quantity")
# Other columns under the same names.
form("merge_left", "Customer.left_joins(:orders).merge(Order.select(:id)).order(:name).last!.id")
form("merge_in", "Customer.joins(:orders).merge(Order.select(:id, :note)).first!.id")
form("merge_local", "chosen = Order.select(:id)\n    Customer.left_joins(:orders).merge(chosen).order(:name).last!.id")
form("merge_name", "Customer.left_joins(:orders).merge(Order.select(:id, :created_at)).order(:name).last!.created_at")
form("merge_proxy", "Customer.last!.orders.select(:id).then { |one| Customer.left_joins(:orders).merge(one).unscope(:where).order(:name).last!.id }")
form("from_sub", "Order.select(:id).from(\"(SELECT NULL AS id) AS orders\").first!.id")
form("left_join_id", "Order.left_joins(:line_items).select(:id).first!.id")
# Arguments that the text does not settle.
form("untyped_column", "Order.select(:id, column).first!.status", args: "column = Arel.sql(\"NULL AS status\")")
form("splat_columns", "Order.select(:id, *columns).first!.status", args: "columns = [\"NULL AS status\"]")
form("sent", "Order.public_send(:select, :id, \"NULL AS status\").first!.status")
form("private_column", "pick(Arel.sql(\"NULL AS status\"))", more: "\n  private def pick(column) = Order.select(:id, column).first!.status\n")
form("chain_sql", "Order.select(:id).select(\"NULL AS status\").first!.status")
form("select_values", "Order.select(:id, :status).tap { |all| all.select_values.shift }.first!.id")
form("select_values_map", "Order.select(:id, :status).tap { |all| all.select_values.map! { Arel.sql(\"NULL AS status\") } }.first!.status")
form("select_values_local", "all = Order.select(:id, :status)\n    all.select_values.delete(:id)\n    all.first!.id")
form("select_bang", "Order.select(:id).tap { |all| all._select!(\"NULL AS status\") }.first!.status")
form("merge_bang", "Order.select(:id).tap { |all| all.merge!(Order.select(\"NULL AS status\")) }.first!.status")
form("values_select", "all = Order.select(:id, :status)\n    all.values[:select].clear\n    all.first!.id")
# Another select.
form("own_select", "Order.select(:id).first!", files: reopen["Order", "def self.select(*) = [:odd]"])
form("concern_select", "Order.select(:id).first!", files: { "app/models/concerns/picks.rb" => "module Picks\n  def select(*) = [:odd]\n  def first! = :odd\nend\n" }.merge(reopen["Order", "extend Picks"]))
form("record_select", "Order.where(status: \"paid\").select(:id).first!", files: { "app/models/concerns/picks.rb" => "module Picks\n  def select(*) = [:odd]\nend\n", "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.prepend(Picks) }\n" })
form("default_select", "Order.select(:id).first!.status", files: reopen["Order", "default_scope { select(\"NULL AS status\") }"])
form("find_back", "Order.select(:id).first!.status", files: reopen["Order", "after_find { self.status = \"paid\" if has_attribute?(:status) }"])
# A name of a value before a change that the text spells in another way.
form("was_attribute", "Order.select(:id).first!.attribute_was(\"status\")")
form("was_in_database", "Order.select(:id).first!.attribute_in_database(:status)")
form("was_two_parts", "Order.select(:id).first!.public_send(\"status\" \"_was\")")
form("was_interpolated", "Order.select(:id).first!.public_send(\"\#{:status}_was\")")
form("was_unicode", "Order.select(:id).first!.名前_was", files: reopen["Order", "alias_attribute :名前, :status"])
form("was_capital", "Order.select(:id).first!.State_was", files: reopen["Order", "alias_attribute :State, :status"])
form("was_folded", "Order.select(:id).map(&:\"status_was\").first")
form("was_line", "Order.select(:id).first!.\n      status_was")
form("was_changes", "Order.select(:id).first!.changes")
form("was_delegated", "Order.select(:id).first!.then { |one| Kit.new(one).status_was }", files: { "app/models/kit.rb" => "Kit = Struct.new(:order) do\n  delegate :status_was, to: :order\nend\n" })
form("was_prefixed", "PackKit.new(Order.select(:id).first!).order_status", files: { "app/models/pack_kit.rb" => "class PackKit\n  def initialize(order) = @order = order\n  %w[was].each { |way| define_method(:order_status) { @order.public_send(:\"status_\#{way}\") } }\nend\n" })
form("was_forwarded", "Order.select(:id).first!.old_status", files: reopen["Order", "def old_status = public_send(\"status_\#{:was}\")"])
# Copies of a partial record and of its relation.
form("becomes_new", "Order.select(:id).first!.dup.tap { |one| one.id = 1 }.status")
form("clone", "Order.select(:id).first!.clone.id")
form("scoping", "Order.select(:id).scoping { Order.first!.status }")
form("scoped_new", "Order.select(:id).find_or_create_by!(note: \"q\", customer: Customer.first!).status")
form("cached", "Order.select(:id).to_a.to_json")
# More of what the first round showed: the list of columns changed in place, and a relation with another method in front.
form("values_push", "Order.select(:id, :status).tap { |all| all.select_values << Arel.sql(\"NULL AS status\") }.first!.status")
form("values_concat", "all = Order.select(:id)\n    all.select_values.concat([\"NULL AS status\"])\n    all.first!.status")
form("values_replace", "Order.select(:id).tap { |all| all.select_values.replace([:status]) }.first!.id")
form("values_sent", "Order.select(:id, :status).tap { |all| all.public_send(:select_values).shift }.first!.id")
form("values_block", "Order.select(:id, :status).tap { |all| all.select_values.tap(&:shift) }.first!.id")
form("values_scope", "Order.select(:id, :status).short.first!.id", files: reopen["Order", "scope :short, -> { all.tap { |one| one.select_values.shift } }"])
form("values_helper", "PackCut.cut(Order.select(:id, :status)).first!.id", files: { "app/models/pack_cut.rb" => "class PackCut\n  def self.cut(all)\n    all.select_values.shift\n    all\n  end\nend\n" })
form("projections", "Order.select(:id, :status).tap { |all| all.arel.projections = [Arel.sql(\"NULL AS id\")] }.to_a.first&.id")
form("projections_shift", "all = Order.select(:id, :status)\n    all.arel.projections.shift\n    all.to_a.first&.id")
front = ->(name) { { "app/models/concerns/picks.rb" => "module Picks\n  def #{name}(*, **) = [:odd]\nend\n", "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.prepend(Picks) }\n" } }
form("front_select", "Order.where(status: \"paid\").select(:id).first", files: front["select"])
form("front_where", "Order.order(:id).where(status: \"paid\").first", files: front["where"])
form("front_select_open", "Order.where(status: \"paid\").select(:id).first", files: { "config/initializers/odd.rb" => "class ActiveRecord::Relation\n  def select(*) = [:odd]\nend\n" })
form("front_select_base", "Order.select(:id).first", files: { "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_record) do\n  def self.select(*) = [:odd]\nend\n" })
form("where_projections", "Order.where(status: \"paid\").tap { |all| all.arel.projections = [Arel.sql(\"NULL AS id\")] }.to_a.first&.id")
