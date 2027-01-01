# frozen_string_literal: true

# A before callback can halt the chain. An around callback may skip the
# operation without substituting its own return value for the result.
hooks = {
  "Normal" => ["", nil],
  "Halted" => ["set_callback(:touch, :before) { throw :abort }", "false"],
  "Wrapped" => ["set_callback(:touch, :around) { |_row, _block| :skipped }", "nil"]
}
forms = { "ordinary" => "", "disabled" => ", touch: false", "enabled" => ", touch: true" }
writes = {}
cases = []
hooks.each do |name, (hook, interrupted)|
  model = "#{name}Counter"
  methods = %w[increment decrement].product(forms.keys).map do |action, form|
    result = interrupted if form == "enabled"
    method = "#{action}_#{form}"
    cases << ["#{model} #{method}", nil, result || "Instance[%w[#{model} ApplicationRecord ActiveRecord::Base]]", "#{model}##{method}"]
    "  def #{method} = #{model}.first!.#{action}!(:total#{forms.fetch(form)})"
  end
  writes["app/models/#{name.downcase}_counter.rb"] = <<~SRC
    class #{model} < ApplicationRecord
      self.table_name = "orders"
      #{hook}
    #{methods.join("\n")}
    end
  SRC
end
SHOP = { "write" => writes }.freeze
CASES = cases.freeze
