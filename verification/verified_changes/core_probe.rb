# frozen_string_literal: true

# Run only this synthetic reproduction in a clean interpreter. No gems,
# application files, or target-provided expressions are loaded.
module CoreProbe
  METHODS = [[String, :to_s], [String, :strip], [Regexp, :to_s], [String, :gsub], [String, :gsub!]].freeze
  BASE = METHODS.map { |owner, name| owner.instance_method(name) }.freeze
  module_function

  def chain(receiver, selector)
    winner = receiver.method(selector)
    id = BASE.index(winner.unbind)
    return [9] unless id && winner.source_location.nil? && METHODS.fetch(id) == [winner.owner, selector]
    # A singleton override cannot be hidden behind a class-level match.
    ancestors = receiver.class.ancestors
    index = ancestors.index(winner.owner)
    return [9] unless index
    Array.new(index, 0) + [id + 1]
  rescue NameError
    [-1]
  end

  def exercise(object, regexp, destructive)
    events = []
    trace = TracePoint.new(:call, :c_call) do |tp|
      next unless %i[to_s strip gsub gsub!].include?(tp.method_id)
      events << [tp.event, tp.defined_class, tp.method_id, tp.self]
    end
    trace.enable do
      if regexp
        text = object.to_s
        destructive ? text.gsub!(/(\?-mix:|\(|\))/, "") : text.gsub(/(\?-mix:|\(|\))/, "")
      else
        text = object.to_s.strip
        destructive ? text.gsub!(/[.,;:!]*$/, "") : text.gsub(/[.,;:!]*$/, "")
      end
    end
    expected = (regexp ? [3] : [1, 2]) + [destructive ? 5 : 4]
    raise "unexpected trace" unless events.length == expected.length
    events.zip(expected).map do |(event, owner, name, receiver), id|
      slots = chain(receiver, name)
      raise "unexpected definition" unless event == :c_call && METHODS[id - 1] == [owner, name] && slots.last == id
      slots
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts RUBY_VERSION
  [[" abc!".dup, false], [/[A-Za-z0-9][A-Za-z0-9_-]{0,24}/, true]].each do |obj, regexp|
    original = CoreProbe.exercise(obj, regexp, false)
    edited = CoreProbe.exercise(obj, regexp, true)
    raise "producer changed" unless original[0...-1] == edited[0...-1]
    puts (original + [edited.last]).map { _1.join(",") }.join(" ")
  end
end
