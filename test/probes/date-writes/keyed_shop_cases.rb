# frozen_string_literal: true

# Each number survives the cast on the new record. Only the record and
# column receiving it can give that number to the reader.
methods = []
rows = []
{ "Coupon" => "expires_on", "Order" => "placed_at" }.each do |model, key|
  cases = [
    "a[:#{key}] = 123", "a['#{key}'] = 123", "a.write_attribute(:#{key}, 123)",
    "a._write_attribute('#{key}', 123)", "b = a; b[:#{key}] = 123",
    "a.tap { |b| b.write_attribute(:#{key}, 123) }",
    "a.write_attribute('#{key}', 123)", "x = 123; a[:#{key}] = x"
  ]
  controls = ["a[:#{key}] = nil", "a.write_attribute(:#{key}, nil)", "b = #{model}.new; b[:#{key}] = 123", "a[:id] = 123"]
  (cases + controls).each_with_index do |body, i|
    name = "read_#{key}_#{i}"
    methods << "  def self.#{name}\n    a = #{model}.new\n    #{body}\n    a.#{key}\n  end"
    rows << [name, nil, i < cases.size ? "123" : "nil", "CalendarReader.#{name}"]
  end
end
SHOP = { "write" => { "app/models/calendar_reader.rb" => "class CalendarReader\n#{methods.join("\n")}\nend\n" } }.freeze
CASES = rows.freeze
