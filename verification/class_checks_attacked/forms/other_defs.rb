# frozen_string_literal: true

SHOW = %w[keep holder parent child plain_door other_door current]
WRITE = {
"app/models/keeper.rb" => <<~R,
class Keeper
  def initialize(row)
    @row = row
    look
  end
  def look
    raise TypeError unless Customer === @row
  end
  def put(row)
    @row = row
    look
    1
  end
  def aliased_put(row)
    other = row
    raise TypeError unless other.is_a?(Customer)
    1
  end
  def handed_put(row) = sure(row)
  def sure(thing)
    raise TypeError unless thing.is_a?(Customer)
    1
  end
end
R
"app/models/holder.rb" => <<~R,
class Holder
  attr_reader :row
  def row=(row)
    raise TypeError unless Customer === row
    @row = row
  end
  def retried(row)
    raise TypeError unless Customer === row
    row.email
  rescue TypeError
    row = Customer.first!
    retry
  end
  def ensured(row)
    1
  ensure
    raise TypeError unless Customer === row
  end
  def in_loop(row)
    while true
      raise TypeError unless Customer === row
      break
    end
    1
  end
  def until_loop(row)
    until row.nil?
      raise TypeError unless Customer === row
      row = nil
    end
    1
  end
  def loop_next(row)
    [1].each { next }
    raise TypeError unless Customer === row
    1
  end
  def matched(row)
    case row
    when 1 then return 1
    end
    raise TypeError unless Customer === row
    1
  end
  def two_steps(row)
    ok = Customer === row
    raise TypeError unless ok
    1
  end
  def exits(row)
    exit unless Customer === row
    1
  end
  def inner(row)
    [2].each { |row| raise TypeError unless Integer === row }
    raise TypeError unless [1].all? { |row| Integer === row }
    1
  end
  def in_string(row)
    raise "no" if (row = 1) && !(Integer === row)
    1
  end
  def swapped(row, other)
    row, other = other, row
    raise TypeError unless Customer === row
    1
  end
  def opt(row = nil)
    raise TypeError unless row.nil? || Customer === row
    1
  end
  def opt_two(row = Customer.first!)
    raise TypeError unless Customer === row
    1
  end
  def with_block(row, &block)
    return block.call if block
    raise TypeError unless Customer === row
    1
  end
end
R
"app/models/parent_door.rb" => "class ParentDoor\n  def pass(row)\n    raise TypeError unless Customer === row\n    1\n  end\n  def bring(row)\n    raise TypeError unless Customer === row\n    1\n  end\n  def hold(row)\n    raise TypeError unless ApplicationRecord === row\n    1\n  end\nend\n",
"app/models/child_door.rb" => "class ChildDoor < ParentDoor\n  def pass(row) = super(row.customer)\n  def bring(row)\n    raise TypeError unless ApplicationRecord === row\n    1\n  end\n  def hold(row)\n    raise TypeError unless Customer === row\n    super\n  end\nend\n",
"app/models/plain_door.rb" => "class PlainDoor\n  def go(row)\n    raise TypeError unless Customer === row\n    1\n  end\n  alias went go\n  def go(row) = 1\n  def twice(row)\n    raise TypeError unless Customer === row\n    1\n  end\n  def twice(row) = row.to_s\nend\n",
}
RUNNER = <<'R'
Customer.first || Customer.new(email: "a@b", name: "x").save(validate: false)
Order.first || Order.new(customer_id: Customer.first.id).save(validate: false)
o = Order.first!; c = Customer.first!
t = ->(obj, m, *v, &b) { begin; Timeout.timeout(3) { obj.public_send(m, *v, &b) }; puts "TAKES #{obj.class}##{m} #{v[0].class}"; rescue Exception => e; puts "raises #{obj.class} #{m} #{v[0].class} #{e.class}"; end }
h = Holder.new
%i[retried ensured in_loop until_loop loop_next matched two_steps exits inner in_string opt opt_two].each { |m| t.(h, m, 1) }
t.(h, :until_loop, nil); t.(h, :opt, nil)
t.(h, :swapped, 1, c); t.(h, :with_block, 1) { 1 }
t.(ParentDoor.new, :pass, o); t.(ChildDoor.new, :pass, o); t.(ChildDoor.new, :bring, o); t.(ChildDoor.new, :hold, o)
t.(PlainDoor.new, :go, 1); t.(PlainDoor.new, :went, 1); t.(PlainDoor.new, :twice, 1)
R
