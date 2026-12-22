# frozen_string_literal: true

require_relative "range_screen"

# Snapshot a synthetic dependency before loading the checked text. All
# mutations are fixture-local. Source screening sees only the application.
%w[method_added singleton_method_added].each do |hook|
  singleton = hook == "singleton_method_added"
  baseline = (singleton ? BasicObject : Module).instance_method(hook)
  source = "class Trigger; def #{singleton ? 'self.' : ''}extra; end; end"
  report = RangeScreen.counts("app.rb" => source)
  raise unless report.fetch(:overlaps).fetch("Time.at").zero?
  raise unless report.fetch(:hook_rows) == { other: 1 }

  %i[standard inherited prepended benign].each do |kind|
    pid = fork do
      clock = ::Time
      base = Class.new
      host = Object.const_set(:Trigger, Class.new(base))
      callback = proc do |name|
        if name == :extra && kind != :benign
          clock.define_singleton_method(:at) { |i| i.to_s }
        end
      end
      case kind
      when :inherited then base.define_singleton_method(hook, &callback)
      when :prepended then host.singleton_class.prepend(Module.new { define_method(hook, &callback) })
      when :benign then host.define_singleton_method(hook, &callback)
      end
      original = clock.method(:at)
      observed = host.method(hook)
      standard = observed == baseline.bind(host)
      Object.module_eval(source)
      changed = original != clock.method(:at)
      raise unless standard == (kind == :standard)
      raise unless changed == %i[inherited prepended].include?(kind)
      raise unless clock.at(1).is_a?(String) == changed
      exit! 0
    end
    raise "failed #{hook}/#{kind}" unless Process.wait2(pid).last.success?
  end
end
puts "Eight hook snapshots checked"
