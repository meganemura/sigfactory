# frozen_string_literal: true

# Tables for mixed.rb (TABLES=nested_conditions.rb): one value made of conditions inside conditions, up to three deep,
# stored in a local. Nothing writes the local again.
%i[FIRST WRITES AROUND].each { Object.send(:remove_const, _1) }
draw = Random.new(Integer(ENV.fetch("SEED", "1")) + 1000)
parts = %w[flag !flag Src.int Src.word Src.maybe(flag) Src.maybe(!flag) nil false :s [1].first [].first [1].empty? Src.any(5) Src.any(nil) Src.maybe(flag)&.size Src.int==6 x.nil?]
make = lambda do |deep|
  next parts.sample(random: draw) if deep.zero? || draw.rand < 0.2

  left, right, last = Array.new(3) { make.(deep - 1) }
  ["(#{left} && #{right})", "(#{left} || #{right})", "(#{left} || #{right})", "(#{left} and (#{right} or #{last}))", "!(#{left} && #{right})", "(#{left} ? #{right} : #{last})", "begin; #{left} || #{right}; end",
   "(#{left} && (y = #{right}))", "((y = #{left}) && y)", "((y = #{left}).nil? || #{right})", "(#{left} || (#{right} if #{last}))", "[(#{left} && #{right})]", "(#{left} unless #{right})", "((y = #{left}) && (y.is_a?(Integer) || #{right}))"].sample(random: draw)
end
FIRST = Array.new(4000) { |at| ["value #{at}", "x = #{make.(3)}"] }.to_h.freeze
WRITES = { "nothing" => "nil" }.freeze
AROUND = { "nothing" => "W\nR" }.freeze
