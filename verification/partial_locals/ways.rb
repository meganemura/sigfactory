require "action_view"; require "active_model"; require "delegate"
class Order; include ActiveModel::Model; def self.name = "Order"; end
class Customer; include ActiveModel::Model; end
class Shown < SimpleDelegator; end
class Fwd; def initialize(o) = @o = o; delegate :to_partial_path, to: :@o; end
class Mm; def initialize(o) = @o = o; def method_missing(n, ...) = @o.public_send(n, ...); def respond_to_missing?(*) = true; end
class Lite; include ActiveModel::Conversion; extend ActiveModel::Naming; def self.model_name = ActiveModel::Name.new(self, nil, "Order"); end
module H; def title = 5; end
V = ActionView::Base.with_empty_template_cache
V.include H; V.prefix_partial_path_with_controller_namespace = false
def v = V.with_view_paths([File.expand_path("v", __dir__)])
def t(n) = puts("#{n.ljust(34)} #{(yield.to_s.gsub(/\s+/, " ") rescue "#{$!.class}: #{$!.message[0, 90]}")}")
t("record") { v.render(Order.new) }
t("SimpleDelegator") { v.render(Shown.new(Order.new)) }
t("delegate path") { v.render(Fwd.new(Order.new)) }
t("method_missing") { v.render(Mm.new(Order.new)) }
t("model_name of another") { v.render(Lite.new) }
t("mixed collection") { v.render([Order.new, Customer.new]) }
t("string key") { v.render("orders/x", "x" => "a") }
t("string key strict") { v.render("orders/strict", "x" => 5) }
t("not passed, ||=") { v.render("orders/or") }
t("not passed, defined?") { v.render("orders/def") }
t("not passed, dead write") { v.render("orders/if") }
t("not passed, helper") { v.render("orders/help") }
t("local_assigns written, collection") { v.render(partial: "orders/chg", collection: [1, 2], locals: { x: "a" }) }
t("local_assigns written, layout") { v.render(partial: "orders/chg", layout: "orders/blk", locals: { x: "a" }) }
t("template: with underscore") { v.render(template: "orders/_x", locals: { x: 5 }) }
t("layout: of a template") { v.render(template: "orders/_x", layout: "orders/_blk", locals: { x: 5 }) }
t("inline with layout") { v.render(inline: "i", layout: "orders/_blk", locals: { x: 5 }) }
t("hash collection") { v.render(partial: "orders/pair", collection: { a: 1 }) }
t("struct collection") { v.render(partial: "orders/pair", collection: Struct.new(:a).new(3)) }
t("object nil") { v.render(partial: "orders/x", object: nil) }
t("object nil, as") { v.render(partial: "orders/x", object: nil, as: :x) }
t("object wins over locals") { v.render(partial: "orders/x", object: 5, locals: { x: "a" }) }
t("as string") { v.render(partial: "orders/x", object: 5, as: "x") }
t("notification") { s = ActiveSupport::Notifications.subscribe("render_partial.action_view", Class.new { def start(_, _, p) = p[:locals][:x] = 5; def finish(*) = nil }.new); r = v.render("orders/x", x: "a"); ActiveSupport::Notifications.unsubscribe(s); r }
t("block form with object") { v.render(layout: "orders/blk", object: 5, as: :x) { "b" } }
t("view_renderer in lookup") { w = v; w.lookup_context.find_template("orders/x", [], true, [:x]).render(w, { x: 5 }) }
t("partial: record") { v.render(partial: Order.new) }
t("partial: record, object other") { v.render(partial: Order.new, object: 5) }
t("partial: record, as") { v.render(partial: Order.new, as: :x) }
t("collection with record partial") { v.render(partial: "orders/order", collection: [5]) }
