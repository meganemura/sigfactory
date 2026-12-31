# frozen_string_literal: true

def collect_items(plan, basket = [])
  plan.each do |action|
    case action
    when :item then basket << "pear"
    when :quantity then basket << 2
    when :clear then basket.clear
    when :stop then return basket
    end
  end
  basket
end

def replaced(basket)
  binding.local_variable_set(:basket, [])
  basket
end

cases = invalid = repaired = 0
%i[item quantity clear stop].repeated_permutation(5) do |plan|
  input = ["apple"]
  output = collect_items(plan, input)
  raise unless output.equal?(input)

  executed = plan.take_while { |step| step != :stop }
  suffix = executed.drop((executed.rindex(:clear) || -1) + 1)
  valid = output.all? { |item| item.is_a?(String) }
  raise unless valid == !suffix.include?(:quantity)

  invalid += 1 unless valid
  repaired += 1 if valid && executed.include?(:quantity)
  cases += 1
end

basket = []
raise if replaced(basket).equal?(basket)
raise if collect_items([]).equal?(collect_items([]))

puts "cases=#{cases} invalid=#{invalid} repaired=#{repaired}"
