# frozen_string_literal: true

# Local forms, and callers that Ruby takes.
SHOW = %w[gate wide]
WRITE = {
"app/models/vip.rb" => "module Vip\n  def vip = 1\nend\n",
"app/models/tagged.rb" => "class Tagged\n  include Vip\nend\n",
"app/models/not_there.rb" => "class NotThere < ArgumentError\nend\n",
"app/models/stop.rb" => "class Stop < ActiveRecord::Rollback\nend\n",
"app/models/gate.rb" => <<~R,
class Gate
  def rescued_argument(row)
    raise ArgumentError unless Customer === row
    row.email
  rescue ArgumentError
    nil
  end
  def rescued_own(row)
    raise NotThere unless Customer === row
    row.email
  rescue NotThere
    nil
  end
  def rescued_other(row)
    raise TypeError unless Customer === row
    row.email
  rescue ArgumentError
    nil
  end
  def rescued_inside(row)
    begin
      check(row)
    rescue NotThere
      nil
    end
    1
  end
  def check(row)
    raise NotThere unless Customer === row
    row.email
  end
  def handed(row) = check(row)
  def rescued_modifier(row)
    (raise NotThere unless Customer === row) rescue nil
    1
  end
  def rolled(row)
    Customer.transaction { raise Stop unless Customer === row }
    1
  end
  def rolled_plain(row)
    Customer.transaction { raise ActiveRecord::Rollback unless Customer === row }
    1
  end
  def looped(row)
    loop { raise StopIteration unless Customer === row; break }
    1
  end
  def caught(row)
    catch(:done) { throw :done unless Customer === row; row.email }
    1
  end
  def suppressed(row)
    suppress(TypeError) { raise TypeError unless Customer === row }
    1
  end
  def coerced(row)
    row = Customer.find(row) unless Customer === row
    raise TypeError unless Customer === row
    row.email
  end
  def coerced_or(row)
    row = Customer.first! if row == 1
    raise TypeError unless Customer === row
    row.email
  end
  def tapped(row)
    1.tap { |row| raise TypeError unless Integer === row }
    row.to_s
  end
  def both(row)
    raise TypeError unless ApplicationRecord === row
    raise TypeError unless Customer === row
    row.email
  end
  def aliased(row)
    other = row
    raise TypeError unless other.is_a?(Customer)
    other.email
  end
  def many(*rows)
    rows.each { |row| raise TypeError unless Customer === row }
    rows.size
  end
  def many_next(*rows)
    rows.each { |row| next if row == 1; raise TypeError unless Customer === row }
    rows.size
  end
  def negated(row)
    raise TypeError if !(Customer === row) && !(Order === row)
    row.id
  end
  def negated_one(row)
    raise TypeError if !(Customer === row)
    row.email
  end
  def reversed(row)
    raise TypeError if Customer === row
    row.to_s
  end
  def safe(row)
    raise TypeError unless row&.is_a?(Customer)
    row.email
  end
  def bang_or(row)
    raise TypeError unless !row || Customer === row
    1
  end
  def false_or(row)
    raise TypeError unless row == false || Customer === row
    1
  end
  def branches(row)
    if Customer === row
      row.email
    else
      raise TypeError
    end
  end
  def ternary(row) = Customer === row ? row.email : raise(TypeError)
  def or_raise(row)
    Customer === row or raise TypeError
    row.email
  end
  def and_raise(row)
    row.nil? and raise TypeError
    1
  end
  def yields(row)
    yield
    raise TypeError unless Customer === row
    row.email
  end
  def named_check(row:)
    raise TypeError unless Customer === row
    row.email
  end
  def mixed_in(row)
    raise TypeError unless Vip === row
    row.vip
  end
end
R
"app/models/wide.rb" => <<~R,
class Wide
  def scope(row)
    raise TypeError unless ActiveRecord::Relation === row
    row.to_a
  end
  def enum(row)
    raise TypeError unless Enumerable === row
    row.to_a
  end
  def compare(row)
    raise TypeError unless Comparable === row
    1
  end
  def record(row)
    raise TypeError unless ActiveRecord::Base === row
    1
  end
  def app_record(row)
    raise TypeError unless ApplicationRecord === row
    1
  end
  def text(row)
    raise TypeError unless String === row
    1
  end
  def number(row)
    raise TypeError unless Numeric === row
    1
  end
  def hash(row)
    raise TypeError unless Hash === row
    1
  end
  def list(row)
    raise TypeError unless Array === row
    1
  end
  def date(row)
    raise TypeError unless Date === row
    1
  end
  def klass(row)
    raise TypeError unless Class === row
    1
  end
  def mod(row)
    raise TypeError unless Module === row
    1
  end
  def callable(row)
    raise TypeError unless Proc === row
    1
  end
  def validates(row)
    raise TypeError unless ActiveModel::Validations === row
    1
  end
  def globalid(row)
    raise TypeError unless GlobalID::Identification === row
    1
  end
  def model(row)
    raise TypeError unless ActiveModel::Conversion === row
    1
  end
  def zone(row)
    raise TypeError unless ActiveSupport::TimeWithZone === row
    1
  end
  def set(row)
    raise TypeError unless Set === row
    1
  end
  def vip(row)
    raise TypeError unless Vip === row
    1
  end
  def errors(row)
    raise TypeError unless ActiveModel::Errors === row
    1
  end
  def money(row)
    raise TypeError unless BigDecimal === row
    1
  end
  def logger(row)
    raise TypeError unless Logger === row
    1
  end
  def struct(row)
    raise TypeError unless Struct === row
    1
  end
  def callbacks(row)
    raise TypeError unless ActiveSupport::Callbacks === row
    1
  end
  def concern(row)
    raise TypeError unless ActiveSupport::Concern === row
    1
  end
end
R
"app/models/callers.rb" => <<~R
class Callers
  Point = Struct.new(:x)
  def run
    customer = Customer.first!
    wide = Wide.new
    wide.scope(Customer.all)
    wide.scope(Customer.where(id: 1))
    wide.scope(customer.orders)
    wide.scope(Customer.where(id: 1).limit(1))
    wide.enum(Customer.all)
    wide.enum(customer.orders)
    wide.enum([1])
    wide.enum({ a: 1 })
    wide.enum(1..2)
    wide.enum(Set[1])
    wide.enum(customer.errors)
    wide.enum(Point.new(1))
    wide.enum(ENV)
    wide.enum([1].each)
    wide.enum([1].lazy)
    wide.compare(1)
    wide.compare("a")
    wide.compare(Time.current)
    wide.compare(Date.current)
    wide.compare(1.day)
    wide.compare(Customer)
    wide.compare(Gem::Version.new("1"))
    wide.compare(BigDecimal("1"))
    wide.record(customer)
    wide.record(Order.first!)
    wide.app_record(customer)
    wide.text("a".html_safe)
    wide.text(customer.email)
    wide.number(1)
    wide.number(1.5)
    wide.number(BigDecimal("1"))
    wide.hash({ a: 1 })
    wide.hash({ a: 1 }.with_indifferent_access)
    wide.hash(customer.attributes)
    wide.hash({})
    wide.list([])
    wide.list([1, "a"])
    wide.list(Customer.all.to_a)
    wide.date(Date.current)
    wide.date(Time.current.to_date)
    wide.date(DateTime.current)
    wide.klass(Customer)
    wide.klass(String)
    wide.klass(customer.class)
    wide.mod(Customer)
    wide.mod(Vip)
    wide.callable(-> { 1 })
    wide.callable(proc { |x| x })
    wide.callable(:to_s.to_proc)
    wide.validates(customer)
    wide.globalid(customer)
    wide.model(customer)
    wide.zone(Time.current)
    wide.zone(1.day.ago)
    wide.set(Set[1])
    wide.set([1].to_set)
    wide.vip(Tagged.new)
    wide.errors(customer.errors)
    wide.money(BigDecimal("1"))
    wide.logger(Rails.logger)
    wide.logger(Logger.new(nil))
    wide.struct(Point.new(1))
    wide.callbacks(customer)
    gate = Gate.new
    gate.both(customer)
    gate.many(customer, customer)
    gate.negated(Order.first!)
    gate.safe(customer)
    gate.coerced(customer.id)
    gate.coerced_or(1)
    gate.named_check(row: customer)
    gate.mixed_in(Tagged.new)
    gate.negated_one(customer)
    gate.ternary(customer)
  end
end
R
}
RUNNER = <<'R'
Customer.first || Customer.new(email: "a@b", name: "x").save(validate: false)
Order.first || Order.new(customer_id: Customer.first.id).save(validate: false)
src = File.read("app/models/callers.rb").lines.map(&:strip).grep(/^(wide|gate)\./)
customer = Customer.first!; wide = Wide.new; gate = Gate.new; Point = Callers::Point
b = binding
src.each { |l| next if l =~ /Point/ && false; begin; b.eval(l); rescue Exception => e; puts "RAISES #{l}: #{e.class} #{e.message[0,80]}"; end }
%w[rescued_argument rescued_own rescued_inside rescued_modifier rolled rolled_plain looped caught suppressed tapped reversed bang_or false_or aliased].each { |m| v = m == "bang_or" ? false : m == "false_or" ? false : 1; begin; gate.public_send(m, v); puts "TAKES Gate##{m} #{v}"; rescue Exception => e; puts "raises #{m} #{e.class}"; end }
gate.many_next(1); puts "TAKES Gate#many_next 1"

R
