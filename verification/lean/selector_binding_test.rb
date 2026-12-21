# frozen_string_literal: true

require_relative "selector_replay"
lines = ["import SelectorBinding", "open Sigfactory.SelectorBinding"]

require_relative "../../lib/sigfactory/parameters"

param = Data.define(:kind, :name)
signature = Data.define(:parameters)
call = Data.define(:arguments, :keywords, :spread)
positions = {
  "" => [0, 0, false, 0], "a" => [1, 0, false, 0], "a,b" => [2, 0, false, 0],
  "a=1" => [0, 1, false, 0], "a=1,b" => [0, 1, false, 1],
  "*xs" => [0, 0, true, 0], "a,*xs,b" => [1, 0, true, 1]
}
keys = { "" => ".hash", "**nil" => ".forbid", "k:" => '(.named ["k"] [] false)',
         "k: 1" => '(.named [] ["k"] false)', "**kw" => "(.named [] [] true)" }
positions.each do |pos, shape|
  keys.each do |kw, kind|
    args = [pos, kw].reject(&:empty?).join(", ")
    klass = Class.new
    klass.class_eval("def target(#{args}); :entered; end")
    method = signature.new(klass.instance_method(:target).parameters.map { |k, v| param.new(k.to_s, v) })
    selector = :target
    [1, { k: 1 }, Hash.ruby2_keywords_hash({ k: 1 })].each do |value|
      entered = begin
        klass.new.public_send(selector, value) == :entered
      rescue ArgumentError
        false
      end
      raise args unless Sigfactory::Parameters.takes?(method, call.new([value], {}, nil)) == entered
      lines << %Q(#guard retain 1 [⟨⟨none, none, [some (.body 1)]⟩, .direct 0 [1]⟩] "target" ⟨#{shape.join(', ')}⟩ #{kind} == #{entered})
    end
  end
end

# One path gets the name right and the other gets the count right.
zero = '⟨⟨some ["target"], none, [some (.body 1)]⟩, .direct 0 []⟩'
other = '⟨⟨some ["other"], none, [some (.body 1)]⟩, .direct 0 [1]⟩'
[["#{zero}, #{other}", false], [zero.sub(".direct 0 []", ".spread"), true],
 [other.sub(".body 1", ".body 2"), true], ["", true]].each do |rows, expected|
  lines << %Q(#guard retain 1 [#{rows}] "target" ⟨1,0,false,0⟩ .hash == #{expected})
end

# A rejected direct edge says nothing about an indirect invocation.
wrapper = Class.new do
  def target(a, b) = [a, b]
  def method_missing(name, *args)
    return target(*args, 2) if name == :other
    super
  end
end
raise unless wrapper.new.public_send(:other, 1) == [1, 2]

SelectorReplay.verify(lines)
