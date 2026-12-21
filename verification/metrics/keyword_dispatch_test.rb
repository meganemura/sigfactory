# frozen_string_literal: true

require_relative "keyword_dispatch"

klass = Class.new do
  def run = deliver(label: "book")
  def deliver(fields) = extract(fields)
  def extract(data) = data[:label]
end
pin = KeywordDispatch.new(klass, :deliver, :extract)
raise unless pin.replay(klass.new) == ["book", true]

child = Class.new(klass) do
  def extract(data) = data[:label]
end
raise if pin.replay(child.new).last

obj = klass.new
def obj.extract(data) = data[:label]
raise if pin.replay(obj).last

klass.class_eval { def extract(data) = data[:label] }
raise if pin.replay(klass.new).last
fresh = KeywordDispatch.new(klass, :deliver, :extract)
raise unless fresh.replay(klass.new).last

klass.prepend(Module.new { def extract(data) = super })
raise if fresh.replay(klass.new).last
puts "Two baseline and four dispatch invalidation controls passed"
