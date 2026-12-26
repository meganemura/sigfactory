# frozen_string_literal: true

# Run with bundle exec ruby verification/leaks/run.rb --entry
# Call from outside the checked files. Otherwise the bad argument itself
# can produce a row even when the report incorrectly trusts the guard.
module Entry
  Guard = Data.define(:parameters, :type, :check, :argument, :read)

  GUARDS = {
    plain: Guard.new("item", "String item", "raise TypeError unless String === item", "7", "item"),
    message: Guard.new("item", "String item", 'raise TypeError, "bad: #{item.inspect}" unless String === item', "7", "item"),
    keyword: Guard.new("item:", "item: String", "raise unless String === item", "item: 7", "item"),
    rest: Guard.new("*item", "*String item", "item.each { |v| raise unless String === v }", "7", "item.first"),
    second: Guard.new("n, item", "Integer n, String item", "raise unless Integer === n\n    raise unless String === item", "1, 7", "item")
  }.freeze

  def self.placements(name, guard)
    method = "def #{name}(#{guard.parameters}) = $seen = #{guard.read}"
    mod = "module Alternative; #{method}; end\n"
    child = "class Small < Desk; end\n"
    {
      subclass: "class Small < Desk; #{method}; end",
      grandchild: "class Middle < Desk; #{method}; end; class Small < Middle; end",
      generated: "class Small < Desk; define_method(:#{name}) { |#{guard.parameters}| $seen = #{guard.read} }; end",
      reopened: child + "Small.class_eval { #{method} }",
      alias: "class Small < Desk; #{method.sub("def #{name}", "def other")}; alias #{name} other; end",
      included: mod + "class Small < Desk; include Alternative; end",
      prepended: mod + "class Small < Desk; prepend Alternative; end",
      indirect: mod + child + "Desk.send(:prepend, Alternative)",
      factory: "Small = Class.new(Desk) { #{method} }",
      singleton: child + "OBJECT = Small.allocate\ndef OBJECT.#{name}(#{guard.parameters}) = $seen = #{guard.read}",
      extended: mod + child + "OBJECT = Small.allocate.extend(Alternative)",
      control: child
    }
  end

  def self.class_placements(guard)
    method = "def take(#{guard.parameters}) = $seen = #{guard.read}"
    mod = "module Alternative; #{method}; end\n"
    child = "class Small < Desk; end\n"
    {
      subclass: "class Small < Desk; #{method.sub("def ", "def self.")}; end",
      generated: child + "Small.define_singleton_method(:take) { |#{guard.parameters}| $seen = #{guard.read} }",
      reopened: child + "class << Small; #{method}; end",
      extended: mod + child + "Small.extend(Alternative)",
      prepended: mod + child + "Small.singleton_class.prepend(Alternative)",
      indirect: mod + child + "Small.send(:extend, Alternative)",
      control: child
    }
  end

  def self.cases
    GUARDS.flat_map do |shape, guard|
      %w[initialize take self.take].flat_map do |definition|
        own = definition.start_with?("self.")
        name = definition.delete_prefix("self.")
        signature = "class Desk\n  def #{definition}: (#{guard.type}) -> void\nend\n"
        subject = "#{shape == :rest ? '*' : ''}item of Desk#{own ? '.' : '#'}#{name}"
        # Reading a rest element can itself require review. Only inspect
        # the array size in the guarded body so a row must come from dispatch.
        checked = shape == :rest ? "item.size" : guard.read
        original = "class Desk\n  def #{definition}(#{guard.parameters})\n    #{guard.check}\n    $seen = #{checked}\n  end\nend\n"
        alternatives = own ? class_placements(guard) : placements(name, guard)
        alternatives.map do |place, replacement|
          single = !own && %i[singleton extended].include?(place)
          receiver = single ? "OBJECT" : "Small.allocate"
          receiver = "Small" if own
          lookup = own || single ? "#{receiver}.singleton_class" : "Small"
          args = guard.argument
          calls = ["#{receiver}.send(:#{name}, #{args})", "#{receiver}.method(:#{name}).call(#{args})",
                   "#{lookup}.instance_method(:#{name}).bind_call(#{receiver}, #{args})"]
          # Class#new allocates a fresh object without singleton methods.
          calls << "#{receiver}.take(#{args})" if name == "take"
          calls << "Small.new(#{args})" if name == "initialize" && !single
          expected = place != :control
          checks = calls.map do |call|
            test = expected ? "#{call}; $seen == 7" : "begin; #{call}; false; rescue TypeError, RuntimeError; $seen.nil?; end"
            "$seen = nil; raise #{call.inspect} unless (#{test})"
          end
          example = Examples::Example.new("#{shape}/#{definition}/#{place}", original + replacement + "\n", signature, 2, checks.join("; ") + "; true")
          [example, subject, expected, calls.size]
        end
      end
    end
  end
end
