# frozen_string_literal: true

SHOW = %w[retry_ roll hook blank badge]
WRITE = {
"app/models/stop.rb" => "class Stop < ActiveRecord::Rollback\nend\n",
"app/models/retry_door.rb" => <<~R,
class RetryDoor
  def by_method(row)
    row.email
    1
  rescue NoMethodError
    row = Customer.first!
    retry
  end
  def by_check(row)
    raise TypeError unless Customer === row
    1
  rescue TypeError
    row = Customer.first!
    retry
  end
  def by_check_inside(row)
    begin
      raise TypeError unless Customer === row
    rescue TypeError
      row = Customer.first!
      retry
    end
    1
  end
  def by_ask(row)
    raise ArgumentError unless row.is_a?(Customer)
    row.email
    1
  rescue ArgumentError
    row = Customer.first!
    retry
  end
  def by_other(row)
    demand(row)
    1
  rescue TypeError
    row = Customer.first!
    retry
  end
  def demand(row)
    raise TypeError unless Customer === row
    1
  end
end
R
"app/models/roll_door.rb" => <<~R,
class RollDoor
  def demand(row)
    raise Stop unless Customer === row
    1
  end
  def ask(row)
    row.email
    1
  end
  def through(row)
    Customer.transaction { demand(row) }
    1
  end
  def through_two(row)
    Customer.transaction do
      raise Stop unless Customer === row
      row.email
    end
    1
  end
end
R
"app/models/hook_door.rb" => <<~R,
class HookDoor
  attr_accessor :row
  def look
    raise TypeError unless Customer === @row
  end
  def yielded(row)
    @row = row
    yield self
    look
    1
  end
  def reset(row)
    @row = row
    fix
    look
    1
  end
  def fix
    @row = Customer.first!
  end
  def coerced(row)
    @row = row
    @row = Customer.first! unless Customer === @row
    look
    1
  end
  def by_writer(row)
    @row = row
    self.row = Customer.first!
    look
    1
  end
  def inline(row)
    @row = row
    fix
    raise TypeError unless Customer === @row
    1
  end
end
R
"app/models/badge_use.rb" => "class BadgeUse\n  def set\n    Current.badge = Customer.first!\n  end\n  def read = Current.badge\nend\n",
"app/models/current.rb" => File.read("/home/user/wt-joins/test/fixture/shop/app/models/current.rb").sub(/^end\s*\z/, "\n  attribute :badge\n  def badge=(value)\n    raise TypeError unless Customer === value\n    super\n  end\nend\n"),
}
RUNNER = <<'R'
Customer.first || Customer.new(email: "a@b", name: "x").save(validate: false)
t = ->(obj, m, *v, &b) { begin; Timeout.timeout(3) { obj.public_send(m, *v, &b) }; puts "TAKES #{obj.class}##{m} #{v[0].class}"; rescue Exception => e; puts "raises #{obj.class} #{m} #{v[0].class} #{e.class}"; end }
%i[by_method by_check by_check_inside by_ask by_other].each { |m| t.(RetryDoor.new, m, 1) }
%i[through through_two].each { |m| t.(RollDoor.new, m, 1) }
t.(HookDoor.new, :yielded, 1) { |h| h.row = Customer.first! }
%i[reset coerced by_writer inline].each { |m| t.(HookDoor.new, m, 1) }
R
