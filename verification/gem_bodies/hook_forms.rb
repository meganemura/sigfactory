# frozen_string_literal: true

# What a module of a library brings along when code mixes it in after the boot: its `included` hook defines or extends on the host.
base = "class Zlow\nend\n"
one = ->(name, body, late, more = {}) { [name, { "app/services/zlow.rb" => base, "app/services/qq.rb" => "class Qq\n  def shown = #{body}\n  def zlate\n    #{late}\n    1\n  end\n  def zafter\n    zlate\n    shown\n  end\nend\n" }.merge(more), "Qq"] }
[
  one["control descendants", "Zlow.descendants", "1"],
  one["control module_parent_name", "Zlow.module_parent_name", "1"],
  one["callbacks included", "Zlow.descendants", "Zlow.include(ActiveSupport::Callbacks)"],
  one["validations included", "Zlow.new.instance_values", "Zlow.include(ActiveModel::Validations)"],
  one["serialization included, as_json", "Zlow.new.to_param", "Zlow.include(ActiveModel::Conversion)"],
  one["to_param without", "Zlow.new.to_param", "1"],
  one["a library's class made below", "Rails.backtrace_cleaner.remove_silencers!", "Class.new(ActiveSupport::BacktraceCleaner) { include ActiveModel::Conversion }.new"],
  one["Conversion on the cleaner", "Rails.backtrace_cleaner.to_param", "Rails::BacktraceCleaner.include(ActiveModel::Conversion)"],
]
