# frozen_string_literal: true

class Shop
  Row = Data.define(:method)
  Record = Struct.new(:method)

  class Override
    def initialize(value, &write)
      @value = value
      @write = write
    end

    def method
      @write.call
      @value
    end
  end

  def trace(target, payload, use, effect)
    @events = []
    value = case payload
            when :plain then :fruit
            when :safe then ->(*) { :fruit }
            when :writer then ->(*) { @events << :later }
            end
    item = case target
           when :kernel then Object.new
           when :row then Row.new(value)
           when :record then Record.new(value)
           when :override then Override.new(value) { @events << :direct }
           end
    begin
      result = (@events << :receiver if effect; item).method
    rescue ArgumentError
      raise unless target == :kernel

      return [:raised, @events]
    end
    raise unless result.equal?(value)

    case use
    when :call then result.call if Proc === result
    when :map then [1].map(&result) if Proc === result
    end
    [:returned, @events]
  end
end

raise unless Kernel.instance_method(:method).arity == 1

counts = Hash.new(0)
targets = %i[kernel row record override]
targets.product(%i[plain safe writer], %i[skip call map], [false, true]).each do |target, payload, use, effect|
  status, events = Shop.new.trace(target, payload, use, effect)
  expected = effect ? [:receiver] : []
  expected << :direct if target == :override
  expected << :later if target != :kernel && payload == :writer && use != :skip
  raise unless status == (target == :kernel ? :raised : :returned)
  raise unless events == expected

  counts[[status, events]] += 1
end
p counts
