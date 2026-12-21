# frozen_string_literal: true

require_relative "../lean/selector_replay"

# Synthetic public methods on fresh classes. IDs are fixture-local.
lines = ["import MixinFootprint", "open Sigfactory.MixinFootprint"]
%w[unchanged redefined prepended private wrapper].each do |edit|
  klass = Class.new do
    def first = :original
  end
  obj = klass.new
  send_pin = obj.method(:public_send)
  first_pin = obj.method(:first)
  case edit
  when "redefined" then klass.define_method(:first) { :replacement }
  when "prepended" then klass.prepend(Module.new { def first = :replacement })
  when "private" then klass.send(:private, :first)
  when "wrapper" then klass.define_method(:public_send) { |_| :replacement }
  end
  slot = lambda do |name, pin, id|
    current = obj.public_method(name)
    "some (.body #{current == pin ? id : 99})"
  rescue NameError
    "some .blocked"
  end
  primitive = slot.call(:public_send, send_pin, 1)
  target = slot.call(:first, first_pin, 2)
  observed = begin
    obj.public_send(:first)
  rescue NoMethodError
    :blocked
  end
  raise "unexpected dispatch" unless (observed == :original) == (edit == "unchanged")
  lines << %Q(#guard checked 1 [⟨some ["first"],none,[#{primitive}]⟩] [⟨"first",false,[]⟩] [⟨"first",[#{target}],2⟩] == #{edit == "unchanged"})
end
SelectorReplay.verify(lines)
puts "Five public dispatch fixtures checked"
