# frozen_string_literal: true

require_relative "../lean/selector_replay"

def fixture(kind, reply, events)
  obj = case kind
        when :equal then +"x"
        when :different then +"y"
        else Object.new
        end
  obj.define_singleton_method(:==) do |left|
    raise unless left.equal?("x")
    events << :delegate
    reply
  end
  case kind
  when :public, :private, :deny
    obj.define_singleton_method(:to_str) { raise "unexpected conversion" }
    obj.singleton_class.send(:private, :to_str) if kind == :private
    obj.define_singleton_method(:respond_to?) { |*| false } if kind == :deny
  when :advertise
    obj.define_singleton_method(:respond_to?) { |name| name == :to_str }
  when :dynamic
    obj.define_singleton_method(:respond_to_missing?) { |name, _| name == :to_str }
  end
  obj
end

def attempt(items)
  items.each do |item|
    return 7 unless item.is_a?(String) && item.equal?("x")
    raise ArgumentError
  rescue ArgumentError
    raise if item == items.last
  end
rescue ArgumentError
  :raised
end

lines = ["import DelegateEquality", "open Sigfactory.DelegateEquality Sigfactory.ArrayReach"]
replies = { nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)" }
counts = Hash.new(0)
[:equal, :different, :public, :private, :missing, :deny, :advertise, :dynamic].each do |kind|
  replies.each do |reply, token|
    events = []
    right = fixture(kind, reply, events)
    actual = "x" == right
    delegated = events == [:delegate]
    events.clear
    exit_value = attempt(["x", right])
    raise unless events == (delegated ? [:delegate] : [])
    counts[[delegated, actual]] += 1
    term = case kind
           when :equal, :different then ".string #{kind == :equal}"
           else ".foreign #{[:public, :advertise, :dynamic].include?(kind)} #{token}"
           end
    steps = "[.inl 0, .inr (.other 7)]"
    expected = { raised: ".raised", 7 => ".returned (.other 7)" }.fetch(exit_value)
    lines << "#guard answer (#{term}) == #{actual}"
    lines << "#guard log (fun _ => #{term}) #{steps} == [(0, #{delegated})]"
    lines << "#guard outcome (fun _ => answer (#{term})) #{steps} == #{expected}"
  end
end
SelectorReplay.verify(lines)
p counts
