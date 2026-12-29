# frozen_string_literal: true

# A literal hash can reach an untyped forwarding method. The same value
# survives when the assignment is conditional on the old field.
methods = []
rows = []
{ "Coupon" => "expires_on", "Order" => "placed_at" }.each do |model, key|
  writes = ["a.assign_attributes({#{key}: 123})", "a.assign_attributes('#{key}' => 123)",
            "a.assign_attributes({'#{key}' => 123})", "a[:#{key}] ||= 123", "a['#{key}'] ||= 123",
            "b = a; b.assign_attributes({#{key}: 123})", "a.tap { |b| b[:#{key}] ||= 123 }"]
  controls = ["a.assign_attributes({#{key}: nil})", "a[:#{key}] ||= nil", "a.assign_attributes('id' => 123)",
              "b = #{model}.new; b[:#{key}] ||= 123", "b = #{model}.new; b.assign_attributes({#{key}: 123})"]
  (writes + controls).each_with_index do |body, i|
    name = "read_#{key}_#{i}"
    methods << "  def self.#{name}\n    a = #{model}.new\n    #{body}\n    a.#{key}\n  end"
    rows << [name, nil, i < writes.size ? "123" : "nil", "HashCalendarReader.#{name}"]
  end
end
SHOP = { "write" => { "app/models/hash_calendar_reader.rb" => "class HashCalendarReader\n#{methods.join("\n")}\nend\n" } }.freeze
CASES = rows.freeze
