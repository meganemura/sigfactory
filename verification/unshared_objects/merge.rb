# ruby merge.rb OUT PER FILE...: many forms in one shop, each with names of its own. A HOLE there counts; an untyped one says nothing.
require "fileutils"
out, per, *files = ARGV; FileUtils.mkdir_p(out); FileUtils.rm_f(Dir["#{out}/*"])
W = %w[Kept UserOf Maker Below Holder Taker Evil Upper Outer Taking Hander OddKept MAKER HOLDER Now Table Finer Money OddKeptTest KeptTest cell keeper pair M2 kept_one each_kept held call pick take make run walk other add odd validate]
files.each_slice(per.to_i).with_index { |slice, g|
  write = {}; cases = []
  slice.each_with_index { |f, i| m = Module.new; m.module_eval(File.read(f)); x = "#{(97 + g).chr}#{(97 + i).chr}q"
    sub = ->(t) { t.gsub(/(?<![A-Za-z_])(#{W.join("|")})(?![A-Za-z_])/) { |w| ":#{w}" == ":odd" && $~.pre_match.end_with?(":") ? w : (w =~ /\A[A-Z]/ ? w + x : w + "_#{x}") } }
    file = ->(p) { p.end_with?(".rb") ? p.sub(/([a-z_]+)\.rb\z/) { "#{$1}#{x}.rb" }.sub("models/outer/", "models/outer#{x}/") : p }
    m::SHOP["write"].each { |p, t| write[file.(p)] = sub.(t).gsub("script/odd_kept", "script/odd_kept#{x}").gsub("kept.yml", "kept.yml") }
    n, _, e, t = m::CASES[0]; cases << [n, nil, e, sub.(t)] }
  File.write("#{out}/m#{g}_shop_cases.rb", "SHOP = { \"write\" => #{write.inspect} }.freeze\nCASES = #{cases.inspect}.freeze\n") }
