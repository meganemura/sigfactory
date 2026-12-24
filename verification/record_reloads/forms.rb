# frozen_string_literal: true

# Forms for ../gem_bodies/shop_run.rb: [name, files to write into a copy of the shop, expression, target].
# APP is the shop copy with its tables loaded.
cust = File.read("#{ENV.fetch("APP")}/app/models/customer.rb")
model = ->(text) { cust.sub("  include Labelled\n", "  include Labelled\n#{text.gsub(/^(?=.)/, "  ")}\n") }
q = ->(body, more = {}) { { "app/services/qq.rb" => "class Qq\n#{body.gsub(/^(?=.)/, "  ")}\nend\n" }.merge(more) }
plain = "def zone = Customer.first!.reload\ndef zstate = Customer.first!.reload.new_record?\ndef zchanges = Customer.first!.reload.changes"
init = ->(text) { { "config/initializers/zz.rb" => text } }
mk = "Customer.create!(name: 'a'); "
z = ->(name, more, target = "Qq#zone", body: plain, pre: mk, call: nil) { [name, q[body, more], "#{pre}#{call || "Qq.new.#{target[/\w+\z/]}"}", target] }
m = ->(text) { { "app/models/customer.rb" => model[text] } }
odd = "module Zodd\n  def reload(*) = :odd\nend\n"
[
  z["control", {}],
  z["control: state", {}, "Qq#zstate"],
  z["control: changes", {}, "Qq#zchanges"],
  z["own reload giving super", m["def reload(*) = super"]],
  z["delegate :tap to the name", m["delegate :tap, to: :name"]],
  z["alias_attribute :tap", m["alias_attribute :tap, :name"]],
  z["alias_method :tap", m["alias_method :tap, :zid\ndef zid = 5"].then { m["def zid = 5\nalias_method :tap, :zid"] }],
  z["attr_accessor :tap", m["attr_accessor :tap"]],
  z["store_accessor :tap", m["store_accessor :preferences, :tap"]],
  z["attribute :tap", m["attribute :tap, :integer, default: 3"]],
  z["has_one :tap", m["has_one :tap, class_name: 'Order'"]],
  z["alias_attribute :reload", m["alias_attribute :reload, :name"]],
  z["delegate :reload", m["delegate :reload, to: :orders"]],
  z["attribute :reload", m["attribute :reload, :integer, default: 3"]],
  z["alias_method :reload", m["def zid(*) = 5\nalias_method :reload, :zid"]],
  z["class_eval of a string", m["class_eval 'def re' + 'load(*) = 5'"]],
  z["included do define_method", m["include Zc"].merge("app/models/concerns/zc.rb" => "module Zc\n  extend ActiveSupport::Concern\n  included do\n    define_method(:reload) { |*| 5 }\n  end\nend\n")],
  z["on_load include", init["#{odd}ActiveSupport.on_load(:active_record) { include Zodd }\n"]],
  z["on_load prepend", init["#{odd}ActiveSupport.on_load(:active_record) { prepend Zodd }\n"]],
  z["a module in the middle: AutosaveAssociation.prepend", init["#{odd}ActiveSupport.on_load(:active_record) { ActiveRecord::AutosaveAssociation.prepend Zodd }\n"]],
  z["a module in the middle: Dirty includes one", init["#{odd}ActiveSupport.on_load(:active_record) { ActiveRecord::Persistence.prepend Zodd }\n"]],
  z["Object#tap in an initializer", init["class Object\n  def tap = (yield self; 5)\nend\n"]],
  z["Kernel prepended", init["module Ztap\n  def tap = (yield self; 5)\nend\nObject.prepend Ztap\n"]],
  z["Kernel.prepend computed", init["Object.define_method(%w[t ap].join.to_sym) { |&b| b.call(self); 5 }\n"]],
  z["to_prepare prepend", init["#{odd}Rails.application.config.to_prepare { Customer.prepend Zodd }\n"]],
  z["an anonymous module", m["include(Module.new { def reload(*) = 5 })"]],
  z["a subclass at run time", {}, body: "def zone = Class.new(Customer) { def self.name = 'Customer'; def reload(*) = 5 }.first!.reload"],
  z["extend one", { "app/services/zodd.rb" => odd }, body: "def zone = Customer.first!.extend(Zodd).reload"],
  z["singleton include", { "app/services/zodd.rb" => odd }, body: "def zone\n  c = Customer.first!\n  c.singleton_class.include(Zodd)\n  c.reload\nend"],
  z["extend in after_find", m["after_find { extend Zodd }"].merge("app/services/zodd.rb" => odd)],
  z["reload of an association", {}, body: "def zone = Customer.first!.orders.reload"],
  z["reload of a relation", {}, body: "def zone = Customer.all.reload"],
  z["reload_ of has_one", {}, body: "def zone = Customer.first!.reload_last_order"],
  z["becomes", {}, body: "def zone = GiftCoupon.create!(code: 'a', percent: 1).becomes(Coupon).reload"],
  z["simple delegator", {}, body: "def zone = SimpleDelegator.new(Customer.first!).reload"],
  z["simple delegator identity", {}, body: "def zone = Zw.new(Customer.first!).zself"] .then { |f| f[1]["app/services/zw.rb"] = "class Zw < SimpleDelegator\n  def zself = reload\nend\n"; f },
  z["delegate class that hands on", {}, "Zw#zself", call: "Zw.new(Customer.first!).zself"].then { |f| f[1]["app/services/zw.rb"] = "class Zw < DelegateClass(Customer)\n  def zself = reload\nend\n"; f },
  z["in the model", m["def zagain = reload"], "Customer#zagain", call: "Customer.first!.zagain"],
  z["reload in a concern", m["include Zc"].merge("app/models/concerns/zc.rb" => "module Zc\n  def zagain = reload\nend\n"), "Zc#zagain", call: "Customer.first!.zagain"],
  z["send", m["def reload(*) = 5"], body: "def zone = Customer.first!.public_send(:reload)"],
  z["symbol to proc", {}, body: "def zone = Customer.all.map(&:reload)"],
  z["composed_of", m["composed_of :spot, class_name: 'Address', mapping: { name: :street }"]],
  z["composed_of, super overridden", m["composed_of :spot, class_name: 'Address', mapping: { name: :street }\ndef reload(*) = super.id"]],
  z["state: own reload writes", m["def reload(*)\n  @new_record = 'x'\n  self\nend"], "Qq#zstate"],
  z["state: own reload writes by name", m["def reload(*)\n  instance_variable_set(:@new_record, 'x')\n  self\nend"], "Qq#zstate"],
  z["state: own reload writes nil", m["def reload(*)\n  super\n  @new_record = nil\n  self\nend"], "Qq#zstate"],
  z["state: a prepended reload in Persistence", init["module Zodd\n  def reload(*)\n    @new_record = 'x'\n    self\n  end\nend\nActiveSupport.on_load(:active_record) { ActiveRecord::Persistence.prepend Zodd }\n"], "Qq#zstate"],
  z["state: Persistence#reload redefined", init["ActiveSupport.on_load(:active_record) do\n  ActiveRecord::Persistence.class_eval do\n    def reload(*)\n      @new_record = 'x'\n      self\n    end\n  end\nend\n"], "Qq#zstate"],
  z["state: reload with no super", m["def reload(*) = self"], "Qq#zstate"],
  z["changes: own reload writes the tracker", m["def reload(*)\n  super\n  @mutations_from_database = Zt.new\n  self\nend"].merge("app/services/zt.rb" => "class Zt\n  def changes = 5\n  def method_missing(*) = nil\n  def respond_to_missing?(*) = true\nend\n"), "Qq#zchanges"],
  z["changes: by name in a concern", m["include Zc"].merge("app/services/zt.rb" => "class Zt\n  def changes = 5\nend\n", "app/models/concerns/zc.rb" => "module Zc\n  def reload(*)\n    super\n    instance_variable_set(:@mutations_from_database, Zt.new)\n    self\n  end\nend\n"), "Qq#zchanges"],
  z["changes: Dirty#reload redefined", init["ActiveSupport.on_load(:active_record) do\n  ActiveRecord::AttributeMethods::Dirty.class_eval do\n    def reload(*)\n      r = super\n      @mutations_from_database = Struct.new(:changes).new(5)\n      r\n    end\n  end\nend\n"], "Qq#zchanges"]
].concat(eval(File.read("#{File.dirname(ENV.fetch("FORMS"))}/made_names.rb"))) # rubocop:disable Security/Eval
