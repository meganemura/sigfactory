# frozen_string_literal: true

require_relative "selector_replay"

class MissingFixture
  def method_missing(name, *args)
    return super unless name == :missing
    target(*(args.drop(@skip) + @extra))
  end

  def initialize(skip, extra)
    @skip = skip
    @extra = extra
  end
end

positions = { "" => [0, 0, false, 0], "a" => [1, 0, false, 0],
              "a,b" => [2, 0, false, 0], "a=1" => [0, 1, false, 0],
              "*xs" => [0, 0, true, 0] }
keywords = { "" => ".hash", "**nil" => ".forbid", "k:" => '(.named ["k"] [] false)',
             "k: 1" => '(.named [] ["k"] false)', "**kw" => "(.named [] [] true)" }
tails = [[1, ".plain"], [{ k: 1 }, ".plain"], [Hash.ruby2_keywords_hash({}), "(.flagged [])"],
         [Hash.ruby2_keywords_hash({ k: 1 }), '(.flagged ["k"])'],
         [Hash.ruby2_keywords_hash({ x: 1 }), '(.flagged ["x"])']]
lines = ["import MissingBinding", "open Sigfactory.MissingBinding"]
positions.each do |pos, shape|
  keywords.each do |kw, mode|
    params = [pos, kw].reject(&:empty?).join(", ")
    klass = Class.new(MissingFixture)
    klass.class_eval("def target(#{params}); :entered; end")
    [0, 1, 3].product([[], [2]]).each do |skip, extra|
      hits = tails.map do |value, tail|
        receiver = klass.new(skip, extra)
        entered = begin
          receiver.public_send(:missing, 0, value) == :entered
        rescue ArgumentError => error
          raise unless error.message.match?(/wrong number of arguments|no keywords accepted|missing keyword|unknown keyword/)
          false
        end
        n = "(2 - #{skip} + #{extra.size})"
        tail = ".plain" unless extra.empty?
        if kw == "**nil" && pos == "*xs" && tail.include?("flagged") && !tail.include?("[]") && skip < 2
          raise if entered
          lines << %Q(#guard keep #{n} #{tail} ⟨#{shape.join(", ")}⟩ #{mode} == true)
          next entered # explicit conservative retention
        end
        lines << %Q(#guard keep #{n} #{tail} ⟨#{shape.join(', ')}⟩ #{mode} == #{entered})
        entered
      end
      next unless extra.empty?
      lines << %Q(#guard keep (2 - #{skip}) .unknown ⟨#{shape.join(', ')}⟩ #{mode} == #{hits.any?})
    end
  end
end
SelectorReplay.verify(lines)
puts "#{lines.size - 2} checks passed"
