# frozen_string_literal: true

require_relative "forwarding_site"
require_relative "selector_replay"

source = <<~RUBY
  def method_missing(name, ...)
    scoping { model.public_send(name, ...) }
  end
RUBY
raise unless ForwardingSite.scan(source) == [:scoped_dots]
[source.sub("name, ...)", "name, *args)").sub("name, ...)", "name, *args)"),
 source.sub("model.", "model&."), source.sub("name, ...) }", ":other, ...) }"),
 source.sub("name, ...) }", "name, 1, ...) }"), source.sub("scoping {", "scoping { |name|")].each do |bad|
  raise if ForwardingSite.scan(bad).include?(:scoped_dots)
end

klass = Class.new do
  def initialize(model) = @model = model
  def model = @model
  def scoping = yield
end
klass.class_eval(source)
lines = ["import ForwardingSite", "open Sigfactory.ForwardingSite"]
params = { "" => "⟨0,0,false,0⟩ .hash", "x" => "⟨1,0,false,0⟩ .hash",
           "x,y" => "⟨2,0,false,0⟩ .hash", "k:" => '⟨0,0,false,0⟩ (.named ["k"] [] false)',
           "x,k:" => '⟨1,0,false,0⟩ (.named ["k"] [] false)', "*xs" => "⟨0,0,true,0⟩ .hash" }
params.each do |args, shape|
  target = Class.new
  target.class_eval("def relay(#{args}); yield; end")
  proxy = klass.new(target.new)
  (0..2).to_a.product([{}, { k: 1 }]).each do |n, keys|
    entered = false
    begin
      proxy.public_send(:relay, *Array.new(n, 1), **keys) { entered = true }
    rescue ArgumentError => error
      raise unless error.message.match?(/wrong number of arguments|missing keyword|unknown keyword/)
    end
    packet = ForwardingSite.packet(source, n, keys.keys.map(&:to_s))
    # Abstract unknown tails include a possible empty or keyed Hash.
    extra = keys.empty? && { 1 => ["", "k:"], 2 => ["x", "x,k:"] }.fetch(n, []).include?(args)
    raise if extra && entered
    lines << "#guard keep #{packet} #{shape} == #{entered || extra}"
  end
end
receiver = Object.new
def receiver.relay(*args, **keys) = [args, keys]
flagged = Hash.ruby2_keywords_hash({ k: 1 })
raise unless klass.new(receiver).public_send(:relay, flagged) == [[flagged], {}]
SelectorReplay.verify(lines)
puts "#{lines.size - 2} binding checks passed"
