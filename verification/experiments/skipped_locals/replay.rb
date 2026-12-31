# frozen_string_literal: true

class Cache
  def initialize(seed)
    @slot = seed
  end

  def fill(rhs, prior)
    local = prior
    result = @slot ||= begin
      local = rhs
      local
    end
    [result, local]
  end

  def keep(rhs, prior)
    local = prior
    result = @slot &&= (local = rhs)
    [result, local]
  end

  def fresh
    @slot ||= begin
      local = "pear"
      local
    end
    local
  end
end

values = [nil, false, true, 0, "pear"]
%i[fill keep].each do |op|
  skipped = different = 0
  values.product(values, values, values, values).each do |seed, x, before, y, after|
    cache = Cache.new(seed)
    slot = seed
    [[x, before], [y, after]].each do |rhs, prior|
      take = op == :fill ? !slot : !!slot
      result, local = cache.public_send(op, rhs, prior)
      slot = rhs if take
      raise unless result == slot && local == (take ? rhs : prior)

      skipped += 1 unless take
      different += 1 unless local == rhs
    end
  end
  puts "#{op}: #{skipped} skipped, #{different} locals differ from RHS"
end

cache = Cache.new(nil)
raise unless cache.fresh == "pear" && cache.fresh.nil?
